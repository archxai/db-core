from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from sqlalchemy.orm import selectinload

from database import get_db
from models import Document, Text, MetadataGeneral, DocumentKeyword, Picture
from schemas import DocumentsResponse, DocumentSchema

router = APIRouter(prefix="/documents", tags=["Documents"])


@router.get("", response_model=DocumentsResponse)
async def get_all_documents(db: AsyncSession = Depends(get_db)):
    """Fetch all documents with their texts, lines, metadata, keywords, and pictures."""
    query = (
        select(Document)
        .options(
            selectinload(Document.texts).selectinload(Text.lines),
            selectinload(Document.doc_metadata),
            selectinload(Document.keywords).selectinload(DocumentKeyword.keyword),
            selectinload(Document.pictures)
        )
        .where(Document.deleted_at.is_(None))
        .order_by(Document.document_id.desc())
    )
    result = await db.execute(query)
    documents = result.scalars().unique().all()
    
    return DocumentsResponse(
        documents=[DocumentSchema.model_validate(d) for d in documents],
        total=len(documents)
    )
