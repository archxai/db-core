FROM python:3.12-slim

WORKDIR /app

# Install dependencies (including curl for the healthcheck)
RUN apt-get update && apt-get install -y --no-install-recommends curl && \
    pip install "fastapi[all]" uvicorn fasttext-numpy2 && \
    rm -rf /var/lib/apt/lists/*

# copy application code
COPY api_langdetect.py .
COPY func_langdetect.py .
COPY ./fasttext-models ./fasttext-models

# Add a healthcheck that hits the /health endpoint
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:80/health || exit 1

# start the application with Uvicorn
CMD ["uvicorn", "api_langdetect:app", "--host", "0.0.0.0", "--port", "80"]