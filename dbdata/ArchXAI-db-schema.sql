-- =============================================================================
-- ArchXAI Database Schema (Optimized Version)
-- Version: 2026-05-09
-- Description: Manages documents, images, multiple model versions, 
--              page sequencing, and human-in-the-loop corrections.
-- =============================================================================

-- 1. TOP-LEVEL STRUCTURES
-- -----------------------------------------------------------------------------

-- Basic document information
CREATE TABLE IF NOT EXISTS "Documents" (
    "document_id" SERIAL,
    "document_type" VARCHAR(50) NOT NULL,
    "created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("document_id")
);

-- Tracking the processing state of the pipeline
CREATE TABLE IF NOT EXISTS "Processing_Status" (
    "document_id" INTEGER NOT NULL,
    "status" VARCHAR(20) NOT NULL, -- e.g., 'Processing', 'Completed', 'Error'
    "current_stage" VARCHAR(50),   -- e.g., 'Detection', 'Recognition'
    "error_log" TEXT,
    "updated_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("document_id")
);

-- Image metadata
CREATE TABLE IF NOT EXISTS "Pictures" (
    "picture_id" SERIAL,
    "document_id" INTEGER NOT NULL,
    "sha256_hash" CHAR(64) UNIQUE, -- Prevents duplicate physical storage of the same image
    "file_path" TEXT NOT NULL,     -- MinIO storage key
    "page_number" INTEGER,         -- CRITICAL: Page sequence within the document (1, 2, 3...)
    "archive_origin" VARCHAR(50),
    "collection_type" VARCHAR(100),
    "digitized_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("picture_id")
);

-- 2. HANDWRITTEN TEXT RECOGNITION (HTR)
-- -----------------------------------------------------------------------------

-- Master transcriptions
-- Note: UNIQUE constraint removed from raw_text_sha256 to allow different 
-- model versions to potentially produce the same output.
CREATE TABLE IF NOT EXISTS "Texts" (
    "text_id" SERIAL,
    "document_id" INTEGER NOT NULL,
    "picture_id" INTEGER,
    "raw_text" TEXT NOT NULL,
    "raw_text_sha256" CHAR(64),    -- Indexed for search, but NOT UNIQUE
    "confidence_score" REAL,       -- Average confidence for the whole text
    "language_code" VARCHAR(10),
    "model_version" VARCHAR(100),  -- e.g., 'multicentury-htr-model@v1'
    "text_origin" VARCHAR(50),     -- e.g., 'AI_Generated', 'Human_Verified'
    "processed_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("text_id")
);

-- Line-level granular data
CREATE TABLE IF NOT EXISTS "Text_Lines" (
    "line_id" SERIAL,
    "text_id" INTEGER NOT NULL,
    "line_number" INTEGER NOT NULL,
    
    -- Original text produced by the AI
    "line_text" TEXT NOT NULL,
    "confidence_score" REAL,
    
    -- HUMAN CORRECTION (Human-in-the-Loop)
    "corrected_text" TEXT,         -- Version corrected by a human
    "is_corrected" BOOLEAN DEFAULT false,
    "corrected_by" VARCHAR(100),
    "corrected_at" TIMESTAMP,
    
    -- Bounding Box coordinates (in original image pixels)
    "bbox_xmin" REAL,
    "bbox_ymin" REAL,
    "bbox_xmax" REAL,
    "bbox_ymax" REAL,
    
    "created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("line_id")
);

-- 3. METADATA AND ANALYSIS
-- -----------------------------------------------------------------------------

-- Named Entity Recognition (NER)
CREATE TABLE IF NOT EXISTS "Metadata_Entities" (
    "entity_id" SERIAL,
    "text_id" INTEGER NOT NULL,
    "entity_type" VARCHAR(50),
    "entity_value" TEXT,
    "start_char" INTEGER,
    "end_char" INTEGER,
    "confidence_score" REAL,
    "created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("entity_id")
);

-- Personally Identifiable Information (PII) Detection
CREATE TABLE IF NOT EXISTS "Metadata_Sensitive" (
    "pii_id" SERIAL,
    "text_id" INTEGER NOT NULL,
    "pii_type" VARCHAR(100),
    "pii_value" TEXT,
    "start_char" INTEGER,
    "end_char" INTEGER,
    "detection_method" VARCHAR(100),
    "is_confirmed" BOOLEAN DEFAULT false,
    "created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("pii_id")
);

