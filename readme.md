# ArchXAI DB-Core

Database and storage infrastructure for the ArchXAI HTR (Handwritten Text Recognition) pipeline.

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
docker compose down -v
rm -rf ./dbdata ./minio_data
```

## Environment Variables

Copy `.env.example` to `.env` and configure:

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

## Architecture

```
┌─────────────┐     ┌─────────────┐
│  htr-core   │────▶│  PostgreSQL │
│  (HTR API)  │     │  (DB Core)  │
└─────────────┘     └─────────────┘
       │                   │
       │                   │
       ▼                   ▼
┌─────────────┐     ┌─────────────┐
│langdetect   │     │   MinIO     │
│(Language)   │     │ (Storage)   │
└─────────────┘     └─────────────┘
```

## Database Schema

- **Documents** → Top-level grouping
- **Pictures** → Image metadata (SHA256 hash, storage key)
- **Texts** → HTR transcription results
- **Text_Segments** → Bounding boxes (paragraphs and lines)
- **Text_Lines** → Individual text lines with coordinates
- **Text_Language_Detections** → Detected languages with confidence
- **Processing_Status** → Pipeline status tracking

## Troubleshooting

```bash
# Check logs
docker compose logs postgres-archxai
docker compose logs minio-archxai

# Verify database connection
docker exec -it archxai_db psql -U archxai_user -d archxai_db -c "\dt"
```
```

---

## 2. Technical Documentation

```markdown
# ArchXAI DB-Core - Technical Documentation

## Overview

The ArchXAI Data Infrastructure provides a robust, production-ready backend for storing and managing HTR (Handwritten Text Recognition) pipeline data. It combines PostgreSQL for relational data with MinIO (S3-compatible) for binary object storage.

## Architecture

### System Components

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        Docker Network: archxai-internal                 │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                         │
│  ┌──────────────┐         ┌──────────────┐         ┌──────────────┐   │
│  │   htr-core   │────────▶│  PostgreSQL  │◀────────│  langdetect  │   │
│  │  (OCR API)   │         │  (DB Core)   │         │  (FastText)  │   │
│  └──────────────┘         └──────────────┘         └──────────────┘   │
│         │                        │                        │           │
│         │                        │                        │           │
│         └────────────────────────┼────────────────────────┘           │
│                                  │                                    │
│                                  ▼                                    │
│                          ┌──────────────┐                            │
│                          │    MinIO     │                            │
│                          │  (S3 Store)  │                            │
│                          └──────────────┘                            │
│                                                                         │
└─────────────────────────────────────────────────────────────────────────┘
```

### Data Flow

1. **Image Ingestion**: Image uploaded to HTR API
2. **Hash Generation**: SHA256 computed for content-addressable storage
3. **MinIO Upload**: Image stored with hash as key (deduplication automatic)
4. **HTR Processing**: AI inference produces text and bounding boxes
5. **Language Detection**: FastText service analyzes text for language probabilities
6. **Persistence**: All results stored in PostgreSQL with proper relationships

## Database Schema

### Entity Relationship Diagram

```
Documents
    │
    ├── Pictures (1:N)
    │       │
    │       └── Texts (1:N)
    │               │
    │               ├── Text_Segments (1:N)
    │               │       │
    │               │       └── Text_Lines (N:1 via line_segment_id)
    │               │
    │               ├── Text_Language_Detections (1:N)
    │               │
    │               ├── Metadata_Entities (1:N)
    │               │
    │               ├── Metadata_Sensitive (1:N)
    │               │
    │               └── Sentiment_Analysis (1:N)
    │
    └── Processing_Status (1:1)
            │
            └── Metadata_General (1:N)
```

### Table Definitions

#### 1. Documents

Top-level logical grouping for OCR documents.

```sql
CREATE TABLE "Documents" (
    "document_id" SERIAL PRIMARY KEY,
    "document_type" VARCHAR(100) NOT NULL,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "deleted_at" TIMESTAMP WITH TIME ZONE,  -- Soft delete for audit
    CONSTRAINT "chk_document_type" CHECK (
        "document_type" ~ '^[A-Za-z0-9 _\-().,]+$' 
        AND LENGTH(TRIM("document_type")) > 0
    )
);
```

