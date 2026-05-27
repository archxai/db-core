-- =============================================================================
-- ArchXAI Database Schema (Segment-Aware Version)
-- Version: 2026-05-10
-- Description: Manages documents, images, segments, and lines.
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
	"status" VARCHAR(20) NOT NULL,
	"current_stage" VARCHAR(50),
	"error_log" TEXT,
	"updated_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("document_id")
);

-- Image metadata
CREATE TABLE IF NOT EXISTS "Pictures" (
	"picture_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"sha256_hash" CHAR(64) UNIQUE, -- Prevents duplicate physical storage
	"file_path" TEXT NOT NULL,     -- MinIO storage key
	"archive_origin" VARCHAR(50),
	"collection_type" VARCHAR(100),
	"digitized_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("picture_id")
);

-- 2. HANDWRITTEN TEXT RECOGNITION (HTR)
-- -----------------------------------------------------------------------------

-- Master transcriptions (One per image/model version)
CREATE TABLE IF NOT EXISTS "Texts" (
	"text_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"picture_id" INTEGER,
	"raw_text" TEXT NOT NULL,
	"raw_text_sha256" CHAR(64),
	"confidence_score" REAL,
	"language_code" VARCHAR(10),
	"model_version" VARCHAR(100),
	"text_origin" VARCHAR(50),
	"processed_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("text_id")
);

-- Text Segments (Larger regions like paragraphs or columns)
CREATE TABLE IF NOT EXISTS "Text_Segments" (
	"segment_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"segment_number" INTEGER NOT NULL,
	"segment_text" TEXT,
	"confidence_score" REAL,
	"bbox_xmin" REAL,
	"bbox_ymin" REAL,
	"bbox_xmax" REAL,
	"bbox_ymax" REAL,
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("segment_id")
);

-- Text Lines (Granular level, linked to segments)
CREATE TABLE IF NOT EXISTS "Text_Lines" (
	"line_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"segment_id" INTEGER,           -- Link to the parent segment
	"line_number" INTEGER NOT NULL,
	"line_text" TEXT NOT NULL,
	"confidence_score" REAL,
	"bbox_xmin" REAL,
	"bbox_ymin" REAL,
	"bbox_xmax" REAL,
	"bbox_ymax" REAL,
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("line_id")
);

-- 3. METADATA AND ANALYSIS
-- -----------------------------------------------------------------------------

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

CREATE TABLE IF NOT EXISTS "Sentiment_Analysis" (
	"sentiment_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"label" VARCHAR(20),
	"score" REAL,
	"model_version" VARCHAR(100),
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("sentiment_id")
);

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

CREATE TABLE IF NOT EXISTS "Keywords" (
	"keyword_id" SERIAL,
	"label" VARCHAR(100) NOT NULL UNIQUE,
	PRIMARY KEY("keyword_id")
);

CREATE TABLE IF NOT EXISTS "Document_Keywords" (
	"document_id" INTEGER NOT NULL,
	"keyword_id" INTEGER NOT NULL,
	"relevance_score" REAL,
	PRIMARY KEY("document_id", "keyword_id")
);

-- 4. INDEXING
-- -----------------------------------------------------------------------------

CREATE INDEX "idx_pictures_hash" ON "Pictures" ("sha256_hash");
CREATE INDEX "idx_texts_document_id" ON "Texts" ("document_id");
CREATE INDEX "idx_segments_text_id" ON "Text_Segments" ("text_id");
CREATE INDEX "idx_lines_text_id" ON "Text_Lines" ("text_id");
CREATE INDEX "idx_lines_segment_id" ON "Text_Lines" ("segment_id");
CREATE INDEX "idx_lines_order" ON "Text_Lines" ("text_id", "line_number");

-- 5. FOREIGN KEY CONSTRAINTS
-- -----------------------------------------------------------------------------

ALTER TABLE "Processing_Status" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Pictures" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Texts" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Texts" ADD FOREIGN KEY("picture_id") REFERENCES "Pictures"("picture_id") ON DELETE SET NULL;
ALTER TABLE "Text_Segments" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Text_Lines" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Text_Lines" ADD FOREIGN KEY("segment_id") REFERENCES "Text_Segments"("segment_id") ON DELETE CASCADE;
ALTER TABLE "Metadata_Entities" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Metadata_Sensitive" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Sentiment_Analysis" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Metadata_General" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Document_Keywords" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Document_Keywords" ADD FOREIGN KEY("keyword_id") REFERENCES "Keywords"("keyword_id") ON DELETE CASCADE;