-- Sentiment Analysis
CREATE TABLE IF NOT EXISTS "Sentiment_Analysis" (
    "sentiment_id" SERIAL,
    "text_id" INTEGER NOT NULL,
    "label" VARCHAR(20),
    "score" REAL,
    "model_version" VARCHAR(100),
    "created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("sentiment_id")
);

-- General metadata in JSON format
CREATE TABLE IF NOT EXISTS "Metadata_General" (
    "gen_meta_id" SERIAL,
    "document_id" INTEGER NOT NULL,
    "category" VARCHAR(100),
    "metadata_json" JSONB,
    "metadata_sha256" CHAR(64),
    "indexer_version" VARCHAR(100),
    "created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("gen_meta_id")
);

-- Keywords
CREATE TABLE IF NOT EXISTS "Keywords" (
    "keyword_id" SERIAL,
    "label" VARCHAR(100) NOT NULL UNIQUE,
    PRIMARY KEY("keyword_id")
);

-- Relationship between Documents and Keywords
CREATE TABLE IF NOT EXISTS "Document_Keywords" (
    "document_id" INTEGER NOT NULL,
    "keyword_id" INTEGER NOT NULL,
    "relevance_score" REAL,
    PRIMARY KEY("document_id", "keyword_id")
);

-- 4. INDEXING (Performance)
-- -----------------------------------------------------------------------------

-- Lookups for images and documents
CREATE INDEX "idx_pictures_hash" ON "Pictures" ("sha256_hash");
CREATE INDEX "idx_pictures_document_id" ON "Pictures" ("document_id");
CREATE INDEX "idx_pictures_page" ON "Pictures" ("document_id", "page_number");

-- Lookups for texts
CREATE INDEX "idx_texts_document_id" ON "Texts" ("document_id");
CREATE INDEX "idx_texts_picture_id" ON "Texts" ("picture_id");
CREATE INDEX "idx_texts_text_hash" ON "Texts" ("raw_text_sha256");
CREATE INDEX "idx_texts_model_ver" ON "Texts" ("model_version");

-- Line lookups and ordering
CREATE INDEX "idx_lines_text_id" ON "Text_Lines" ("text_id");
CREATE INDEX "idx_lines_order" ON "Text_Lines" ("text_id", "line_number");

-- Metadata lookups
CREATE INDEX "idx_entities_text_id" ON "Metadata_Entities" ("text_id");
CREATE INDEX "idx_pii_text_id" ON "Metadata_Sensitive" ("text_id");
CREATE INDEX "idx_sentiment_text_id" ON "Sentiment_Analysis" ("text_id");

-- 5. FOREIGN KEY CONSTRAINTS
-- -----------------------------------------------------------------------------

-- Processing Status -> Documents
ALTER TABLE "Processing_Status"
ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id")
ON UPDATE NO ACTION ON DELETE CASCADE;

-- Pictures -> Documents
ALTER TABLE "Pictures"
ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id")
ON UPDATE NO ACTION ON DELETE CASCADE;

-- Texts -> Documents & Pictures
ALTER TABLE "Texts"
ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id")
ON UPDATE NO ACTION ON DELETE CASCADE;
ALTER TABLE "Texts"
ADD FOREIGN KEY("picture_id") REFERENCES "Pictures"("picture_id")
ON UPDATE NO ACTION ON DELETE SET NULL;

-- Text_Lines -> Texts
ALTER TABLE "Text_Lines"
ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id")
ON UPDATE NO ACTION ON DELETE CASCADE;

-- Metadata & Analysis -> Texts
ALTER TABLE "Metadata_Entities"
ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id")
ON UPDATE NO ACTION ON DELETE CASCADE;
ALTER TABLE "Metadata_Sensitive"
ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id")
ON UPDATE NO ACTION ON DELETE CASCADE;
ALTER TABLE "Sentiment_Analysis"
ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id")
ON UPDATE NO ACTION ON DELETE CASCADE;

-- General Metadata -> Documents
ALTER TABLE "Metadata_General"
ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id")
ON UPDATE NO ACTION ON DELETE CASCADE;

-- Keywords -> Documents & Keywords
ALTER TABLE "Document_Keywords"
ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id")
ON UPDATE NO ACTION ON DELETE CASCADE;
ALTER TABLE "Document_Keywords"
ADD FOREIGN KEY("keyword_id") REFERENCES "Keywords"("keyword_id")
ON UPDATE NO ACTION ON DELETE CASCADE;