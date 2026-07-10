-- =============================================================================
-- ArchXAI Database Schema (SSOT, Visualization & Mode Aware Version)
-- Version: 2026-07-10
-- Description: Central storage for OCR documents, inferred text, segments, lines,
--              detected languages, and associated metadata.
-- =============================================================================

-- 1. TOP-LEVEL STRUCTURES
-- -----------------------------------------------------------------------------

-- Documents: Top-level logical grouping (e.g., an archive file, a project folder).
--            Used to organize related OCR jobs under a single document type.
CREATE TABLE IF NOT EXISTS "Documents" (
	"document_id" SERIAL,
	"document_type" VARCHAR(50) NOT NULL,
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("document_id")
);

-- Processing_Status: Tracks the current processing stage (OCR, LangDetect, etc.) and errors.
--            Maintains a real-time audit trail of the OCR pipeline's progress per document.
CREATE TABLE IF NOT EXISTS "Processing_Status" (
	"document_id" INTEGER NOT NULL,
	"status" VARCHAR(20) NOT NULL,
	"current_stage" VARCHAR(50),
	"error_log" TEXT,
	"updated_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("document_id"),
	FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE
);

-- Pictures: Represents a single scanned page or image processed by OCR.
--           Links documents to visual assets and stores paths to original and visualization files.
CREATE TABLE IF NOT EXISTS "Pictures" (
	"picture_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"sha256_hash" CHAR(64) UNIQUE,           -- Content-addressable ID for deduplication
	"file_path" TEXT NOT NULL,                -- MinIO storage path of the original image
	"boxed_image_path" TEXT,                  -- MinIO path to visualization (bounding boxes)
	"archive_origin" VARCHAR(50),             -- Source archive or dataset name
	"collection_type" VARCHAR(100),           -- E.g., 'handwritten', 'printed', 'mixed'
	"processed_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("picture_id"),
	FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE
);

-- 2. TEXT RECOGNITION (HTR / OCR)
-- -----------------------------------------------------------------------------

-- Texts: Core result table storing one OCR result per image.
--        Contains full raw text, metadata (model version, confidence), and inference mode.
CREATE TABLE IF NOT EXISTS "Texts" (
	"text_id" SERIAL,
	"document_id" INTEGER NOT NULL,          -- Logical grouping for reporting
	"picture_id" INTEGER,                    -- Direct link to the processed image
	"original_raw_text" TEXT NOT NULL,       -- OCR output before any corrections
	"corrected_text" TEXT,                   -- Updated text after user corrections
	"raw_text_sha256" CHAR(64),              -- SHA256 of original_raw_text for versioning
	"confidence_score" REAL,                 -- Average confidence across all lines
	"input_language_code" VARCHAR(10),       -- Language pre-set by user (e.g., 'en', 'fi')
	"model_version" VARCHAR(100),            -- e.g., 'PaddleOCRv6'
	"model_details" JSONB,                   -- Full model metadata, components, paths
	"inference_mode" VARCHAR(20),            -- 'Fast', 'Balanced', 'Accurate'
	"text_origin" VARCHAR(50),               -- 'OCR', 'Manual', 'Correction'
	"detected_language_codes" VARCHAR(500),  -- Legacy field (kept for compatibility)
	"processed_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	"last_corrected_at" TIMESTAMP,
	PRIMARY KEY("text_id"),
	FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE,
	FOREIGN KEY("picture_id") REFERENCES "Pictures"("picture_id") ON DELETE SET NULL
);

-- Text_Segments: Groups of lines that form a logical block (e.g., a paragraph or sidebar).
--         Each segment has its own bounding box and average confidence score.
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
	PRIMARY KEY("segment_id"),
	FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE
);

-- Text_Lines: Individual lines of text with their bounding boxes, confidence, and content.
--          Each line is linked to a segment via segment_id when centroid matches.
CREATE TABLE IF NOT EXISTS "Text_Lines" (
	"line_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"segment_id" INTEGER,                     -- Optional, populated by centroid matching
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
	PRIMARY KEY("line_id"),
	FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
	FOREIGN KEY("segment_id") REFERENCES "Text_Segments"("segment_id") ON DELETE CASCADE
);

-- 3. LANGUAGE DETECTION
-- -----------------------------------------------------------------------------

-- Languages: Reference table listing all supported language codes (e.g., 'en', 'fi').
--         Acts as a normalized dictionary for language codes used in detections.
CREATE TABLE IF NOT EXISTS "Languages" (
	"lang_code" VARCHAR(10) PRIMARY KEY,
	"lang_name" VARCHAR(50),
	"lang_family" VARCHAR(50),
	"is_active" BOOLEAN DEFAULT true
);

