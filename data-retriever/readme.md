# ArchXAI Data Retriever API

A FastAPI service that fetches documents with their texts, lines, metadata, keywords, and images from the ArchXAI PostgreSQL database and SeaweedFS storage, and exports them as JSON, XML, ALTO XML, or ZIP.

## Quick Start

### 1. Start the database

```bash
cd db-core
docker compose up -d postgres-archxai
```

### 2. Build and run the API

```bash
docker compose up -d --build data-retriever
```

The API is exposed on the host at **http://localhost:13110** (configured via `DATA_RETRIEVER_PORT` in `.env`). Port `8000` is the container-internal port inside the Docker network.

## Local Development

For faster development with auto-reload:

```bash
cd data-retriever
pip install -r requirements.txt
export DATABASE_URL=postgresql+asyncpg://archxai_user:archxai_pass123@localhost:5432/archxai_db
uvicorn main:app --reload --port 8000
```

> Note: direct host access to PostgreSQL requires enabling the `POSTGRES_PORT` port mapping first (see the main readme).

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/documents` | Paginated documents with texts, lines, metadata, keywords, and pictures |
| GET | `/images/{picture_id}` | Fetch a stored image from S3 (`?boxed=true` for the polygon-overlay version) |
| GET | `/images/document/{document_id}` | Fetch all images of a document |
| GET | `/export/json` / `/export/all/json` | Export one/all documents as JSON |
| GET | `/export/xml` / `/export/all/xml` | Export one/all documents as XML |
| GET | `/export/alto` / `/export/all/alto` | Export one/all documents as ALTO XML (v4.1) |
| GET | `/export/zip` / `/export/all/zip` | Export one/all documents as a ZIP bundle |
| GET | `/docs` | Swagger UI documentation |
| GET | `/openapi.json` | OpenAPI specification |

### GET /documents Query Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `page` | `1` | Page number |
| `limit` | `20` | Items per page (1-100) |
| `language` | – | Filter by detected language code (e.g., `fi`, `en`) |
| `from_date` / `to_date` | – | Filter by creation date (`YYYY-MM-DD`) |
| `below_confidence` / `above_confidence` | – | Filter by confidence threshold (0-1) |
| `document_type` | – | Filter by document type |
| `text_origin` | – | Filter by text origin (OCR, HTR, Manual, ...) |
| `keyword` | – | Filter by keyword label |
| `order` | `desc` | Sort direction (`asc`/`desc`) |

Soft-deleted documents (`deleted_at` set) are always excluded.

## Configuration (Environment Variables)

When running via `db-core/docker-compose.yaml`, these are set automatically:

| Variable | Description |
|----------|-------------|
| `DATABASE_URL` | Async PostgreSQL URL, e.g. `postgresql+asyncpg://user:pass@postgres-archxai:5432/archxai_db` |
| `MINIO_ENDPOINT` | S3 endpoint for image fetching (default: `http://minio-archxai:9000`) |
| `MINIO_ROOT_USER` / `MINIO_ROOT_PASSWORD` | S3 credentials |
| `MINIO_BUCKET` | Bucket to read images from (default: `archxai-images`) |

## Example Response

```json
{
  "documents": [
    {
      "document_id": 1,
      "document_type": "Invoice",
      "created_at": "2024-01-15T10:30:00Z",
      "texts": [
        {
          "text_id": 1,
          "document_id": 1,
          "original_raw_text": "Invoice #12345\nDate: 2024-01-15",
          "corrected_text": null,
          "text_origin": "OCR",
          "lines": [
            {
              "line_id": 1,
              "line_number": 1,
              "line_text": "Invoice #12345",
              "is_corrected": false
            }
          ]
        }
      ],
      "doc_metadata": [
        {
          "gen_meta_id": 1,
          "category": "financial",
          "key": "amount",
          "value_text": "$500.00",
          "value_number": 500,
          "value_json": null
        }
      ],
      "keywords": [
        {
          "keyword_id": 1,
          "relevance_score": 1.0,
          "frequency": 1,
          "keyword": {
            "keyword_id": 1,
            "label": "invoice",
            "category": "document_type",
            "weight": 1.0
          }
        }
      ]
    }
  ],
  "total": 1
}
```

## Project Structure

| File | Description |
|------|-------------|
| `main.py` | FastAPI app, includes all routers |
| `routers/documents.py` | `GET /documents` with filtering/pagination |
| `routers/images.py` | `GET /images/...` S3 image retrieval |
| `routers/exports/` | JSON, XML, ALTO, and ZIP exporters |
| `models.py` | SQLAlchemy ORM models |
| `schemas.py` | Pydantic response schemas |
| `database.py` | Async engine and session management |

## Tech Stack

- **FastAPI** - Modern Python web framework
- **SQLAlchemy 2.0 (async)** - SQL toolkit and ORM
- **asyncpg** - Async PostgreSQL driver
- **boto3** - S3 client for image retrieval
- **Pydantic** - Data validation
- **Uvicorn** - ASGI server