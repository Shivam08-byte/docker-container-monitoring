#!/bin/bash

# Docker Container Monitoring - Universal Standalone Monitoring Solution
# Monitors any Docker container stack based on .env configuration

set -e

# Get the script's directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Load environment variables from .env file
if [ -f ".env" ]; then
    set -a  # automatically export all variables
    source ./.env
    set +a
    echo "✓ Loaded configuration from .env"
else
    echo "✗ ERROR: .env file not found!"
    echo "  Please copy .env.example to .env and configure it:"
    echo "  cp .env.example .env"
    exit 1
fi

# Set defaults if not specified in .env
DOCKER_NETWORK=${DOCKER_NETWORK:-aion-build_aion_network}
STACK_NAME=${STACK_NAME:-monitoring}
GRAFANA_PORT=${GRAFANA_PORT:-3001}
GRAFANA_ADMIN_USER=${GRAFANA_ADMIN_USER:-admin}
GRAFANA_ADMIN_PASSWORD=${GRAFANA_ADMIN_PASSWORD:-admin}
PROMETHEUS_PORT=${PROMETHEUS_PORT:-9090}

COMPOSE_FILE="docker-compose-monitoring.yml"
DASHBOARD_FILE="grafana/dashboards/container-dashboard.json"
GRAFANA_URL="http://localhost:${GRAFANA_PORT}"
MAX_RETRIES=30
RETRY_DELAY=2

echo "================================================"
echo "Docker Container Monitoring - Standalone"
echo "================================================"
echo ""
echo "Configuration:"
echo "  • Target Network: $DOCKER_NETWORK"
echo "  • Stack Name: $STACK_NAME"
echo "  • Grafana Port: $GRAFANA_PORT"
echo "  • Prometheus Port: $PROMETHEUS_PORT"
echo ""

echo ""

# Verify target network exists
if ! docker network inspect "$DOCKER_NETWORK" > /dev/null 2>&1; then
    echo "✗ ERROR: Docker network '$DOCKER_NETWORK' not found!"
    echo "  Available networks:"
    docker network ls
    echo ""
    echo "  Please update DOCKER_NETWORK in .env file"
    exit 1
fi

echo "✓ Target network '$DOCKER_NETWORK' exists"
echo ""

# Change to monitoring directory
cd "$SCRIPT_DIR"

# Step 0: Clean up any existing containers and volumes for fresh start
echo "Step 0: Cleaning up existing monitoring stack..."
docker-compose -f "$COMPOSE_FILE" down -v 2>/dev/null || true
echo "✓ Cleaned up old containers and volumes"
echo ""

# Step 1: Start the monitoring stack
echo "Step 1: Starting monitoring stack..."
docker-compose -f "$COMPOSE_FILE" up -d

echo "Waiting for services to be ready..."
sleep 10

# Step 2: Wait for Grafana to be fully ready
echo ""
echo "Step 2: Waiting for Grafana to be ready..."
RETRY_COUNT=0
while [ $RETRY_COUNT -lt $MAX_RETRIES ]; do
    if curl -s -f "$GRAFANA_URL/api/health" > /dev/null 2>&1; then
        echo "✓ Grafana is ready!"
        break
    fi
    echo "  Waiting for Grafana... (attempt $((RETRY_COUNT + 1))/$MAX_RETRIES)"
    sleep $RETRY_DELAY
    RETRY_COUNT=$((RETRY_COUNT + 1))
done

if [ $RETRY_COUNT -eq $MAX_RETRIES ]; then
    echo "✗ ERROR: Grafana failed to start within expected time"
    exit 1
fi

# Give Grafana a moment to provision datasources
sleep 5

# Step 3: Get the actual datasource UID from Grafana
echo ""
echo "Step 3: Retrieving Grafana datasource UID..."
ACTUAL_UID=$(curl -s -u "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" "$GRAFANA_URL/api/datasources" | python3 -c "import sys, json; data=json.load(sys.stdin); print(data[0]['uid'] if data else '')")

if [ -z "$ACTUAL_UID" ]; then
    echo "✗ ERROR: Could not retrieve datasource UID from Grafana"
    exit 1
fi

echo "✓ Found datasource UID: $ACTUAL_UID"

# Step 4: Check if dashboard needs updating
echo ""
echo "Step 4: Checking dashboard configuration..."
CURRENT_UID=$(grep -o '"uid": "[^"]*"' "$DASHBOARD_FILE" | head -1 | cut -d'"' -f4)

if [ "$CURRENT_UID" = "$ACTUAL_UID" ]; then
    echo "✓ Dashboard already has correct UID: $ACTUAL_UID"
