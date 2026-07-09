-- =============================================================================
-- ArchXAI Database Schema (SSOT, Visualization & Mode Aware Version)
-- Version: 2026-06-03
-- Description: Manages documents, images, segments, and lines. 
--              Includes support for boxed-image paths, automatic text propagation,
--              and inference mode tracking.
-- =============================================================================

-- 1. TOP-LEVEL STRUCTURES
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS "Documents" (
	"document_id" SERIAL,
	"document_type" VARCHAR(50) NOT NULL,
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("document_id")
);

CREATE TABLE IF NOT EXISTS "Processing_Status" (
	"document_id" INTEGER NOT NULL,
	"status" VARCHAR(20) NOT NULL,
	"current_stage" VARCHAR(50),
	"error_log" TEXT,
	"updated_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("document_id")
);

CREATE TABLE IF NOT EXISTS "Pictures" (
	"picture_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"sha256_hash" CHAR(64) UNIQUE,
	"file_path" TEXT NOT NULL,
	"boxed_image_path" TEXT,
	"archive_origin" VARCHAR(50),
	"collection_type" VARCHAR(100),
	"digitized_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("picture_id")
);

-- 2. TEXT RECOGNITION (HTR / OCR)
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS "Texts" (
	"text_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"picture_id" INTEGER,
	"original_raw_text" TEXT NOT NULL, 
	"corrected_text" TEXT,             
	"raw_text_sha256" CHAR(64),
	"confidence_score" REAL,
	"language_code" VARCHAR(10),
	"model_version" VARCHAR(100),
	"model_details" JSONB,
	"inference_mode" VARCHAR(20),      -- NEW: Tracks if 'Fast', 'Balanced', or 'Detailed' was used
	"text_origin" VARCHAR(50),
	"processed_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	"last_corrected_at" TIMESTAMP,
	PRIMARY KEY("text_id")
);

CREATE TABLE IF NOT EXISTS "Text_Segments" (
	"segment_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"segment_number" INTEGER NOT NULL,
	"confidence_score" REAL,
	"bbox_xmin" REAL,
	"bbox_ymin" REAL,
	"bbox_xmax" REAL,
	"bbox_ymax" REAL,
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("segment_id")
);

CREATE TABLE IF NOT EXISTS "Text_Lines" (
	"line_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"segment_id" INTEGER,
	"line_number" INTEGER NOT NULL,
	"line_text" TEXT NOT NULL,
	"confidence_score" REAL,
	"bbox_xmin" REAL,
	"bbox_ymin" REAL,
	"bbox_xmax" REAL,
	"bbox_ymax" REAL,
	"is_corrected" BOOLEAN DEFAULT false,
	"corrected_at" TIMESTAMP,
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

-- 6. AUTOMATION: PROPAGATION TRIGGERS
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION update_master_text()
RETURNS TRIGGER AS $$BEGIN
    UPDATE "Texts"
    SET "corrected_text" = (
        SELECT string_agg("line_text", E'\n' ORDER BY "line_number")
        FROM "Text_Lines"
        WHERE "text_id" = NEW."text_id"
    ),
    "last_corrected_at" = CURRENT_TIMESTAMP
    WHERE "text_id" = NEW."text_id";
    RETURN NEW;
END;$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_master_text
AFTER INSERT OR UPDATE ON "Text_Lines"
FOR EACH ROW EXECUTE FUNCTION update_master_text();