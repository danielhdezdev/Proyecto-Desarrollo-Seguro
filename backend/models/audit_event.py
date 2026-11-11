from datetime import datetime
from uuid import UUID

from pydantic import BaseModel


class AuditEventResponse(BaseModel):
    id: int
    actor_object_id: UUID | None
    action: str
    resource_type: str
    resource_id: UUID | None
    outcome: str
    created_at: datetime
    related_object_id: UUID | None = None
