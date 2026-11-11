from datetime import datetime, timezone
from typing import Literal
from uuid import UUID

from pydantic import (
    AwareDatetime,
    BaseModel,
    ConfigDict,
    field_validator,
    model_validator,
)


class AppointmentCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    patient_id: UUID
    doctor_object_id: UUID
    starts_at: AwareDatetime
    ends_at: AwareDatetime

    @field_validator("starts_at", "ends_at")
    @classmethod
    def normalize_datetime(cls, value: datetime) -> datetime:
        if value.microsecond != 0:
            raise ValueError(
                "El horario debe enviarse sin fracciones de segundo"
            )

        return value.astimezone(timezone.utc)

    @model_validator(mode="after")
    def validate_dates(self):
        if self.starts_at <= datetime.now(timezone.utc):
            raise ValueError(
                "La cita debe comenzar en una fecha futura"
            )

        if self.ends_at <= self.starts_at:
            raise ValueError(
                "El fin debe ser posterior al inicio"
            )

        return self


class AppointmentResponse(BaseModel):
    id: UUID
    patient_id: UUID
    doctor_object_id: UUID
    starts_at: AwareDatetime
    ends_at: AwareDatetime
    status: Literal["scheduled", "cancelled"]
    created_by_object_id: UUID
    created_at: AwareDatetime