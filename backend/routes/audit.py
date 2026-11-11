import logging
from contextlib import closing
from datetime import timezone

import pyodbc
from azure.core.exceptions import ClientAuthenticationError
from azure.identity import CredentialUnavailableError
from fastapi import APIRouter, Depends, HTTPException, Query

from database.connection import get_connection
from models.audit_event import AuditEventResponse
from services.audit import record_audit_event, record_denied_event
from services.auth import get_current_user

logger = logging.getLogger(__name__)

router = APIRouter(
    prefix="/audit",
    tags=["Auditoría"],
)


@router.get("/events", response_model=list[AuditEventResponse])
def list_audit_events(
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    user: dict = Depends(get_current_user),
):
    if "auditor" not in user["roles"]:
        record_denied_event(
            actor_object_id=user["object_id"],
            action="audit_event.list",
            resource_type="audit_event",
            resource_id=None,
        )
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol auditor",
        )

    query = """
        SELECT
            id,
            actor_object_id,
            action,
            resource_type,
            resource_id,
            outcome,
            created_at
        FROM dbo.audit_events
        ORDER BY created_at DESC, id DESC
        OFFSET ? ROWS
        FETCH NEXT ? ROWS ONLY;
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(query, offset, limit)
                rows = cursor.fetchall()

                response = [
                    AuditEventResponse(
                        id=row[0],
                        actor_object_id=(
                            str(row[1]) if row[1] is not None else None
                        ),
                        action=row[2],
                        resource_type=row[3],
                        resource_id=(
                            str(row[4]) if row[4] is not None else None
                        ),
                        outcome=row[5],
                        created_at=row[6].replace(
                            tzinfo=timezone.utc
                        ),
                    )
                    for row in rows
                ]

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="audit_event.list",
                    resource_type="audit_event",
                    resource_id=None,
                    outcome="success",
                )

                connection.commit()
                return response

    except (CredentialUnavailableError, ClientAuthenticationError):
        logger.error("No se pudo autenticar la conexión a Azure SQL")
        raise HTTPException(
            status_code=503,
            detail="Servicio de datos temporalmente no disponible",
        ) from None

    except pyodbc.Error as exc:
        sqlstate = exc.args[0] if exc.args else "unknown"
        logger.error(
            "Error al consultar auditoría. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudieron consultar los eventos",
        ) from None