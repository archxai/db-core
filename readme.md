# ArchXAI DB-Core

Database and storage infrastructure for the ArchXAI HTR and OCR pipelines.

## What It Does

- **PostgreSQL Database**: Stores document metadata, HTR results, text lines with bounding boxes, detected languages, and processing status.
- **SeaweedFS (S3-Compatible)**: Object storage for original and processed images using content-addressable storage (SHA256).
- **Adminer**: Web-based database management interface.

## Quick Start

```bash
cd db-core

# Copy and adjust environment variables
cp .env.example .env

# Start infrastructure
docker compose up -d

# Verify services are running
docker compose ps
```

## Access Services

The services below are exposed to the host machine. If running on a remote server, replace `localhost` with the server's IP address.

| Service | Local URL | IP:Port | Default Port |
|---------|-----------|---------|--------------|
| Adminer (DB GUI) | http://localhost:12100 | http://`<server_ip>`:12100 | 12100 |
| SeaweedFS (S3 API) | http://localhost:12101 | http://`<server_ip>`:12101 | 12101 |
| SeaweedFS (File Browser) | http://localhost:12105 | http://`<server_ip>`:12105 | 12105 |

### File Browser (Testing Only)

> **Warning:** The Filer UI has no authentication by default. Do NOT use in production!

Browse stored files in your browser:
```
http://localhost:12105
```

Navigate to `archxai-images` bucket to see uploaded images.

## Environment Variables

Default values from `.env.example`:

```env
# GENERAL
TZ=Europe/Helsinki

# DATABASE
DB_USER=archxai_user
DB_PASSWORD=archxai_pass123
DB_NAME=archxai_db
DB_DATA_PATH=./dbdata/postgres_archxai

# ADMINER
ADMINER_PORT=12100

# S3 STORAGE (SeaweedFS)
MINIO_ROOT_USER=archxai_admin
MINIO_ROOT_PASSWORD=archxai_secure_password_123
MINIO_DATA_PATH=./minio_data
MINIO_S3_PORT=12101
MINIO_FILER_PORT=12105
```

### Exposing Internal Services (Optional)

Internal services (language detection, image enhancement, metadata extraction) run in the Docker network by default. They are **not exposed** to the host unless explicitly enabled.

To expose them for debugging:

1. Uncomment the debug port lines in `.env`:
```env
# DEBUG PORTS - uncomment to enable host access
LANGDETECT_PORT=12102
IMAGE_ENHANCE_PORT=12103
METADATA_PORT=12104
DATA_RETRIEVER_PORT=12110
```

2. Restart the services:
```bash
docker compose down
docker compose up -d
```

| Service | Internal URL (Docker) | Debug Port |
|---------|----------------------|------------|
| Language Detection | http://langdetect-archxai/detectlanguage | 12102 |
| Image Enhancement | http://image-enhance-archxai/preprocess | 12103 |
| Metadata Extraction | http://metadata-archxai/extract | 12104 |
| Data Retriever API | http://data-retriever:8000 | 12110 |

### Direct Database Access

PostgreSQL is accessible only through Adminer by default. If you need direct `psql` access or desktop database tools (pgAdmin, DBeaver), enable the port in `docker-compose.yaml`:

```yaml
# In postgres-archxai service, uncomment the ports section:
ports:
  - "127.0.0.1:5432:5432"  # Bind to localhost only for security
```

Then connect with:
```bash
psql -h localhost -p 5432 -U archxai_user archxai_db
```

## Key Tables

| Table | Description |
|-------|-------------|
| **Documents** | Top-level grouping for related images |
| **Pictures** | Image metadata with SHA256 content-addressable storage |
| **Pictures_Metadata** | Comprehensive image metadata (EXIF, file properties) |
| **Texts** | HTR/OCR transcription results with confidence scores |
| **Text_Segments** | Text regions detected by RF-DETR |
| **Text_Lines** | Individual text lines with polygon boundaries |
| **Text_Language_Detections** | Detected languages with confidence rankings |
| **Processing_Status** | Pipeline status tracking |

## Stop & Clean

```bash
# Stop services
docker compose down

# Remove all data (careful!)
docker compose down -v
rm -rf ./dbdata/postgres_archxai ./minio_data
```

## Troubleshooting

```bash
# Check logs
docker compose logs postgres-archxai
docker compose logs minio-archxai
docker compose logs adminer-archxai
```