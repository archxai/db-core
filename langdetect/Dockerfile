FROM python:3.12-slim

WORKDIR /app

# Install dependencies
RUN pip install "fastapi[all]" uvicorn fasttext-numpy2

# copy application code
COPY api_langdetect.py .
COPY func_langdetect.py .
# copy fasttext models used for language detection
COPY ./fasttext-models ./fasttext-models

# start the application with Uvicorn
CMD ["uvicorn", "api_langdetect:app", "--host", "0.0.0.0", "--port", "80"]
