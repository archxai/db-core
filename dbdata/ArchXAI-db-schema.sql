-- =============================================================================
-- ArchXAI Database Schema (Optimized)
-- Version: 2026-08-11
-- =============================================================================

-- Enable extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_stat_statements";

-- =============================================================================
-- 1. ENUMS
-- =============================================================================

CREATE TYPE processing_status AS ENUM ('Pending', 'Processing', 'Completed', 'Failed');
CREATE TYPE text_origin AS ENUM ('OCR', 'HTR', 'Manual', 'Correction');
CREATE TYPE inference_mode AS ENUM ('Fast', 'Balanced', 'Accurate');
CREATE TYPE pii_confirmation AS ENUM ('Pending', 'Confirmed', 'Rejected');

-- =============================================================================
-- 2. TABLES (Created in dependency order)
-- =============================================================================

-- Level 1: No dependencies
CREATE TABLE IF NOT EXISTS "Languages" (
    "lang_code" VARCHAR(10) PRIMARY KEY,
    "lang_name" VARCHAR(100),
    "lang_family" VARCHAR(50),
    "script_type" VARCHAR(20) DEFAULT 'latin',
    "is_active" BOOLEAN DEFAULT true,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS "Keywords" (
    "keyword_id" SERIAL PRIMARY KEY,
    "label" VARCHAR(100) NOT NULL UNIQUE,
    "category" VARCHAR(50),
    "weight" REAL DEFAULT 1.0,
    "is_active" BOOLEAN DEFAULT true,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Level 2: Depends on nothing
CREATE TABLE IF NOT EXISTS "Documents" (
    "document_id" SERIAL PRIMARY KEY,
    "document_type" VARCHAR(100) NOT NULL,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "deleted_at" TIMESTAMP WITH TIME ZONE,
    CONSTRAINT "chk_document_type" CHECK (        
        LENGTH(TRIM("document_type")) > 0
    )
) WITH (fillfactor = 80);

-- Level 3: Depends on Documents
CREATE TABLE IF NOT EXISTS "Pictures" (
    "picture_id" SERIAL PRIMARY KEY,
    "document_id" INTEGER NOT NULL,
    "sha256_hash" CHAR(64) NOT NULL,
    "file_path" TEXT NOT NULL,
    "boxed_image_path" TEXT,
    "archive_origin" VARCHAR(50),
    "collection_type" VARCHAR(100),
    "file_size_bytes" BIGINT,
    "image_width" INTEGER,
    "image_height" INTEGER,
    "mime_type" VARCHAR(50),
    "processed_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE,
    CONSTRAINT "chk_sha256_length" CHECK (LENGTH("sha256_hash") = 64),
    CONSTRAINT "chk_file_size" CHECK ("file_size_bytes" IS NULL OR "file_size_bytes" > 0)
) WITH (fillfactor = 90);

CREATE UNIQUE INDEX IF NOT EXISTS "idx_pictures_hash_unique" ON "Pictures" ("sha256_hash");

-- Level 4: Depends on Documents, Pictures
CREATE TABLE IF NOT EXISTS "Texts" (
    "text_id" SERIAL PRIMARY KEY,
    "document_id" INTEGER NOT NULL,
    "picture_id" INTEGER,
    "original_raw_text" TEXT NOT NULL,
    "corrected_text" TEXT,
    "raw_text_sha256" CHAR(64),
    "confidence_score" REAL CHECK ("confidence_score" IS NULL OR ("confidence_score" >= 0 AND "confidence_score" <= 1)),
    "user_chosen_language" VARCHAR(10),
    "detected_language_code" VARCHAR(10),
    "model_version" VARCHAR(200),
    "model_details" JSONB,
    "inference_mode" inference_mode DEFAULT 'Balanced',
    "text_origin" text_origin NOT NULL DEFAULT 'OCR',
    "character_count" INTEGER GENERATED ALWAYS AS (LENGTH("original_raw_text")) STORED,
    "word_count" INTEGER GENERATED ALWAYS AS (
        CASE 
            WHEN "original_raw_text" = '' THEN 0 
            ELSE array_length(regexp_split_to_array(trim("original_raw_text"), '\s+'), 1)
        END
    ) STORED,
    "processed_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "last_corrected_at" TIMESTAMP WITH TIME ZONE,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE,
    FOREIGN KEY("picture_id") REFERENCES "Pictures"("picture_id") ON DELETE SET NULL,
    CONSTRAINT "chk_raw_text_sha256" CHECK ("raw_text_sha256" IS NULL OR LENGTH("raw_text_sha256") = 64)
) WITH (fillfactor = 80);

-- Level 5: Depends on Texts
CREATE TABLE IF NOT EXISTS "Text_Segments" (
    "segment_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL,
    "segment_number" INTEGER NOT NULL,
    "confidence_score" REAL CHECK ("confidence_score" IS NULL OR ("confidence_score" >= 0 AND "confidence_score" <= 1)),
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
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
    CONSTRAINT "chk_segment_number" CHECK ("segment_number" > 0),
    CONSTRAINT "chk_bbox_coords" CHECK (
        "bbox_xmax" IS NULL OR "bbox_xmin" IS NULL OR "bbox_xmax" >= "bbox_xmin"
    )
) WITH (fillfactor = 90);

CREATE TABLE IF NOT EXISTS "Text_Lines" (
    "line_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL,
    "segment_id" INTEGER,
    "line_segment_id" INTEGER,
    "line_number" INTEGER NOT NULL,
    "line_text" TEXT NOT NULL,
    "confidence_score" REAL CHECK ("confidence_score" IS NULL OR ("confidence_score" >= 0 AND "confidence_score" <= 1)),
    "bbox_xmin" REAL,
    "bbox_ymin" REAL,
    "bbox_xmax" REAL,
    "bbox_ymax" REAL,
    "is_corrected" BOOLEAN DEFAULT false,
    "corrected_at" TIMESTAMP WITH TIME ZONE,
    "corrected_by" VARCHAR(100),
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
    FOREIGN KEY("segment_id") REFERENCES "Text_Segments"("segment_id") ON DELETE SET NULL,
    FOREIGN KEY("line_segment_id") REFERENCES "Text_Segments"("segment_id") ON DELETE SET NULL,
    CONSTRAINT "chk_line_number" CHECK ("line_number" > 0)
) WITH (fillfactor = 90);

CREATE TABLE IF NOT EXISTS "Text_Language_Detections" (
    "detection_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL,
    "lang_code" VARCHAR(10) NOT NULL,
    "confidence" REAL NOT NULL CHECK ("confidence" >= 0 AND "confidence" <= 1),
    "rank" INTEGER NOT NULL CHECK ("rank" >= 0),
    "detection_method" VARCHAR(50) DEFAULT 'fasttext',
    "detected_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY ("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
    FOREIGN KEY ("lang_code") REFERENCES "Languages" ("lang_code"),
    CONSTRAINT "uq_text_lang_rank" UNIQUE ("text_id", "rank")
) WITH (fillfactor = 90);

-- Level 6: Depends on Documents, Texts (AFTER Texts exists!)
CREATE TABLE IF NOT EXISTS "Processing_Status" (
    "document_id" INTEGER NOT NULL,
    "status" processing_status NOT NULL DEFAULT 'Pending',
    "current_stage" VARCHAR(50),
    "error_log" TEXT,
    "retry_count" INTEGER DEFAULT 0,
    "text_id" INTEGER,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("document_id"),
    FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE,
    FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE SET NULL
) WITH (fillfactor = 70);

-- Level 6: Depends on Texts
CREATE TABLE IF NOT EXISTS "Metadata_Entities" (
    "entity_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL,
    "entity_type" VARCHAR(50) NOT NULL,
    "entity_value" TEXT NOT NULL,
    "start_char" INTEGER,
    "end_char" INTEGER,
    "confidence_score" REAL CHECK ("confidence_score" IS NULL OR ("confidence_score" >= 0 AND "confidence_score" <= 1)),
    "extraction_method" VARCHAR(50) DEFAULT 'rule-based',
    "verified" BOOLEAN DEFAULT false,
    "verified_by" VARCHAR(100),
    "verified_at" TIMESTAMP WITH TIME ZONE,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
    CONSTRAINT "chk_char_positions" CHECK (
        "start_char" IS NULL OR "end_char" IS NULL OR "end_char" >= "start_char"
    )
);

CREATE TABLE IF NOT EXISTS "Metadata_Sensitive" (
    "pii_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL,
    "pii_type" VARCHAR(100) NOT NULL,
    "pii_value" TEXT NOT NULL,
    "start_char" INTEGER,
    "end_char" INTEGER,
    "detection_method" VARCHAR(100) NOT NULL,
    "confidence_score" REAL CHECK ("confidence_score" IS NULL OR ("confidence_score" >= 0 AND "confidence_score" <= 1)),
    "is_confirmed" BOOLEAN DEFAULT false,
    "confirmation_status" pii_confirmation DEFAULT 'Pending',
    "confirmed_by" VARCHAR(100),
    "confirmed_at" TIMESTAMP WITH TIME ZONE,
    "masked_value" TEXT,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
    CONSTRAINT "chk_pii_char_positions" CHECK (
        "start_char" IS NULL OR "end_char" IS NULL OR "end_char" >= "start_char"
    )
);

CREATE TABLE IF NOT EXISTS "Sentiment_Analysis" (
    "sentiment_id" SERIAL PRIMARY KEY,
    "text_id" INTEGER NOT NULL,
    "label" VARCHAR(20) NOT NULL,
    "score" REAL NOT NULL CHECK ("score" >= 0 AND "score" <= 1),
    "model_version" VARCHAR(100),
    "model_name" VARCHAR(100),
    "analyzed_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("text_id") REFERENCES "Texts"("text_id") ON DELETE CASCADE,
    CONSTRAINT "chk_sentiment_label" CHECK ("label" IN ('positive', 'negative', 'neutral'))
);

CREATE TABLE IF NOT EXISTS "Metadata_General" (
    "gen_meta_id" SERIAL PRIMARY KEY,
    "document_id" INTEGER NOT NULL,
    "category" VARCHAR(100) NOT NULL,
    "key" VARCHAR(100) NOT NULL,
    "value_text" TEXT,
    "value_number" REAL,
    "value_boolean" BOOLEAN,
    "value_json" JSONB,
    "metadata_sha256" CHAR(64),
    "indexer_version" VARCHAR(100),
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE,
    CONSTRAINT "uq_doc_category_key" UNIQUE ("document_id", "category", "key")
);

-- Level 7: Depends on Documents, Keywords
CREATE TABLE IF NOT EXISTS "Document_Keywords" (
    "document_id" INTEGER NOT NULL,
    "keyword_id" INTEGER NOT NULL,
    "relevance_score" REAL CHECK ("relevance_score" IS NULL OR ("relevance_score" >= 0 AND "relevance_score" <= 1)),
    "frequency" INTEGER DEFAULT 1,
    "first_occurrence_at" TIMESTAMP WITH TIME ZONE,
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY("document_id", "keyword_id"),
    FOREIGN KEY("document_id") REFERENCES "Documents"("document_id") ON DELETE CASCADE,
    FOREIGN KEY("keyword_id") REFERENCES "Keywords"("keyword_id") ON DELETE CASCADE
);

-- =============================================================================
-- 3. INDEXES
-- =============================================================================

CREATE INDEX "idx_pictures_hash" ON "Pictures" ("sha256_hash");
CREATE INDEX "idx_pictures_doc_id" ON "Pictures" ("document_id");
CREATE INDEX "idx_texts_document_id" ON "Texts" ("document_id");
CREATE INDEX "idx_texts_picture_id" ON "Texts" ("picture_id") WHERE "picture_id" IS NOT NULL;
CREATE INDEX "idx_texts_text_origin" ON "Texts" ("text_origin");
CREATE INDEX "idx_texts_language" ON "Texts" ("user_chosen_language", "detected_language_code") 
    WHERE "user_chosen_language" IS NOT NULL OR "detected_language_code" IS NOT NULL;
CREATE INDEX "idx_texts_confidence" ON "Texts" ("confidence_score" DESC) 
    WHERE "confidence_score" IS NOT NULL;
CREATE INDEX "idx_texts_fulltext" ON "Texts" USING gin(to_tsvector('finnish', "original_raw_text"));
CREATE INDEX "idx_texts_processed_brin" ON "Texts" USING brin("processed_at") WITH (pages_per_range = 32);
CREATE INDEX "idx_segments_text_id" ON "Text_Segments" ("text_id");
CREATE INDEX "idx_lines_text_id" ON "Text_Lines" ("text_id");
CREATE INDEX "idx_lines_segment_id" ON "Text_Lines" ("segment_id") WHERE "segment_id" IS NOT NULL;
CREATE INDEX "idx_lines_line_segment_id" ON "Text_Lines" ("line_segment_id") WHERE "line_segment_id" IS NOT NULL;
CREATE INDEX "idx_lines_text_order" ON "Text_Lines" ("text_id", "line_number");
CREATE INDEX "idx_text_lang_text_id" ON "Text_Language_Detections" ("text_id");
CREATE INDEX "idx_documents_active" ON "Documents" ("document_id") WHERE "deleted_at" IS NULL;

-- =============================================================================
-- 4. TRIGGERS
-- =============================================================================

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

-- =============================================================================
-- 5. SEED DATA
-- =============================================================================

INSERT INTO "Languages" ("lang_code", "lang_name", "lang_family", "script_type") VALUES
    ('en', 'English', 'Germanic', 'latin'),
    ('fi', 'Finnish', 'Uralic', 'latin'),
    ('sv', 'Swedish', 'Germanic', 'latin'),
    ('et', 'Estonian', 'Uralic', 'latin'),
    ('lv', 'Latvian', 'Baltic', 'latin'),
    ('lt', 'Lithuanian', 'Baltic', 'latin'),
    ('ru', 'Russian', 'Slavic', 'cyrillic'),
    ('de', 'German', 'Germanic', 'latin'),
    ('fr', 'French', 'Romance', 'latin'),
    ('es', 'Spanish', 'Romance', 'latin'),
    ('it', 'Italian', 'Romance', 'latin'),
    ('pt', 'Portuguese', 'Romance', 'latin'),
    ('pl', 'Polish', 'Slavic', 'latin'),
    ('cs', 'Czech', 'Slavic', 'latin'),
    ('uk', 'Ukrainian', 'Slavic', 'cyrillic'),
    ('ja', 'Japanese', 'Japanese', 'cjk'),
    ('zh', 'Chinese', 'Sino-Tibetan', 'cjk'),
    ('ko', 'Korean', 'Koreanic', 'cjk'),
    ('ar', 'Arabic', 'Semitic', 'arabic'),
    ('he', 'Hebrew', 'Semitic', 'hebrew')
ON CONFLICT ("lang_code") DO NOTHING;

-- =============================================================================
-- 6. PERFORMANCE TUNING
-- =============================================================================

ALTER SYSTEM SET max_parallel_workers_per_gather = 4;
ALTER SYSTEM SET parallel_tuple_cost = 0.01;
ALTER SYSTEM SET parallel_setup_cost = 100;
ALTER SYSTEM SET work_mem = '256MB';
ALTER SYSTEM SET jit = on;
ALTER SYSTEM SET jit_above_cost = 100000;
SELECT pg_reload_conf();

-- =============================================================================
-- 7. VIEWS
-- =============================================================================

CREATE OR REPLACE VIEW "v_active_documents" AS
SELECT 
    d.*,
    COUNT(DISTINCT p."picture_id") AS picture_count,
    COUNT(DISTINCT t."text_id") AS text_count,
    AVG(t."confidence_score") AS avg_confidence
FROM "Documents" d
LEFT JOIN "Pictures" p ON d."document_id" = p."document_id"
LEFT JOIN "Texts" t ON d."document_id" = t."document_id"
WHERE d."deleted_at" IS NULL
GROUP BY d."document_id";

-- =============================================================================
-- 8. POLYGON STORAGE MIGRATION (Add to store accurate line boundaries)
-- =============================================================================

-- Add polygon_coords column to Text_Lines
ALTER TABLE "Text_Lines" 
ADD COLUMN IF NOT EXISTS "polygon_coords" JSONB;

-- Create index for polygon lookups
CREATE INDEX IF NOT EXISTS "idx_lines_polygon" ON "Text_Lines" ("text_id") 
WHERE "polygon_coords" IS NOT NULL;

COMMENT ON COLUMN "Text_Lines"."polygon_coords" IS 
'Array of polygon vertices as [[x1,y1], [x2,y2], [x3,y3], ...] for accurate line boundary reproduction';