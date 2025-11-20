# Universal Docker Container Monitoring Stack

Complete monitoring solution for any Docker container stack with real-time performance metrics and visualization using **actual container names**.

## 🎯 Key Features

✅ **Real Container Names** - All graphs show friendly names (e.g., "app-service", "db-service") instead of container IDs  
✅ **Real-Time Metrics** - CPU, Memory, Network I/O updated every 10 seconds  
✅ **Pre-Configured Dashboard** - Ready to use, no setup required  
✅ **Configurable** - Works with any Docker network and stack via .env file  
✅ **Persistent Data** - 30-day retention for historical analysis  

## Components

### 1. **Prometheus** (Port 9090)
- Time-series database for metrics storage
- 30-day data retention
- 15-second scrape interval

### 2. **Grafana** (Port 3001)
- Web-based visualization dashboarding
- **Credentials**: admin / admin
- Pre-configured dashboard with container names
- Auto-refresh every 10 seconds

### 3. **Docker Exporter** (Port 9101) ⭐ Custom Solution
- **Purpose-built exporter** that provides:
  - Container metrics with friendly names
  - CPU percentage by container
  - Memory usage by container
  - Network I/O (RX/TX) by container
  - Container status information

### 4. **cAdvisor** (Port 8080)
- Container resource usage collector
- Monitors Docker containers

### 5. **Node Exporter** (Port 9100)
- Host system metrics collector
- CPU, memory, disk, network stats

## Quick Start

```bash
# 1. Configure your environment
cp .env.example .env
nano .env  # Set DOCKER_NETWORK and STACK_NAME

# 2. Start the monitoring stack
./run.sh

# 3. Stop the monitoring stack
docker-compose -f docker-compose-monitoring.yml down

# View logs
docker-compose -f docker-compose-monitoring.yml logs -f docker-exporter
```

## Access URLs

- **Grafana Dashboard**: http://localhost:3001
  - Username: `admin`
  - Password: `admin`
  - Dashboard: "Container Performance Dashboard"

- **Prometheus**: http://localhost:9090
- **Docker Exporter Metrics**: http://localhost:9101/metrics

## Dashboard Panels

The pre-configured Grafana dashboard displays:

1. **CPU Usage by Container (%)** 
   - Real-time CPU percentage for each container
   - Shows mean, last, and max values
   - Sorted by usage

2. **Memory Usage by Container**
   - Memory consumption in bytes
   - Formatted in MB/GB automatically

3. **Network I/O by Container**
   - RX (receive) and TX (transmit) bytes per second
   - TX shown as negative for easy comparison

4. **Container Status Overview Table**
   - Container names
   - Docker images
   - Status (Running/Stopped/Paused with colors)
   - Current CPU % and Memory usage

## Monitored Containers

The monitoring stack automatically discovers and monitors all containers on the configured `DOCKER_NETWORK`.

If `STACK_NAME` is set in `.env`, only containers from that docker-compose project will be monitored.

**Example containers:**
- ✓ app-service  
- ✓ api-service  
- ✓ database  
- ✓ redis  
- ✓ nginx  
- ✓ worker  

Plus all monitoring containers themselves (grafana, prometheus, cadvisor, node-exporter, docker-exporter).

## Architecture

```
┌─────────────────────────────┐
│  Your Docker Containers     │
│  (Configured via .env)      │
└──────────┬──────────────────┘
           │
      ┌────▼───────────┐
      │ Docker Daemon  │
      │  (socket)      │
      └────┬───────────┘
           │
      ┌────▼────────────┐
      │ Docker Exporter │ (Custom Python Service)
      │ Port 9101       │ - Collects container stats
      └────┬────────────┘ - Adds friendly names
           │              - Exposes Prometheus metrics
           │
      ┌────▼──────────┐       ┌──────────────┐
      │  Prometheus   │◄──────┤  cAdvisor    │
      │  Port 9090    │       │  Port 8080   │
      └────┬──────────┘       └──────────────┘
           │                  
           │                  ┌──────────────┐
           └──────────────────┤ Node Exporter│
                             │  Port 9100   │
                             └──────────────┘
                                    │
                             ┌──────▼────────┐
                             │   Grafana     │
                             │  Port 3001    │
                             │  Dashboard    │
                             └───────────────┘
```

## Custom Docker Exporter Details

The Docker Exporter is a **custom Python service** that solves the "container name problem":

### Why We Built It
- cAdvisor exposes metrics with container IDs (64-char hashes)
- IDs like `/docker/baa1110ac995889d9e650f7c4367e592...` are unusable
- We needed friendly names like "aion-xtensions-service"

### How It Works
1. Connects to Docker daemon via `/var/run/docker.sock`
2. Collects real-time stats using Docker Python SDK
3. Calculates CPU percentages from Docker stats
4. Exposes metrics in Prometheus format with container names as labels
5. Updates every 30 seconds

### Metrics Exposed
```
docker_container_info{container_name="aion-core-service", image="...", status="running"} 1
docker_container_cpu_percent{container_name="aion-core-service"} 1.23
docker_container_memory_bytes{container_name="aion-core-service"} 524288000
docker_container_network_rx_bytes_total{container_name="aion-core-service"} 1048576
docker_container_network_tx_bytes_total{container_name="aion-core-service"} 2097152
```

### Source Code
- Location: `docker-exporter/exporter.py`
- Language: Python 3.11
- Dependencies: `docker`, `prometheus-client`
- Container: Built from `docker-exporter/Dockerfile`

## Troubleshooting

