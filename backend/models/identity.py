from datetime import datetime
from uuid import UUID
from pydantic import BaseModel, ConfigDict, StrictBool


class IdentityUpdate(BaseModel):
    model_config = ConfigDict(extra='forbid')
    is_active: StrictBool


class IdentityResponse(BaseModel):
    object_id: UUID
    display_name: str | None
    is_active: bool
    is_doctor: bool
    tokens_valid_after: datetime
    last_seen_at: datetime
