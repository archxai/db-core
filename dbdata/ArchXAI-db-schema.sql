-- =============================================================================
-- ArchXAI Database Schema
-- Versio: 2026-05-08 (Updated for Line-Level HTR granularity)
-- Kuvaus: Hallinnoi dokumentteja, kuvia, kokonaistranskriptioita, 
--         yksityiskohtaisia rivitietoja ja metadataa.
-- =============================================================================

-- 1. YLÄTASON RAKENTEET
-- -----------------------------------------------------------------------------

-- Dokumentin perustiedot
CREATE TABLE IF NOT EXISTS "Documents" (
	"document_id" SERIAL,
	"document_type" VARCHAR(50) NOT NULL,
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("document_id")
);

-- Prosessoinnin tilan seuranta (Pipeline status)
CREATE TABLE IF NOT EXISTS "Processing_Status" (
	"document_id" INTEGER NOT NULL,
	"status" VARCHAR(20) NOT NULL,
	"current_stage" VARCHAR(50),
	"error_log" TEXT,
	"updated_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("document_id")
);

-- Kuvien tiedot (Yksi dokumentti voi sisältää useita kuvia/sivuja)
CREATE TABLE IF NOT EXISTS "Pictures" (
	"picture_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"sha256_hash" CHAR(64) UNIQUE,
	"file_path" TEXT NOT NULL,
	"archive_origin" VARCHAR(50),
	"collection_type" VARCHAR(100),
	"digitized_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("picture_id")
);

-- 2. TEKSTIN TUNNISTUS (HTR)
-- -----------------------------------------------------------------------------

-- Master-transkriptiot (Yksi tietue per kuva/dokumentti)
-- Tallenna tähän koko kuvan teksti yhtenä pötkönä hakua ja indeksointia varten.
CREATE TABLE IF NOT EXISTS "Texts" (
	"text_id" SERIAL,
	"document_id" INTEGER NOT NULL,
	"picture_id" INTEGER,
	"raw_text" TEXT NOT NULL,
	"raw_text_sha256" CHAR(64) UNIQUE,
	"confidence_score" REAL,        -- Koko tekstin keskimääräinen tarkkuus
	"language_code" VARCHAR(10),
	"model_version" VARCHAR(100),
	"text_origin" VARCHAR(50),
	"processed_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("text_id")
);

-- Rivikohtaiset tiedot (Granulaarinen taso)
-- Tähän tallennetaan jokainen tunnistettu rivi, sen sijainti ja tarkkuus.
CREATE TABLE IF NOT EXISTS "Text_Lines" (
	"line_id" SERIAL,
	"text_id" INTEGER NOT NULL,      -- Viittaus yllä olevaan Master-tekstiin
	"line_number" INTEGER NOT NULL,  -- Rivin järjestysnumero (1, 2, 3...)
	"line_text" TEXT NOT NULL,       -- Kyseisen rivin teksti
	"confidence_score" REAL,         -- Rivin tunnistustarkkuus (0.0 - 1.0)
	
	-- Bounding Box koordinaatit (pikseleinä)
	"bbox_xmin" REAL,
	"bbox_ymin" REAL,
	"bbox_xmax" REAL,
	"bbox_ymax" REAL,
	
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("line_id")
);

-- 3. METADATA JA ANALYYSI
-- -----------------------------------------------------------------------------

-- Entiteettien tunnistus (NER)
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

-- Sensitiivisen tiedon tunnistus (PII)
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

-- Sentimenttianalyysi
CREATE TABLE IF NOT EXISTS "Sentiment_Analysis" (
	"sentiment_id" SERIAL,
	"text_id" INTEGER NOT NULL,
	"label" VARCHAR(20),
	"score" REAL,
	"model_version" VARCHAR(100),
	"created_at" TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
	PRIMARY KEY("sentiment_id")
);

-- Yleinen metadata JSON-muodossa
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

-- Avainsanat
CREATE TABLE IF NOT EXISTS "Keywords" (
	"keyword_id" SERIAL,
	"label" VARCHAR(100) NOT NULL UNIQUE,
	PRIMARY KEY("keyword_id")
);

-- Dokumenttien ja avainsanojen väliset suhteet
CREATE TABLE IF NOT EXISTS "Document_Keywords" (
	"document_id" INTEGER NOT NULL,
	"keyword_id" INTEGER NOT NULL,
	"relevance_score" REAL,
	PRIMARY KEY("document_id", "keyword_id")
);

-- 4. INDEKSOINTI (Suorituskyky)
-- -----------------------------------------------------------------------------

CREATE INDEX "idx_pictures_hash" ON "Pictures" ("sha256_hash");
CREATE INDEX "idx_pictures_document_id" ON "Pictures" ("document_id");
CREATE INDEX "idx_texts_document_id" ON "Texts" ("document_id");
CREATE INDEX "idx_texts_picture_id" ON "Texts" ("picture_id");
CREATE INDEX "idx_texts_text_hash" ON "Texts" ("raw_text_sha256");

-- Erittäin tärkeitä indeksejä rivikohtaiselle haulle
CREATE INDEX "idx_lines_text_id" ON "Text_Lines" ("text_id");
CREATE INDEX "idx_lines_order" ON "Text_Lines" ("text_id", "line_number");

CREATE INDEX "idx_entities_text_id" ON "Metadata_Entities" ("text_id");
CREATE INDEX "idx_pii_text_id" ON "Metadata_Sensitive" ("text_id");
CREATE INDEX "idx_sentiment_text_id" ON "Sentiment_Analysis" ("text_id");

-- 5. ULKOAVAINVIITTAUKSET (Constraints)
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

-- Text_Lines -> Texts (TÄRKEÄ: Jos Master-teksti poistetaan, rivit poistuvat)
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