else
    echo "  Current dashboard UID: $CURRENT_UID"
    echo "  Updating to: $ACTUAL_UID"
    
    # Create backup
    cp "$DASHBOARD_FILE" "${DASHBOARD_FILE}.backup"
    
    # Update all UID references in dashboard
    sed -i '' "s/\"uid\": \"$CURRENT_UID\"/\"uid\": \"$ACTUAL_UID\"/g" "$DASHBOARD_FILE"
    
    echo "✓ Dashboard file updated"
fi

# Step 5: Force Grafana to reload dashboard by clearing its database
echo ""
echo "Step 5: Forcing Grafana to reload dashboard from file..."
echo "  Deleting Grafana's cached database..."
docker exec ${STACK_NAME}-grafana rm -rf /var/lib/grafana/grafana.db 2>/dev/null || true

echo "  Restarting Grafana (this may take 30-60 seconds for plugin installation)..."
docker-compose -f "$COMPOSE_FILE" restart grafana

echo "Waiting for Grafana to restart and re-provision (plugins need to reinstall)..."
sleep 45

# Step 6: Wait for Grafana to be fully ready again
echo ""
echo "Step 6: Waiting for Grafana to be fully ready..."
RETRY_COUNT=0
while [ $RETRY_COUNT -lt $MAX_RETRIES ]; do
    if curl -s -f "$GRAFANA_URL/api/health" > /dev/null 2>&1; then
        echo "✓ Grafana is ready!"
        break
    fi
    echo "  Waiting for Grafana... (attempt $((RETRY_COUNT + 1))/$MAX_RETRIES)"
    sleep $RETRY_DELAY
    RETRY_COUNT=$((RETRY_COUNT + 1))
done

if [ $RETRY_COUNT -eq $MAX_RETRIES ]; then
    echo "✗ WARNING: Grafana took longer than expected to restart"
    echo "  Continuing anyway..."
fi

# Step 7: Verify connection
echo ""
echo "Step 7: Verifying Prometheus connection..."
CONNECTION_TEST=$(curl -s -u "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" "$GRAFANA_URL/api/datasources/proxy/1/api/v1/query?query=up" | python3 -c "import sys, json; data=json.load(sys.stdin); print(data.get('status', 'failed'))")

if [ "$CONNECTION_TEST" = "success" ]; then
    echo "✓ Prometheus connection verified!"
else
    echo "✗ WARNING: Could not verify Prometheus connection"
fi

# Step 8: Verify metrics availability
echo ""
echo "Step 8: Verifying Docker container metrics..."
METRICS_TEST=$(curl -s -u "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" "$GRAFANA_URL/api/datasources/proxy/1/api/v1/query?query=docker_container_cpu_percent" | python3 -c "import sys, json; data=json.load(sys.stdin); print(len(data.get('data', {}).get('result', [])))")

if [ "$METRICS_TEST" -gt 0 ]; then
    echo "✓ Docker metrics available! Found $METRICS_TEST containers"
else
    echo "✗ WARNING: No Docker container metrics found yet. They may appear shortly."
fi

# Step 9: Verify dashboard has correct UID
echo ""
echo "Step 9: Verifying dashboard configuration in Grafana..."
DASHBOARD_CHECK=$(curl -s -u "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" "$GRAFANA_URL/api/dashboards/uid/container-performance" | python3 -c "import sys, json; d=json.load(sys.stdin); panels=d.get('dashboard', {}).get('panels', []); uid=panels[0].get('datasource', {}).get('uid', 'UNKNOWN') if panels else 'UNKNOWN'; print(uid)")

if [ "$DASHBOARD_CHECK" = "$ACTUAL_UID" ]; then
    echo "✓ Dashboard is using correct datasource UID: $ACTUAL_UID"
else
    echo "✗ WARNING: Dashboard UID mismatch detected"
    echo "  Expected: $ACTUAL_UID"
    echo "  Found: $DASHBOARD_CHECK"
fi

# Final summary
echo ""
echo "================================================"
echo "Setup Complete!"
echo "================================================"
echo ""
echo "Access Points:"
echo "  • Grafana Dashboard: $GRAFANA_URL"
echo "  • Username: $GRAFANA_ADMIN_USER"
echo "  • Password: $GRAFANA_ADMIN_PASSWORD"
echo "  • Prometheus: http://localhost:$PROMETHEUS_PORT"
echo ""
echo "The dashboard should now display container metrics."
echo "Navigate to: Dashboards → Container Performance Dashboard"
echo ""
echo "Monitoring containers from:"
echo "  • Docker Network: $DOCKER_NETWORK"
if [ -n "$STACK_NAME" ]; then
    echo "  • Stack Filter: $STACK_NAME"
fi
echo ""
echo "If you still see 'Datasource not found':"
echo "  1. Wait 30 seconds for metrics to populate"
echo "  2. Refresh the browser (Ctrl+R or Cmd+R)"
echo "  3. Re-run this script: ./run.sh"
echo ""
