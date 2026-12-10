# db-core/langdetect/schemas.py
"""
Pydantic v2 schemas for the langdetect service (ArchXAI standard #6).
"""
from typing import Dict

from pydantic import BaseModel, ConfigDict, Field, StrictStr


class LanguageRequest(BaseModel):
    """Request body for language detection."""

    model_config = ConfigDict(frozen=True)

    text: StrictStr = Field(
        ...,
        min_length=1,
        max_length=100_000,
        description="Text to analyze (max 100k chars)",
        examples=["Kirjoitan tätä suomeksi."],
    )


class LanguageDetections(BaseModel):
    """Structured detection result: ranked language candidates with confidences."""

    model_config = ConfigDict(frozen=True)

    detections: Dict[str, float] = Field(
        ...,
        description="Ranked language candidates: {ISO-639-1 code: confidence 0..1}",
    )


class HealthResponse(BaseModel):
    """Payload for GET /health."""

    model_config = ConfigDict(frozen=True)

    status: str = "healthy"
    service: str = "Langdetect API"
    engines_loaded: Dict[str, bool] = Field(
        default_factory=dict,
        description="Per-engine load state, e.g. {\"fasttext\": true, \"py3langid\": true}",
    )