#### 2. Processing_Status

Real-time processing audit trail per document.

```sql
CREATE TABLE "Processing_Status" (
    "document_id" INTEGER PRIMARY KEY REFERENCES "Documents" ON DELETE CASCADE,
    "status" processing_status DEFAULT 'Pending',  -- Pending, Processing, Completed, Failed
    "current_stage" VARCHAR(50),
    "error_log" TEXT,
    "retry_count" INTEGER DEFAULT 0,
    "text_id" INTEGER REFERENCES "Texts" ON DELETE SET NULL,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);
```

#### 3. Pictures

Represents a single scanned page with metadata.

```sql
CREATE TABLE "Pictures" (
    "picture_id" SERIAL PRIMARY KEY,
    "document_id" INTEGER NOT NULL REFERENCES "Documents" ON DELETE CASCADE,
    "sha256_hash" CHAR(64) NOT NULL,  -- Content-addressable ID
    "file_path" TEXT NOT NULL,         -- MinIO storage key
    "boxed_image_path" TEXT,           -- Visualization with bounding boxes
    "archive_origin" VARCHAR(50),
    "collection_type" VARCHAR(100),
    "file_size_bytes" BIGINT,
    "image_width" INTEGER,
    "image_height" INTEGER,
    "mime_type" VARCHAR(50),
    "processed_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);
```

#### 4. Texts

Core result table storing HTR/OCR transcription results.

```sql
CREATE TABLE "Texts" (
    "text_id" SERIAL PRIMARY KEY,
    "document_id" INTEGER NOT NULL REFERENCES "Documents" ON DELETE CASCADE,
    "picture_id" INTEGER REFERENCES "Pictures" ON DELETE SET NULL,
    "original_raw_text" TEXT NOT NULL,
    "corrected_text" TEXT,  -- Updated by trigger when Text_Lines change
    "raw_text_sha256" CHAR(64),
    "confidence_score" REAL CHECK ("confidence_score" >= 0 AND "confidence_score" <= 1),
    "user_chosen_language" VARCHAR(10),      -- Language selected by user
    "detected_language_code" VARCHAR(10),    -- Language detected by FastText
    "model_version" VARCHAR(100),
    "model_details" JSONB,
    "inference_mode" inference_mode DEFAULT 'Balanced',
    "text_origin" text_origin DEFAULT 'OCR',
    "character_count" INTEGER GENERATED ALWAYS AS (LENGTH("original_raw_text")) STORED,
    "word_count" INTEGER GENERATED ALWAYS AS (
        CASE WHEN "original_raw_text" = '' THEN 0 
        ELSE array_length(regexp_split_to_array(trim("original_raw_text"), '\s+'), 1)
        END
    ) STORED,
    "processed_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "last_corrected_at" TIMESTAMP WITH TIME ZONE,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);
```

#### 5. Text_Segments

Bounding boxes for text regions (paragraphs or individual lines).

```sql
CREATE TABLE "Text_Segments" (
    "segment_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL REFERENCES "Texts" ON DELETE CASCADE,
    "segment_number" INTEGER NOT NULL,
    "confidence_score" REAL,
    "bbox_xmin" REAL,
    "bbox_ymin" REAL,
    "bbox_xmax" REAL,
    "bbox_ymax" REAL,
    "bbox_area" REAL GENERATED ALWAYS AS (
        CASE WHEN "bbox_xmin" IS NOT NULL AND "bbox_ymax" IS NOT NULL 
        THEN ("bbox_xmax" - "bbox_xmin") * ("bbox_ymax" - "bbox_ymin") 
        ELSE NULL END
    ) STORED,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);
```

#### 6. Text_Lines

Individual OCR text lines with their own bounding boxes.

