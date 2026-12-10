FROM python:3.12-slim

WORKDIR /app
COPY requirements.txt .
# Install dependencies (including curl for the healthcheck)
RUN apt-get update && apt-get install -y --no-install-recommends curl && \
    pip install --no-cache-dir -r requirements.txt && \
    rm -rf /var/lib/apt/lists/*

# Copy application code (config.py and exceptions.py are required by
# func_langdetect.py at import time; missing them caused ModuleNotFoundError)
COPY config.py .
COPY exceptions.py .
COPY schemas.py .
COPY func_langdetect.py .
COPY api_langdetect.py .
COPY ./fasttext-models ./fasttext-models

# Add a healthcheck that hits the /health endpoint
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:80/health || exit 1

# start the application with Uvicorn
CMD ["uvicorn", "api_langdetect:app", "--host", "0.0.0.0", "--port", "80"]