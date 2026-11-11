from datetime import date, datetime, timezone
from uuid import UUID

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_validator,
    model_validator,
    ValidationInfo,
)


from models.sql_text import validate_nvarchar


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

    @field_validator('first_name', 'last_name', 'phone')
    @classmethod
    def validate_sql_text(cls, value, info: ValidationInfo):
        return validate_nvarchar(value, {'first_name': 100, 'last_name': 150, 'phone': 25}[info.field_name])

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

class PatientUpdate(BaseModel):
    model_config = ConfigDict(
        str_strip_whitespace=True,
        extra="forbid",
    )

    first_name: str | None = Field(
        default=None, min_length=1, max_length=100
    )
    last_name: str | None = Field(
        default=None, min_length=1, max_length=150
    )
    birth_date: date | None = None
    phone: str | None = Field(
        default=None, min_length=1, max_length=25
    )

    @field_validator('first_name', 'last_name', 'phone')
    @classmethod
    def validate_sql_text(cls, value, info: ValidationInfo):
        return validate_nvarchar(value, {'first_name': 100, 'last_name': 150, 'phone': 25}[info.field_name])

    @field_validator("birth_date")
    @classmethod
    def validate_birth_date(cls, value: date | None) -> date | None:
        if value is not None:
            if value > datetime.now(timezone.utc).date():
                raise ValueError(
                    "La fecha de nacimiento no puede ser futura"
                )
        return value

    @model_validator(mode="after")
    def validate_update(self):
        if not self.model_fields_set:
            raise ValueError("Debes enviar al menos un campo")

        for name in ("first_name", "last_name", "birth_date"):
            if name in self.model_fields_set:
                if getattr(self, name) is None:
                    raise ValueError(
                        f"El campo {name} no admite null"
                    )

        return self