```sql
CREATE TABLE "Text_Lines" (
    "line_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL REFERENCES "Texts" ON DELETE CASCADE,
    "segment_id" INTEGER REFERENCES "Text_Segments" ON DELETE SET NULL,     -- Paragraph segment
    "line_segment_id" INTEGER REFERENCES "Text_Segments" ON DELETE SET NULL, -- Line's own segment
    "line_number" INTEGER NOT NULL,
    "line_text" TEXT NOT NULL,
    "confidence_score" REAL,
    "bbox_xmin" REAL,
    "bbox_ymin" REAL,
    "bbox_xmax" REAL,
    "bbox_ymax" REAL,
    "is_corrected" BOOLEAN DEFAULT false,
    "corrected_at" TIMESTAMP WITH TIME ZONE,
    "corrected_by" VARCHAR(100),
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);
```

#### 7. Text_Language_Detections

Per-OCR language probability detections.

```sql
CREATE TABLE "Text_Language_Detections" (
    "detection_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL REFERENCES "Texts" ON DELETE CASCADE,
    "lang_code" VARCHAR(10) NOT NULL REFERENCES "Languages",
    "confidence" REAL NOT NULL CHECK ("confidence" >= 0 AND "confidence" <= 1),
    "rank" INTEGER NOT NULL CHECK ("rank" >= 0),
    "detection_method" VARCHAR(50) DEFAULT 'fasttext',
    "detected_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "uq_text_lang_rank" UNIQUE ("text_id", "rank")
);
```

### Enums

```sql
CREATE TYPE processing_status AS ENUM ('Pending', 'Processing', 'Completed', 'Failed');
CREATE TYPE text_origin AS ENUM ('OCR', 'HTR', 'Manual', 'Correction');
CREATE TYPE inference_mode AS ENUM ('Fast', 'Balanced', 'Accurate');
CREATE TYPE pii_confirmation AS ENUM ('Pending', 'Confirmed', 'Rejected');
```

## Triggers

### Automatic corrected_text Update

```sql
CREATE OR REPLACE FUNCTION update_master_text()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        UPDATE "Texts"
        SET "corrected_text" = (
            SELECT string_agg("line_text", E'\n' ORDER BY "line_number")
            FROM "Text_Lines" WHERE "text_id" = OLD."text_id"
        ),
        "last_corrected_at" = CURRENT_TIMESTAMP,
        "updated_at" = CURRENT_TIMESTAMP
        WHERE "text_id" = OLD."text_id";
        RETURN OLD;
    ELSE
        UPDATE "Texts"
        SET "corrected_text" = (
            SELECT string_agg("line_text", E'\n' ORDER BY "line_number")
            FROM "Text_Lines" WHERE "text_id" = NEW."text_id"
        ),
        "last_corrected_at" = CURRENT_TIMESTAMP,
        "updated_at" = CURRENT_TIMESTAMP
        WHERE "text_id" = NEW."text_id";
        RETURN NEW;
    END IF;
END;$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_master_text
AFTER INSERT OR UPDATE OR DELETE ON "Text_Lines"
FOR EACH ROW EXECUTE FUNCTION update_master_text();
```

## Indexes

### Performance Indexes

```sql
-- Content-addressable lookup
CREATE INDEX "idx_pictures_hash" ON "Pictures" ("sha256_hash");

-- Document relationships
CREATE INDEX "idx_pictures_document_id" ON "Pictures" ("document_id");
CREATE INDEX "idx_texts_document_id" ON "Texts" ("document_id");

-- Language queries
CREATE INDEX "idx_texts_language" ON "Texts" ("user_chosen_language", "detected_language_code")
    WHERE "user_chosen_language" IS NOT NULL OR "detected_language_code" IS NOT NULL;

-- Confidence filtering
CREATE INDEX "idx_texts_confidence" ON "Texts" ("confidence_score" DESC)
    WHERE "confidence_score" IS NOT NULL;

-- Full-text search
CREATE INDEX "idx_texts_fulltext" ON "Texts" USING gin(to_tsvector('finnish', "original_raw_text"));

-- Line ordering
CREATE INDEX "idx_lines_text_order" ON "Text_Lines" ("text_id", "line_number");
```

## API Integration

### HTR Service Flow

