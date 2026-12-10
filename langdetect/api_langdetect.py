# db-core/langdetect/api_langdetect.py
"""
HTTP layer for the langdetect service.

Responsibilities (per exceptions.py contract):
- Validate input via schemas.LanguageRequest (Pydantic v2, frozen).
- Map LangDetect* domain exceptions to HTTP status codes.
- Report per-engine load state on /health (graceful degradation).

This layer contains NO detection logic; the core is func_langdetect.py.
"""
import asyncio
import logging

from fastapi import FastAPI, HTTPException
from fastapi.responses import JSONResponse

from exceptions import (
    LangDetectModelError,
    LangDetectRuntimeError,
    LangDetectValidationError,
)
from func_langdetect import (
    detect_language,
    detect_language_detailed,
    is_fasttext_loaded,
    is_langid_loaded,
)
from schemas import HealthResponse, LanguageRequest

logger = logging.getLogger(__name__)  # ArchXAI standard #8
logging.basicConfig(level=logging.INFO)

app = FastAPI(title="Langdetect API")


@app.get("/")
def read_root():
    return {"service": "Langdetect API", "message": "To get endpoints, visit /docs"}


@app.get("/health", response_model=HealthResponse)
def health_check() -> HealthResponse:
    """
    Liveness/readiness probe. Engines load lazily, so a False flag means
    "not loaded yet", not necessarily "broken". Use POST /warmup to force
    loading and surface load failures.
    """
    return HealthResponse(
        status="healthy",
        service="Langdetect API",
        engines_loaded={
            "fasttext": is_fasttext_loaded(),
            "py3langid": is_langid_loaded(),
        },
    )


@app.post("/warmup")
async def warmup() -> JSONResponse:
    """
    Force-load both engines. Returns 503 with the failure detail if a model
    cannot be loaded (useful as a Docker/compose readiness probe).
    """
    from func_langdetect import _load_fasttext, _load_langid

    try:
        await asyncio.to_thread(_load_fasttext)
        await asyncio.to_thread(_load_langid)
    except LangDetectModelError as e:
        logger.error("Warmup failed: %s (detail: %s)", e.message, e.detail)
        return JSONResponse(
            status_code=503,
            content={"status": "unhealthy", "error": e.message},
        )
    return JSONResponse(
        status_code=200,
        content={
            "status": "ready",
            "engines_loaded": {
                "fasttext": is_fasttext_loaded(),
                "py3langid": is_langid_loaded(),
            },
        },
    )


@app.post("/detectlanguage")
async def detect_language_endpoint(request: LanguageRequest) -> dict:
    """
    Detects the language(s) of the input text and returns a ranked mapping
    of {ISO-639-1 code: confidence}.
    """
    try:
        # CPU-bound inference off the event loop (ArchXAI standard #3)
        result = await asyncio.to_thread(detect_language, request.text)
        return result
    except LangDetectValidationError as e:
        logger.warning("Validation error: %s", e.message)
        raise HTTPException(status_code=422, detail=e.message) from e
    except LangDetectModelError as e:
        logger.error("Model load error: %s (detail: %s)", e.message, e.detail)
        raise HTTPException(status_code=503, detail=e.message) from e
    except LangDetectRuntimeError as e:
        logger.error(
            "Detection runtime error: %s (detail: %s)", e.message, e.detail
        )
        raise HTTPException(status_code=500, detail=e.message) from e
    except Exception as e:  # last-resort guard: never leak a traceback
        logger.exception("Unexpected error during language detection")
        raise HTTPException(
            status_code=500, detail=f"Error during language detection: {e}"
        ) from e


@app.post("/detectlanguage/detailed")
async def detect_language_detailed_endpoint(request: LanguageRequest) -> dict:
    """
    Same as /detectlanguage but also reports per-engine detail:

    {
      "detections":       {"fi": 0.98, "et": 0.01},
      "engines":          {"fasttext": {...}, "py3langid": {...}},
      "confirmed_by_both": {"fi": "fasttext+py3langid"}
    }

    "confirmed_by_both" lists the languages predicted by BOTH engines
    (the strongest detections); the other candidates come from a single
    engine, which is visible in "engines".
    """
    try:
        # CPU-bound inference off the event loop (ArchXAI standard #3)
        result = await asyncio.to_thread(detect_language_detailed, request.text)
        return result
    except LangDetectValidationError as e:
        logger.warning("Validation error: %s", e.message)
        raise HTTPException(status_code=422, detail=e.message) from e
    except LangDetectModelError as e:
        logger.error("Model load error: %s (detail: %s)", e.message, e.detail)
        raise HTTPException(status_code=503, detail=e.message) from e
    except LangDetectRuntimeError as e:
        logger.error(
            "Detection runtime error: %s (detail: %s)", e.message, e.detail
        )
        raise HTTPException(status_code=500, detail=e.message) from e
    except Exception as e:  # last-resort guard: never leak a traceback
        logger.exception("Unexpected error during detailed language detection")
        raise HTTPException(
            status_code=500, detail=f"Error during language detection: {e}"
        ) from e