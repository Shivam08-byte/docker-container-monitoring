#!/usr/bin/env python3
"""
Docker Container Metrics Exporter for Prometheus
Exposes Docker container metrics with friendly names
Supports filtering by stack name
"""

import docker
import time
import os
from prometheus_client import start_http_server, Gauge
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Get stack name filter from environment (optional)
STACK_NAME_FILTER = os.getenv('STACK_NAME', '')

# Create Prometheus gauges for container metrics
container_info = Gauge(
    'docker_container_info',
    'Docker container information with friendly names',
    ['container_id', 'container_name', 'container_short_id', 'image', 'status']
)

container_cpu_percent = Gauge(
    'docker_container_cpu_percent',
    'Container CPU usage percentage',
    ['container_id', 'container_name']
)

container_memory_bytes = Gauge(
    'docker_container_memory_bytes',
    'Container memory usage in bytes',
    ['container_id', 'container_name']
)

container_network_rx_bytes = Gauge(
    'docker_container_network_rx_bytes_total',
    'Container network receive bytes total',
    ['container_id', 'container_name']
)

container_network_tx_bytes = Gauge(
    'docker_container_network_tx_bytes_total',
    'Container network transmit bytes total',
    ['container_id', 'container_name']
)

def collect_container_metrics():
    """Collect container information and stats from Docker daemon"""
    try:
        client = docker.from_env()
        containers = client.containers.list(all=False)  # Only running containers
        
        # Filter by stack name if specified
        if STACK_NAME_FILTER:
            containers = [c for c in containers if c.labels.get('com.docker.compose.project', '') == STACK_NAME_FILTER]
            logger.info(f"Filtering containers by stack: {STACK_NAME_FILTER}, found {len(containers)} containers")
        
        # Clear existing metrics
        container_info._metrics.clear()
        container_cpu_percent._metrics.clear()
        container_memory_bytes._metrics.clear()
        container_network_rx_bytes._metrics.clear()
        container_network_tx_bytes._metrics.clear()
        
        for container in containers:
            try:
                # Get container details
                short_id = container.short_id
                full_id = container.id
                name = container.name
                image = container.image.tags[0] if container.image.tags else container.image.short_id
                status = container.status
                
                # Set container info
                container_info.labels(
                    container_id=full_id,
                    container_name=name,
                    container_short_id=short_id,
                    image=image,
                    status=status
                ).set(1)
                
                # Get container stats (non-streaming, single snapshot)
                stats = container.stats(stream=False)
                
                # Calculate CPU percentage
                cpu_delta = stats['cpu_stats']['cpu_usage']['total_usage'] - \
                           stats['precpu_stats']['cpu_usage']['total_usage']
                system_delta = stats['cpu_stats']['system_cpu_usage'] - \
                              stats['precpu_stats']['system_cpu_usage']
                cpu_count = stats['cpu_stats']['online_cpus']
                
                if system_delta > 0:
                    cpu_percent = (cpu_delta / system_delta) * cpu_count * 100.0
                    container_cpu_percent.labels(
                        container_id=full_id,
                        container_name=name
                    ).set(cpu_percent)
                
                # Memory usage
                mem_usage = stats['memory_stats'].get('usage', 0)
                container_memory_bytes.labels(
                    container_id=full_id,
                    container_name=name
                ).set(mem_usage)
                
                # Network stats
                networks = stats.get('networks', {})
                rx_bytes = sum(net['rx_bytes'] for net in networks.values())
                tx_bytes = sum(net['tx_bytes'] for net in networks.values())
                
                container_network_rx_bytes.labels(
                    container_id=full_id,
                    container_name=name
                ).set(rx_bytes)
                
                container_network_tx_bytes.labels(
                    container_id=full_id,
                    container_name=name
                ).set(tx_bytes)
                
            except Exception as e:
                logger.error(f"Error collecting stats for container {name}: {e}")
                continue
            
        logger.info(f"Collected metrics for {len(containers)} running containers")
        
    except Exception as e:
        logger.error(f"Error collecting container metrics: {e}")

def main():
    """Main function to start the exporter"""
    port = 9101
    logger.info(f"Starting Docker Container Metrics Exporter on port {port}")
    
    # Start Prometheus metrics server
    start_http_server(port)
    
    # Collect metrics every 30 seconds (Docker stats can be expensive)
    while True:
        collect_container_metrics()
        time.sleep(30)

if __name__ == "__main__":
    main()
