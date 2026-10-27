FROM python:3.12-slim

WORKDIR /app

# Install dependencies (including curl for healthcheck)
RUN apt-get update && apt-get install -y --no-install-recommends curl && \
    pip install --no-cache-dir "fastapi[all]" uvicorn opencv-python-headless numpy pillow && \
    rm -rf /var/lib/apt/lists/*

# Copy application code
COPY api_image_enhance.py .
COPY func_image_enhance.py .
COPY ./schemas ./schemas

# Healthcheck
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:80/health || exit 1

# Start the application
CMD ["uvicorn", "api_image_enhance:app", "--host", "0.0.0.0", "--port", "80"]