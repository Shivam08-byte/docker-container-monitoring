# Universal Docker Container Monitoring

A standalone, configurable monitoring solution for **any** Docker container stack. Monitor CPU, Memory, Network I/O with beautiful Grafana dashboards showing actual container names.

## 🚀 Quick Start

### 1. Configure Your Environment

```bash
# Copy the example configuration
cp .env.example .env

# Edit .env with your settings
nano .env
```

**Required Configuration:**
```env
# The external Docker network where your containers run
DOCKER_NETWORK=myapp_network

# Optional: Filter by docker-compose project name
STACK_NAME=myapp

# Customize ports if needed (defaults shown)
GRAFANA_PORT=3001
PROMETHEUS_PORT=9090
```

### 2. Find Your Docker Network

```bash
# List all Docker networks
docker network ls

# Inspect a specific network to see connected containers
docker network inspect <network-name>
```

### 3. Start Monitoring

```bash
# Run the automated setup script
./run.sh
```

The script will:
- ✅ Validate your configuration
- ✅ Start all monitoring services
- ✅ Auto-configure Grafana datasources
- ✅ Fix any UID mismatches
- ✅ Verify everything is working

### 4. Access Dashboard

Open **http://localhost:3001** (or your configured `GRAFANA_PORT`)

**Default credentials:**
- Username: `admin`
- Password: `admin`

Navigate to: **Dashboards → Container Performance Dashboard**

## 📋 Configuration Options

### `.env` File

| Variable | Description | Default | Required |
|----------|-------------|---------|----------|
| `DOCKER_NETWORK` | External Docker network to monitor | `aion-build_aion_network` | ✅ Yes |
| `STACK_NAME` | Filter by docker-compose project name | `aion-build` | ❌ Optional |
| `GRAFANA_PORT` | Grafana web interface port | `3001` | ❌ No |
| `GRAFANA_ADMIN_USER` | Grafana admin username | `admin` | ❌ No |
| `GRAFANA_ADMIN_PASSWORD` | Grafana admin password | `admin` | ❌ No |
| `PROMETHEUS_PORT` | Prometheus API port | `9090` | ❌ No |
| `PROMETHEUS_RETENTION` | How long to keep metrics | `30d` | ❌ No |
| `CADVISOR_PORT` | cAdvisor web interface | `8080` | ❌ No |
| `NODE_EXPORTER_PORT` | Node Exporter metrics | `9100` | ❌ No |
| `DOCKER_EXPORTER_PORT` | Docker Exporter metrics | `9101` | ❌ No |

### Stack Name Filtering

If you set `STACK_NAME`, the Docker Exporter will only collect metrics from containers belonging to that docker-compose project:

```env
# Monitor only containers from "myapp" docker-compose project
STACK_NAME=myapp
```

Leave empty to monitor **all containers** on the network:

```env
# Monitor all containers on the network
STACK_NAME=
```

## 📊 What Gets Monitored

- **CPU Usage** - Per-container CPU percentage
- **Memory Usage** - Per-container memory consumption in bytes
- **Network I/O** - RX/TX bytes for each container
- **Container Status** - Running state and metadata

All metrics show **actual container names** (not cryptic IDs)!

## 🔧 Common Usage Examples

### Example 1: Monitor Production Stack

```env
DOCKER_NETWORK=production_network
STACK_NAME=mywebapp
GRAFANA_PORT=3001
PROMETHEUS_RETENTION=90d
```

### Example 2: Monitor Multiple Projects on Same Network

```env
DOCKER_NETWORK=shared_network
STACK_NAME=
# Empty STACK_NAME monitors all containers on shared_network
```

### Example 3: Development Environment

```env
DOCKER_NETWORK=dev_network
STACK_NAME=dev-services
GRAFANA_PORT=3002
PROMETHEUS_RETENTION=7d
```

## 🛠️ Management Commands

```bash
# Start monitoring
./run.sh

# Stop monitoring (keeps data)
docker-compose -f docker-compose-monitoring.yml down

# Stop and remove all data
docker-compose -f docker-compose-monitoring.yml down -v

# View logs
docker-compose -f docker-compose-monitoring.yml logs -f

# Restart specific service
docker-compose -f docker-compose-monitoring.yml restart grafana
```

## 🏗️ Architecture

```
┌─────────────────────────────────────────────┐
│   Your Docker Containers                    │
│   (on DOCKER_NETWORK)                       │
└──────────────┬──────────────────────────────┘
               │
       ┌───────┴───────┐
       │               │
   ┌───▼────┐    ┌────▼─────┐
   │ cAdvisor│    │  Docker  │
   │         │    │ Exporter │ (custom - provides names)
   └───┬────┘    └────┬─────┘
       │              │
       └───┬──────────┘
           │
      ┌────▼────────┐
      │ Prometheus  │ (metrics DB)
      └────┬────────┘
           │
      ┌────▼────────┐
      │  Grafana    │ (visualization)
      └─────────────┘
         http://localhost:3001
```

## 🐛 Troubleshooting

### "Datasource not found" in Grafana

This is automatically fixed by `run.sh`. If you still see it:

```bash
# Re-run the setup script
./run.sh
```

### "Docker network not found"

```bash
# Check available networks
docker network ls

# Update DOCKER_NETWORK in .env
nano .env
```

### No metrics appearing

1. Verify containers are running on the correct network:
```bash
docker network inspect <your-network>
```

2. Check Docker Exporter logs:
```bash
docker logs <stack-name>-docker-exporter
```

3. Verify Prometheus is scraping:
```bash
curl http://localhost:9090/api/v1/targets
```

### Container names not showing

The custom Docker Exporter provides container names. Check if it's running:

```bash
docker ps | grep docker-exporter
docker logs <stack-name>-docker-exporter
```

## 📦 Components

| Service | Purpose | Port |
|---------|---------|------|
| **Grafana** | Web dashboard and visualization | 3001 |
| **Prometheus** | Time-series metrics database | 9090 |
| **Docker Exporter** | Custom exporter with container names | 9101 |
| **cAdvisor** | Container resource usage collector | 8080 |
| **Node Exporter** | Host system metrics | 9100 |

## 🔒 Security Notes

- Default Grafana credentials should be changed for production
- Monitoring services are exposed on localhost by default
- Consider using a reverse proxy for remote access
- Docker socket is mounted read-only for safety

## 📄 License

Free to use for any purpose.

## 🤝 Contributing

This is a standalone monitoring solution. Feel free to customize the `.env` file and dashboards for your needs!
