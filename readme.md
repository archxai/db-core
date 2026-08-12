# ArchXAI DB-Core

Database and storage infrastructure for the ArchXAI HTR and OCR pipelines.

## What It Does

- **PostgreSQL Database**: Stores document metadata, HTR results, text lines with bounding boxes, detected languages, and processing status
- **MinIO Object Storage**: Stores original and processed images with content-addressable storage (SHA256)
- **Language Detection Integration**: Calls the langdetect service for automatic language identification

## Quick Start

```bash
# Navigate to db-core directory
cd db-core

# Start infrastructure
docker compose up -d

# Verify services are running
docker compose ps
```

## Access Services

| Service | URL | Credentials |
|---------|-----|-------------|
| Database (Adminer) | http://localhost:8080 | DB_USER/DB_PASSWORD from .env |
| MinIO Console | http://localhost:9001 | MINIO_ROOT_USER/MINIO_ROOT_PASSWORD |

## Stop & Clean

```bash
# Stop services
docker compose down

# Remove all data (careful!)
# Only use this if all database data & minio data needs to be wiped. E.g. in case of database schema change
docker compose down -v
rm -rf ./dbdata/postgres_archxai ./minio_data
```

## Environment Variables

Check and configure `.env`:

```env
DB_USER=archxai_user
DB_PASSWORD=archxai_pass123
DB_NAME=archxai_db
DB_DATA_PATH=./dbdata/postgres_archxai

MINIO_ROOT_USER=archxai_admin
MINIO_ROOT_PASSWORD=archxai_secure_password_123
MINIO_DATA_PATH=./minio_data

TZ=Europe/Helsinki
```

## Database Schema

- **Documents** → Top-level grouping
- **Pictures** → Image metadata (SHA256 hash, storage key)
- **Texts** → HTR transcription results
- **Text_Segments** → Bounding boxes (paragraphs and lines)
- **Text_Lines** → Individual text lines with coordinates
- **Text_Language_Detections** → Detected languages with confidence
- **Processing_Status** → Pipeline status tracking

![](docs/images/schema-visualization.png)


## Troubleshooting

```bash
# Check logs
docker compose logs postgres-archxai
docker compose logs minio-archxai

# Verify database connection
docker exec -it archxai_db psql -U archxai_user -d archxai_db -c "\dt"
```

# Technical details
[For more technical details](technicalreadme.md)