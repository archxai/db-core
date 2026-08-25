from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from sqlalchemy.orm import selectinload

from database import get_db
from models import Document, Text, MetadataGeneral, DocumentKeyword


async def get_document_by_id(db: AsyncSession, doc_id: int) -> Document:
    """Helper to fetch a single document with all relations."""
    query = (
        select(Document)
        .options(
            selectinload(Document.texts).selectinload(Text.lines),
            selectinload(Document.doc_metadata),
            selectinload(Document.keywords).selectinload(DocumentKeyword.keyword)
        )
        .where(Document.document_id == doc_id)
        .where(Document.deleted_at.is_(None))
    )
    result = await db.execute(query)
    return result.scalar_one_or_none()


async def get_all_documents(db: AsyncSession):
    """Helper to fetch all documents with all relations."""
    query = (
        select(Document)
        .options(
            selectinload(Document.texts).selectinload(Text.lines),
            selectinload(Document.doc_metadata),
            selectinload(Document.keywords).selectinload(DocumentKeyword.keyword)
        )
        .where(Document.deleted_at.is_(None))
        .order_by(Document.document_id.desc())
    )
    result = await db.execute(query)
    return result.scalars().unique().all()


def document_to_dict(doc: Document) -> dict:
    """Convert a document to a dictionary."""
    return {
        "document_id": doc.document_id,
        "document_type": doc.document_type,
        "created_at": doc.created_at.isoformat() if doc.created_at else None,
        "updated_at": doc.updated_at.isoformat() if doc.updated_at else None,
        "texts": [
            {
                "text_id": text.text_id,
                "original_raw_text": text.original_raw_text,
                "corrected_text": text.corrected_text,
                "text_origin": text.text_origin,
                "lines": [
                    {
                        "line_id": line.line_id,
                        "line_number": line.line_number,
                        "line_text": line.line_text,
                        "is_corrected": line.is_corrected
                    }
                    for line in text.lines
                ]
            }
            for text in doc.texts
        ],
        "metadata": [
            {
                "gen_meta_id": meta.gen_meta_id,
                "category": meta.category,
                "key": meta.key,
                "value_text": meta.value_text,
                "value_number": meta.value_number,
                "value_json": meta.value_json
            }
            for meta in doc.doc_metadata
        ],
        "keywords": [
            {
                "keyword_id": dk.keyword_id,
                "relevance_score": dk.relevance_score,
                "frequency": dk.frequency,
                "label": dk.keyword.label if dk.keyword else None,
                "category": dk.keyword.category if dk.keyword else None
            }
            for dk in doc.keywords
        ]
    }