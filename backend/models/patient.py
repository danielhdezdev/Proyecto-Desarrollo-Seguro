from datetime import date, datetime, timezone
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator


class PatientCreate(BaseModel):
    model_config = ConfigDict(
        str_strip_whitespace=True,
        extra="forbid",
    )

    first_name: str = Field(min_length=1, max_length=100)
    last_name: str = Field(min_length=1, max_length=150)
    birth_date: date
    phone: str | None = Field(
        default=None,
        min_length=1,
        max_length=25,
    )

    @field_validator("birth_date")
    @classmethod
    def validate_birth_date(cls, value: date) -> date:
        if value > datetime.now(timezone.utc).date():
            raise ValueError(
                "La fecha de nacimiento no puede ser futura"
            )
        return value


class PatientResponse(BaseModel):
    id: UUID
    first_name: str
    last_name: str
    birth_date: date
    phone: str | None
    created_at: datetime