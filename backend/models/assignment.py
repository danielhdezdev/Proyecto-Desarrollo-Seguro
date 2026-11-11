from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class AssignmentCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    doctor_object_id: UUID


class AssignmentResponse(BaseModel):
    patient_id: UUID
    doctor_object_id: UUID
    assigned_by_object_id: UUID
    assigned_at: datetime