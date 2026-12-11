# Language Detection Service (langdetect)

A FastAPI service that detects the language of a given text using **two independent engines**:

1. **fastText** — Facebook's compressed `lid.176.ftz` model (bundled in `fasttext-models/`)
2. **py3langid** — `LanguageIdentifier` (fork of Lui & Baldwin's langid, 138 languages)

Both engines classify the input; the top candidates from each are merged into one confidence-ranked result: `{ISO-639-1 code: confidence}`. When a language is predicted by both engines, the higher confidence wins — the language is effectively "confirmed by both engines".

## Quick Start (with db-core)

```bash
cd db-core
docker compose up -d --build langdetect-archxai
```

The service runs inside the Docker network and is exposed on the host at:

```
http://localhost:13102
```

Other services (e.g. htr-core) call it inside the Docker network:

```
http://langdetect-archxai/detectlanguage
```

## Quick Start (local, for development)

```bash
cd db-core/langdetect
pip install fastapi uvicorn fasttext py3langid
uvicorn api_langdetect:app --reload --port 8080
```

> Note: installing `fasttext` locally requires a C++ build toolchain — using the Docker image avoids this.

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/` | Service info |
| GET | `/health` | Health check with per-engine load state |
| POST | `/warmup` | Force-load both engines (readiness probe) |
| POST | `/detectlanguage` | Merged detection result |
| POST | `/detectlanguage/detailed` | Detection with per-engine detail |
| GET | `/docs` | Swagger UI |

### POST /detectlanguage

**Request:**
```json
{ "text": "Kirjoitan tätä suomeksi." }
```

**Response:**
```json
{ "fi": 0.98, "et": 0.01 }
```

### POST /detectlanguage/detailed

**Response:**
```json
{
  "detections": { "fi": 0.98, "et": 0.01 },
  "engines": {
    "fasttext": { "fi": 0.98, "et": 0.01 },
    "py3langid": { "fi": 0.97, "sv": 0.01 }
  },
  "confirmed_by_both": { "fi": "fasttext+py3langid" }
}
```

### GET /health

```json
{
  "status": "healthy",
  "service": "Langdetect API",
  "engines_loaded": { "fasttext": true, "py3langid": false }
}
```

Engines load lazily on the first request, so `false` means "not loaded yet", not necessarily "broken". Call `POST /warmup` to force loading and surface load failures.

## Error Handling

| Status | When |
|--------|------|
| 422 | Input validation failed (text must be a non-empty string, max 100k chars) |
| 503 | A detection model could not be loaded |
| 500 | Runtime failure during detection |

Empty or whitespace-only text returns the safe fallback `{"NA": 0.0}`.

## Configuration (Environment Variables)

All values are read once at startup:

| Variable | Default | Description |
|----------|---------|-------------|
| `FASTTEXT_MODEL_PATH` | `./fasttext-models/lid.176.ftz` | Path to the fastText model |
| `FASTTEXT_TOP_K` | `5` | Candidates requested from fastText before ranking |
| `LANGID_TOP_K` | `5` | Candidates requested from py3langid before ranking |
| `LANGID_MODEL_SET` | `nb` | py3langid model set |
| `TOP_N_RESULTS` | `2` | Languages returned in the merged ranking |
| `MAX_TEXT_LENGTH` | `100000` | Max accepted text length (longer input is truncated) |
| `LOG_LEVEL` | `INFO` | Logging level |

## Project Files

| File | Description |
|------|-------------|
| `api_langdetect.py` | HTTP layer (FastAPI) — maps domain errors to status codes |
| `func_langdetect.py` | Dual-engine detection core (no HTTP logic) |
| `config.py` | Environment-driven configuration |
| `schemas.py` | Pydantic v2 request/response models |
| `exceptions.py` | Domain exception hierarchy |
| `fasttext-models/lid.176.ftz` | Bundled fastText model |

Privacy note: logs never include text content, only text length.

