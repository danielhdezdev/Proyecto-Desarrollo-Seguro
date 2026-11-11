from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field


class ClinicalNoteCreate(BaseModel):
    model_config = ConfigDict(
        str_strip_whitespace=True,
        extra="forbid",
    )

    content: str = Field(min_length=1, max_length=4000)


class ClinicalNoteResponse(BaseModel):
    id: UUID
    patient_id: UUID
    author_object_id: UUID
    content: str
    created_at: datetime