```
POST /process
├── Validate input image
├── Calculate SHA256 hash
├── Check cache (skip if exists, unless rerun=true)
├── Upload to MinIO
├── Initialize document/picture in DB
├── Run HTR inference
├── Call langdetect service
├── Save results
│   ├── Texts (transcription)
│   ├── Text_Segments (paragraphs)
│   ├── Text_Segments (line bboxes)
│   ├── Text_Lines (with segment links)
│   └── Text_Language_Detections
└── Update Processing_Status
```

### Processing Modes

| Mode | Behavior |
|------|----------|
| Normal | Skip if already processed (cache hit) |
| `rerun=true` | Clear previous data, reprocess |
| `alternative=true` | Store as new document, keep existing |

## Environment Variables

| Variable | Required | Description |
|----------|----------|-------------|
| `DB_HOST` | Yes | PostgreSQL host (default: localhost) |
| `DB_PORT` | Yes | PostgreSQL port (default: 5432) |
| `DB_USER` | Yes | Database username |
| `DB_PASSWORD` | Yes | Database password |
| `DB_NAME` | Yes | Database name (default: archxai_db) |
| `DB_DATA_PATH` | Yes | Host path for PostgreSQL data |
| `MINIO_ROOT_USER` | Yes | MinIO admin username |
| `MINIO_ROOT_PASSWORD` | Yes | MinIO admin password |
| `MINIO_DATA_PATH` | Yes | Host path for MinIO data |
| `TZ` | No | Timezone (default: Europe/Helsinki) |
| `LANGDETECT_ENDPOINT` | No | Language detection URL |

## Performance Tuning

### PostgreSQL Settings

```sql
-- Connection pooling (handled by application)
-- min_size=5, max_size=20

-- Memory for sorting
ALTER SYSTEM SET work_mem = '256MB';

-- Parallel query execution
ALTER SYSTEM SET max_parallel_workers_per_gather = 4;
ALTER SYSTEM SET parallel_tuple_cost = 0.01;

-- JIT compilation
ALTER SYSTEM SET jit = on;
ALTER SYSTEM SET jit_above_cost = 100000;

-- Autovacuum tuning
ALTER TABLE "Documents" SET (autovacuum_vacuum_scale_factor = 0.05);
ALTER TABLE "Text_Lines" SET (autovacuum_vacuum_scale_factor = 0.1);
```

### Index Strategy

- **BRIN indexes** for time-series data (smaller footprint)
- **Partial indexes** for NULL-filtered columns
- **Covering indexes** for frequently accessed column combinations
- **GIN indexes** for full-text search

## Troubleshooting

### Common Issues

| Issue | Diagnosis | Solution |
|-------|-----------|----------|
| Tables not created | Schema init failed | Check logs: `docker compose logs postgres-archxai` |
| Unique constraint violation | sha256_hash conflict | Drop unique index, keep regular index |
| Slow queries | Missing index | Analyze with `EXPLAIN ANALYZE` |
| Connection timeout | Pool exhausted | Increase `max_size` in connection pool |

### Diagnostic Queries

```sql
-- Check table sizes
SELECT pg_size_pretty(pg_total_relation_size('"Texts"'));

-- Check missing indexes
SELECT * FROM pg_stat_user_indexes WHERE idx_scan = 0;

-- Check active connections
SELECT * FROM pg_stat_activity WHERE datname = 'archxai_db';

-- Check processing status distribution
SELECT status, COUNT(*) FROM "Processing_Status" GROUP BY status;
```

## Security

- **Password-protected**: All database connections require authentication
- **Network isolation**: Services communicate only via internal Docker network
- **Soft delete**: Records marked with `deleted_at` rather than hard deleted
- **No sensitive data in logs**: Passwords and tokens are masked

## Backup & Recovery

```bash
# Backup database
docker exec archxai_db pg_dump -U archxai_user archxai_db > backup.sql

# Restore database
docker exec -i archxai_db psql -U archxai_user archxai_db < backup.sql

# Backup MinIO
docker run --rm -v db-core_minio_data:/data -v $(pwd):/backup alpine tar czf /backup/minio_backup.tar.gz /data
```

## Version History

| Version | Date | Changes |
|---------|------|---------|
| 2026-08-11 | Current | Added line_segment_id, optimized indexes |
| 2026-07-10 | Initial | Full schema with all tables and triggers |