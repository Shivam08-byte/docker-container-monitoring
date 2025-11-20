#!/bin/bash
# Generate container ID to name mapping

echo "Container ID to Name Mapping:"
echo "=============================="
echo ""

docker ps --format '{{.ID}} -> {{.Names}}' | while read line; do
    id=$(echo $line | awk '{print $1}')
    name=$(echo $line | awk '{print $3}')
    echo "/docker/$id -> $name"
done

echo ""
echo "Use this mapping to identify containers in Grafana graphs"
