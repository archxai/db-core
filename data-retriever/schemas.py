from pydantic import BaseModel
from typing import List, Optional
from datetime import datetime


class TextLineSchema(BaseModel):
    line_id: int
    line_number: int
    line_text: str
    is_corrected: bool

    class Config:
        from_attributes = True


class TextSchema(BaseModel):
    text_id: int
    document_id: int
    original_raw_text: str
    corrected_text: Optional[str]
    text_origin: str
    lines: List[TextLineSchema] = []

    class Config:
        from_attributes = True


class DocumentSchema(BaseModel):
    document_id: int
    document_type: str
    created_at: datetime
    texts: List[TextSchema] = []

    class Config:
        from_attributes = True


class DocumentsResponse(BaseModel):
    documents: List[DocumentSchema]
    total: int
