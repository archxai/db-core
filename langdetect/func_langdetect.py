"""
Dual-engine language detection core.

Engines
-------
1. fastText  (lid.176.ftz, Facebook's compressed LID model)
2. py3langid (LanguageIdentifier, fork of Lui & Baldwin's langid, 138 languages)

Both engines classify the input; from each engine the TOP_N_RESULTS
(default 2) highest-probability candidates are merged into one ranked
result: {ISO-639-1 code: confidence}. If a language is predicted by both
engines, the higher confidence wins (the language is then effectively
"confirmed by both engines").

Design notes
------------
- Models are loaded ONCE (lazy thread-safe singletons), not per request.
- This module is HTTP-free: it raises LangDetect* domain exceptions; the API
  layer maps them to HTTP status codes.
- Logging never includes text content (privacy), only text length.
"""
from __future__ import annotations

import logging
import re
import threading
from typing import Any, Dict, List, Tuple

import config
from exceptions import (
    LangDetectModelError,
    LangDetectRuntimeError,
    LangDetectValidationError,
)

logger = logging.getLogger(__name__)  # ArchXAI standard #8

# ---------------------------------------------------------------------------
# Engine singletons (lazy, thread-safe)
# ---------------------------------------------------------------------------

_fasttext_model: Any = None
_fasttext_lock = threading.Lock()

_langid_identifier: Any = None
_langid_lock = threading.Lock()

_WS_RE = re.compile(r"\s+")


def _load_fasttext() -> Any:
    """Load the fastText LID model once; later calls return the singleton."""
    global _fasttext_model
    if _fasttext_model is not None:
        return _fasttext_model
    with _fasttext_lock:
        if _fasttext_model is None:  # double-checked locking
            try:
                import fasttext

                # fasttext prints a numpy deprecation warning to stderr; silence it.
                fasttext.FastText.eprint = lambda *args, **kwargs: None
                _fasttext_model = fasttext.load_model(config.FASTTEXT_MODEL_PATH)
                logger.info("fastText model loaded from %s", config.FASTTEXT_MODEL_PATH)
            except Exception as e:
                raise LangDetectModelError(
                    f"Failed to load fastText model from {config.FASTTEXT_MODEL_PATH}: {e}"
                ) from e
    return _fasttext_model


def _load_langid() -> Any:
    """Build the py3langid LanguageIdentifier once; later calls return the singleton."""
    global _langid_identifier
    if _langid_identifier is not None:
        return _langid_identifier
    with _langid_lock:
        if _langid_identifier is None:  # double-checked locking
            try:
                from pathlib import Path

                import py3langid.langid as _py3langid_langid
                from py3langid.langid import LanguageIdentifier, MODEL_FILE

                # py3langid >= 0.4.0: bundled model file.
                # 0.4.0 ships MODEL_FILE as a package-relative path
                # ("data/model.npz.xz"); anchor it to the package directory
                # so it resolves regardless of the process CWD.
                model_path = Path(MODEL_FILE)
                if not model_path.is_absolute():
                    model_path = Path(_py3langid_langid.__file__).parent / model_path

                _langid_identifier = LanguageIdentifier.from_modelpath(
                    str(model_path), norm_probs=True
                )
                logger.info("py3langid identifier ready (norm_probs=True, model=%s)", model_path)
            except Exception as e:
                raise LangDetectModelError(f"Failed to initialize py3langid: {e}") from e
    return _langid_identifier


def is_fasttext_loaded() -> bool:
    return _fasttext_model is not None


def is_langid_loaded() -> bool:
    return _langid_identifier is not None


# ---------------------------------------------------------------------------
# Text preparation
# ---------------------------------------------------------------------------


def _clean_text(text: str) -> str:
    """Normalize whitespace (fastText's predict() rejects newlines/tabs)."""
    return _WS_RE.sub(" ", text).strip()


# ---------------------------------------------------------------------------
# Per-engine classification
# ---------------------------------------------------------------------------


def _predict_fasttext(cleaned_text: str, top_k: int) -> Dict[str, float]:
    """
    fastText classification: {'__label__fi': 0.98, ...} -> {'fi': 0.98, ...}.

    fastText returns non-normalized log-probabilities that may be negative;
    they are clamped into [0, 1].
    """
    try:
        model = _load_fasttext()
        labels, probs = model.predict(cleaned_text, k=top_k)
        result: Dict[str, float] = {}
        for label, prob in zip(labels, probs):
            code = label.replace("__label__", "")
            if not code or not code.isalpha():
                continue
            result[code] = max(0.0, min(1.0, float(prob)))
        return result
    except LangDetectModelError:
        raise
    except Exception as e:
        raise LangDetectRuntimeError(f"fastText prediction failed: {e}") from e


