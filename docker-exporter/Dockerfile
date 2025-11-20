FROM python:3.11-slim

WORKDIR /app

# Install required packages
RUN pip install --no-cache-dir docker prometheus-client

# Copy the exporter script
COPY exporter.py .

# Run the exporter
CMD ["python", "exporter.py"]