### Dashboard shows "No Data"
```bash
# 1. Check if docker-exporter is running
docker logs aion-monitoring-docker-exporter --tail 50

# 2. Verify metrics are being collected
curl http://localhost:9101/metrics | grep docker_container_cpu_percent

# 3. Check Prometheus is scraping the exporter
curl http://localhost:9090/api/v1/targets | python3 -m json.tool

# 4. Reload Prometheus
curl -X POST http://localhost:9090/-/reload

# 5. Restart Grafana
cd /Users/shivam/Desktop/workspace/aion/latest/aion-build/services/xtensions/test/monitoring
docker-compose -f docker-compose-monitoring.yml restart grafana
```

### Container names not showing
```bash
# Check docker-exporter logs
docker logs aion-monitoring-docker-exporter

# Should see: "Collected metrics for XX running containers"
# If errors, restart it:
docker-compose -f docker-compose-monitoring.yml restart docker-exporter
```

### Dashboard shows "Datasource not found"
```bash
# 1. Check the datasource UID in Grafana
curl -s -u admin:admin http://localhost:3001/api/datasources | python3 -m json.tool | grep uid

# 2. Get the actual UID (e.g., "PBFA97CFB590B2093")
DATASOURCE_UID=$(curl -s -u admin:admin http://localhost:3001/api/datasources | python3 -c "import sys,json; print(json.load(sys.stdin)[0]['uid'])")

# 3. Update dashboard with correct UID
cd /Users/shivam/Desktop/workspace/aion/latest/aion-build/services/xtensions/test/monitoring
sed -i '' "s/\"uid\": \"prometheus\"/\"uid\": \"$DATASOURCE_UID\"/g" grafana/dashboards/aion-dashboard.json

# 4. Restart Grafana
docker-compose -f docker-compose-monitoring.yml restart grafana
```

### Rebuild docker-exporter after code changes
```bash
cd /Users/shivam/Desktop/workspace/aion/latest/aion-build/services/xtensions/test/monitoring
docker-compose -f docker-compose-monitoring.yml up -d --build docker-exporter
```

## Files Structure

```
monitoring/
├── docker-compose-monitoring.yml    # Main orchestration
├── prometheus.yml                   # Prometheus config
├── README.md                        # This file
├── container-names.sh              # Helper script (reference)
├── docker-exporter/
│   ├── exporter.py                 # Custom metrics exporter
│   └── Dockerfile                  # Exporter container image
└── grafana/
    ├── provisioning/
    │   ├── datasources/
    │   │   └── datasource.yml      # Prometheus datasource
    │   └── dashboards/
    │       └── dashboard.yml       # Dashboard provider
    └── dashboards/
        ├── aion-dashboard.json     # Main dashboard (v2)
        └── aion-dashboard-backup.json  # Backup
```

## Maintenance

```bash
# View all monitoring containers
docker ps | grep aion-monitoring

# Check resource usage of monitoring stack
docker stats aion-monitoring-prometheus aion-monitoring-grafana aion-monitoring-docker-exporter

# View specific container logs
docker logs -f aion-monitoring-docker-exporter

# Restart entire stack
cd /Users/shivam/Desktop/workspace/aion/latest/aion-build/services/xtensions/test/monitoring
docker-compose -f docker-compose-monitoring.yml restart

# Clean up everything (WARNING: deletes all monitoring data)
docker-compose -f docker-compose-monitoring.yml down -v
```

## Performance Impact

The monitoring stack is lightweight:
- **Docker Exporter**: ~50MB RAM, <1% CPU
- **Prometheus**: ~200MB RAM, <5% CPU
- **Grafana**: ~100MB RAM, <2% CPU
- **cAdvisor**: ~80MB RAM, <3% CPU
- **Node Exporter**: ~20MB RAM, <1% CPU

**Total**: ~450MB RAM, ~12% CPU (negligible on modern systems)

## Future Enhancements

Possible additions:
- [ ] Alerting (email/Slack on high CPU/memory)
- [ ] Disk I/O metrics from Docker stats
- [ ] Container restart counts
- [ ] Log aggregation
- [ ] Custom metrics from services

## Support

### Common Issues

**Issue: Graphs show "Datasource not found"**
- **Cause**: Dashboard datasource UID doesn't match Grafana's auto-generated UID
- **Solution**: See "Dashboard shows 'Datasource not found'" in Troubleshooting section above

**Issue: Graphs show container IDs instead of names**
- **Cause**: Docker exporter not running or not being scraped by Prometheus
- **Solution**:
  1. Check: `docker ps | grep docker-exporter`
  2. Check metrics: `curl http://localhost:9101/metrics | grep container_name`
  3. Check Prometheus targets: `curl http://localhost:9090/api/v1/targets`
  4. Restart if needed: `docker-compose -f docker-compose-monitoring.yml restart docker-exporter`

**Issue: No data in graphs**
- **Cause**: Prometheus not scraping or docker-exporter not collecting metrics
- **Solution**: Follow all steps in "Dashboard shows 'No Data'" troubleshooting section

### Quick Health Check
```bash
# Check all containers are running
docker ps | grep aion-monitoring

# Verify docker-exporter is collecting metrics
curl http://localhost:9101/metrics | grep docker_container_cpu_percent | wc -l
# Should show a number > 0

# Verify Prometheus has the metrics
curl -s http://localhost:9090/api/v1/query?query=docker_container_cpu_percent | python3 -c "import sys,json; print(f\"Containers: {len(json.load(sys.stdin)['data']['result'])}\")"

# Test Grafana datasource connection
curl -s -u admin:admin http://localhost:3001/api/datasources/proxy/1/api/v1/query?query=up | python3 -c "import sys,json; print(f\"Status: {json.load(sys.stdin)['status']}\")"
```

---

**Created**: November 19, 2025  
**Last Updated**: November 19, 2025  
**Version**: 2.0 (with Docker Exporter and Container Names)  
**Status**: ✅ Production Ready