def _predict_langid(cleaned_text: str, top_k: int) -> Dict[str, float]:
    """
    py3langid classification via rank() which returns top-k candidates as
    [(language, probability), ...], e.g. [('fi', 0.97), ('et', 0.01)].
    """
    try:
        identifier = _load_langid()
        ranked: List[Tuple[str, float]] = identifier.rank(cleaned_text)[:top_k]
        result: Dict[str, float] = {}
        for lang, prob in ranked:
            code = str(lang).lower()
            if not code or not code.isalpha():
                continue
            result[code] = max(0.0, min(1.0, float(prob)))
        return result
    except LangDetectModelError:
        raise
    except Exception as e:
        raise LangDetectRuntimeError(f"py3langid prediction failed: {e}") from e


# ---------------------------------------------------------------------------
# Result merging
# ---------------------------------------------------------------------------


def _merge_detections(
    fasttext_result: Dict[str, float],
    langid_result: Dict[str, float],
    top_n: int,
) -> Tuple[Dict[str, float], Dict[str, str]]:
    """
    Merge both engines' candidates.

    From each engine the top_n highest-probability languages are kept.
    When a language appears in both sets, the maximum confidence wins and
    it is flagged as confirmed by both engines.

    Returns:
        merged:    {lang: confidence} sorted by confidence descending
        confirmed: {lang: marker} for languages predicted by both engines
    """
    ft_top = dict(sorted(fasttext_result.items(), key=lambda x: x[1], reverse=True)[:top_n])
    li_top = dict(sorted(langid_result.items(), key=lambda x: x[1], reverse=True)[:top_n])

    merged: Dict[str, float] = {}
    confirmed: Dict[str, str] = {}
    for source in (ft_top, li_top):
        for lang, conf in source.items():
            if lang in merged:
                confirmed[lang] = "fasttext+py3langid"
                merged[lang] = max(merged[lang], conf)
            else:
                merged[lang] = conf

    ranked = dict(sorted(merged.items(), key=lambda x: x[1], reverse=True)[:top_n])
    return ranked, confirmed


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------


def detect_language(text: str) -> Dict[str, float]:
    """
    Detect the language of `text` with both engines and return a merged,
    confidence-ranked mapping: {ISO-639-1 code: confidence}.

    Raises:
        LangDetectValidationError: input is not usable text
        LangDetectModelError:      an engine model could not be loaded
        LangDetectRuntimeError:    an engine failed at inference time
    """
    if not isinstance(text, str):
        raise LangDetectValidationError("Input must be a string")

    cleaned = _clean_text(text[: config.MAX_TEXT_LENGTH])
    if not cleaned:
        return {"NA": 0.0}  # safe fallback, mirrors previous behaviour

    logger.info("Detecting language for text (length: %d)", len(cleaned))

    fasttext_result = _predict_fasttext(cleaned, config.FASTTEXT_TOP_K)
    langid_result = _predict_langid(cleaned, config.LANGID_TOP_K)
    logger.info("Raw engine results: fasttext=%s py3langid=%s",
                 fasttext_result, langid_result)

    merged, _ = _merge_detections(fasttext_result, langid_result, config.TOP_N_RESULTS)
    if not merged:
        return {"NA": 0.0}
    return merged


def detect_language_detailed(text: str) -> Dict[str, Any]:
    """
    Same as detect_language() but returns per-engine detail. Useful for
    debugging/evaluating engine agreement.
    """
    if not isinstance(text, str):
        raise LangDetectValidationError("Input must be a string")

    cleaned = _clean_text(text[: config.MAX_TEXT_LENGTH])
    if not cleaned:
        return {"detections": {"NA": 0.0}, "engines": {}, "confirmed_by_both": {}}

    fasttext_result = _predict_fasttext(cleaned, config.FASTTEXT_TOP_K)
    langid_result = _predict_langid(cleaned, config.LANGID_TOP_K)
    merged, confirmed = _merge_detections(
        fasttext_result, langid_result, config.TOP_N_RESULTS
    )

    return {
        "detections": merged,
        "engines": {"fasttext": fasttext_result, "py3langid": langid_result},
        "confirmed_by_both": confirmed,
    }