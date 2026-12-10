# db-core/langdetect/exceptions.py
"""
Custom exception hierarchy for the langdetect service (ArchXAI standard #5).

HTTP mapping happens ONLY in the API layer (api_langdetect.py); the core
function raises these domain exceptions.
"""
from typing import Optional


class LangDetectError(Exception):
    """Base error for all langdetect service failures."""

    def __init__(self, message: str, detail: Optional[str] = None):
        super().__init__(message)
        self.message = message
        self.detail = detail


class LangDetectModelError(LangDetectError):
    """Raised when a detection engine model cannot be loaded (startup/fatal)."""


class LangDetectRuntimeError(LangDetectError):
    """Raised when a loaded engine fails at inference time."""


class LangDetectValidationError(LangDetectError):
    """Raised when input text cannot be processed (wrong type, empty, ...)."""
