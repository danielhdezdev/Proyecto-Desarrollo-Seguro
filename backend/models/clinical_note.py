from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator, field_validator, ValidationInfo


from models.sql_text import validate_nvarchar


class ClinicalNoteCreate(BaseModel):
    model_config = ConfigDict(
        str_strip_whitespace=True,
        extra="forbid",
    )

    content: str = Field(min_length=1, max_length=4000)

    @field_validator('content')
    @classmethod
    def validate_content(cls, value):
        return validate_nvarchar(value, 4000)


class ClinicalNoteResponse(BaseModel):
    id: UUID
    patient_id: UUID
    author_object_id: UUID
    content: str
    created_at: datetime

    latest_correction_id: UUID | None = None
    revision_number: int = 0
    effective_content: str | None = None

    @model_validator(mode='after')
    def default_effective_content(self):
        if self.effective_content is None:
            self.effective_content = self.content
        return self


class ClinicalNoteCorrectionCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra='forbid')
    content: str = Field(min_length=1, max_length=4000)
    reason: str = Field(min_length=1, max_length=500)
    expected_revision: int = Field(ge=0, strict=True)

    @field_validator('content', 'reason')
    @classmethod
    def validate_sql_text(cls, value, info: ValidationInfo):
        return validate_nvarchar(value, 4000 if info.field_name == 'content' else 500)


class ClinicalNoteCorrectionResponse(BaseModel):
    id: UUID
    note_id: UUID
    revision_number: int
    author_object_id: UUID
    content: str
    reason: str
    created_at: datetime
