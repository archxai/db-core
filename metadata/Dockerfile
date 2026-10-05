FROM python:3.12-slim

WORKDIR /app

# Install system dependencies and curl for healthcheck
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Install Python dependencies
RUN pip install --no-cache-dir --break-system-packages \
    "fastapi[all]" \
    uvicorn \
    pillow \
    python-multipart

# Copy application code
COPY api_metadata.py .
COPY func_metadata.py .
COPY schemas.py .

# Healthcheck
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:80/health || exit 1

# Expose port
EXPOSE 80

# Start the application
CMD ["uvicorn", "api_metadata:app", "--host", "0.0.0.0", "--port", "80"]