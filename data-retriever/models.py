from sqlalchemy import Column, Integer, String, ForeignKey, DateTime, Boolean, Text as SQLText
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from database import Base


class Document(Base):
    __tablename__ = "Documents"

    document_id = Column(Integer, primary_key=True)
    document_type = Column(String(100), nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), server_default=func.now())
    deleted_at = Column(DateTime(timezone=True))

    texts = relationship("Text", back_populates="document")


class Text(Base):
    __tablename__ = "Texts"

    text_id = Column(Integer, primary_key=True)
    document_id = Column(Integer, ForeignKey("Documents.document_id", ondelete="CASCADE"), nullable=False)
    original_raw_text = Column(SQLText, nullable=False)
    corrected_text = Column(SQLText)
    text_origin = Column(String(20), nullable=False, default="OCR")
    created_at = Column(DateTime(timezone=True), server_default=func.now())

    document = relationship("Document", back_populates="texts")
    lines = relationship("TextLine", back_populates="text")


class TextLine(Base):
    __tablename__ = "Text_Lines"

    line_id = Column(Integer, primary_key=True)
    text_id = Column(Integer, ForeignKey("Texts.text_id", ondelete="CASCADE"), nullable=False)
    line_number = Column(Integer, nullable=False)
    line_text = Column(SQLText, nullable=False)
    is_corrected = Column(Boolean, default=False)

    text = relationship("Text", back_populates="lines")