-- Text_Language_Detections: One row per detected language per OCR result.
--         Contains the language code, confidence, and rank (0 = most probable).
--         Links to both the Texts result and the Languages reference table.
CREATE TABLE IF NOT EXISTS "Text_Language_Detections" (
	"detection_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"lang_code" VARCHAR(10) NOT NULL,
	"confidence" REAL NOT NULL,
	"rank" INTEGER NOT NULL,
	"detected_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("detection_id"),
	FOREIGN KEY ("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
	FOREIGN KEY ("lang_code") REFERENCES "Languages"("lang_code")
);

-- 4. METADATA AND ANALYSIS
-- -----------------------------------------------------------------------------

-- Metadata_Entities: Extracted named entities (persons, organizations, locations).
--         Captured as (start_char, end_char) spans within the text.
CREATE TABLE IF NOT EXISTS "Metadata_Entities" (
	"entity_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"entity_type" VARCHAR(50),
	"entity_value" TEXT,
	"start_char" INTEGER,
	"end_char" INTEGER,
	"confidence_score" REAL,
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("entity_id"),
	FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE
);

-- Metadata_Sensitive: Detected PII (e.g., SSN, email, phone) with detection method.
--         Supports manual confirmation of false positives/negatives.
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
	PRIMARY KEY("pii_id"),
	FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE
);

-- Sentiment_Analysis: Result of sentiment analysis (positive/negative/neutral).
--         Includes label, score, and model version for reproducibility.
CREATE TABLE IF NOT EXISTS "Sentiment_Analysis" (
	"sentiment_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"label" VARCHAR(20),
	"score" REAL,
	"model_version" VARCHAR(100),
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("sentiment_id"),
	FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE
);

-- Metadata_General: Flexible metadata storage for custom or domain-specific data.
--         Example: publication year, archive box ID, or OCR settings.
CREATE TABLE IF NOT EXISTS "Metadata_General" (
	"gen_meta_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"category" VARCHAR(100),
	"metadata_json" JSONB,
	"metadata_sha256" CHAR(64),
	"indexer_version" VARCHAR(100),
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("gen_meta_id"),
	FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE
);

-- Keywords: Central dictionary of allowed keywords (e.g., 'invoice', 'passport').
--         Ensures consistency and enables relevance scoring.
CREATE TABLE IF NOT EXISTS "Keywords" (
	"keyword_id" SERIAL,
	"label" VARCHAR(100) NOT NULL UNIQUE,
	PRIMARY KEY("keyword_id")
);

-- Document_Keywords: Many-to-many relationship between documents and keywords.
--         Includes a relevance score for ranking/searching purposes.
CREATE TABLE IF NOT EXISTS "Document_Keywords" (
	"document_id" INTEGER NOT NULL,
	"keyword_id" INTEGER NOT NULL,
	"relevance_score" REAL,
	PRIMARY KEY("document_id", "keyword_id"),
	FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE,
	FOREIGN KEY("keyword_id") REFERENCES "Keywords"("keyword_id") ON DELETE CASCADE
);

-- 5. INDEXING
-- -----------------------------------------------------------------------------

CREATE INDEX "idx_pictures_hash" ON "Pictures" ("sha256_hash");
CREATE INDEX "idx_texts_document_id" ON "Texts" ("document_id");
CREATE INDEX "idx_texts_text_origin" ON "Texts" ("text_origin");
CREATE INDEX "idx_texts_inference_mode" ON "Texts" ("inference_mode");
CREATE INDEX "idx_text_lang_text_id" ON "Text_Language_Detections" ("text_id");
CREATE INDEX "idx_text_lang_lang_code" ON "Text_Language_Detections" ("lang_code");
CREATE INDEX "idx_segments_text_id" ON "Text_Segments" ("text_id");
CREATE INDEX "idx_lines_text_id" ON "Text_Lines" ("text_id");
CREATE INDEX "idx_lines_segment_id" ON "Text_Lines" ("segment_id");
CREATE INDEX "idx_lines_order" ON "Text_Lines" ("text_id", "line_number");

-- 6. FOREIGN KEY CONSTRAINTS (Summary)
-- -----------------------------------------------------------------------------

ALTER TABLE "Processing_Status" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Pictures" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Texts" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Texts" ADD FOREIGN KEY("picture_id") REFERENCES "Pictures"("picture_id") ON DELETE SET NULL;
ALTER TABLE "Text_Language_Detections" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Text_Language_Detections" ADD FOREIGN KEY("lang_code") REFERENCES "Languages"("lang_code");
ALTER TABLE "Text_Segments" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Text_Lines" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Text_Lines" ADD FOREIGN KEY("segment_id") REFERENCES "Text_Segments"("segment_id") ON DELETE CASCADE;
ALTER TABLE "Metadata_Entities" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Metadata_Sensitive" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Sentiment_Analysis" ADD FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE;
ALTER TABLE "Metadata_General" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Document_Keywords" ADD FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE;
ALTER TABLE "Document_Keywords" ADD FOREIGN KEY("keyword_id") REFERENCES "Keywords"("keyword_id") ON DELETE CASCADE;

-- 7. AUTOMATION: PROPAGATION TRIGGERS
-- -----------------------------------------------------------------------------

-- update_master_text: Automatically updates the "corrected_text" field in Texts
--         whenever any line in Text_Lines is inserted/updated.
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