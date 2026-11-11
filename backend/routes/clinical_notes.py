import logging
from contextlib import closing
from datetime import timezone
from uuid import UUID

import pyodbc
from azure.core.exceptions import ClientAuthenticationError
from azure.identity import CredentialUnavailableError
from fastapi import APIRouter, Depends, HTTPException, Query, status

from database.connection import get_connection
from models.clinical_note import (
    ClinicalNoteCreate,
    ClinicalNoteResponse,
)
from services.audit import record_audit_event, record_denied_event
from services.auth import get_current_user

logger = logging.getLogger(__name__)

router = APIRouter(
    prefix="/patients",
    tags=["Notas clínicas"],
)


@router.post(
    "/{patient_id}/notes",
    response_model=ClinicalNoteResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_clinical_note(
    patient_id: UUID,
    note: ClinicalNoteCreate,
    user: dict = Depends(get_current_user),
):
    if "medico" not in user["roles"]:
        record_denied_event(
            actor_object_id=user["object_id"],
            action="clinical_note.create",
            resource_type="patient",
            resource_id=str(patient_id),
        )
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol medico",
        )

    query = """
        INSERT INTO dbo.clinical_notes (
            patient_id,
            author_object_id,
            content
        )
        OUTPUT
            INSERTED.id,
            INSERTED.patient_id,
            INSERTED.author_object_id,
            INSERTED.content,
            INSERTED.created_at
        SELECT
            p.id,
            ?,
            ?
        FROM dbo.patients AS p
        WHERE p.id = ?
          AND EXISTS (
              SELECT 1
              FROM dbo.patient_doctor_assignments AS a
              WHERE a.patient_id = p.id
                AND a.doctor_object_id = ?
          );
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(
                    query,
                    user["object_id"],
                    note.content,
                    str(patient_id),
                    user["object_id"],
                )
                row = cursor.fetchone()

                if row is None:
                    record_audit_event(
                        connection,
                        actor_object_id=user["object_id"],
                        action="clinical_note.create",
                        resource_type="patient",
                        resource_id=str(patient_id),
                        outcome="denied",
                    )
                    connection.commit()

                    raise HTTPException(
                        status_code=404,
                        detail="Paciente no encontrado",
                    )

                response = ClinicalNoteResponse(
                    id=str(row[0]),
                    patient_id=str(row[1]),
                    author_object_id=str(row[2]),
                    content=row[3],
                    created_at=row[4].replace(
                        tzinfo=timezone.utc
                    ),
                )

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="clinical_note.create",
                    resource_type="clinical_note",
                    resource_id=str(response.id),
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
            "Error al crear nota clínica. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo registrar la nota clínica",
        ) from None


@router.get(
    "/{patient_id}/notes",
    response_model=list[ClinicalNoteResponse],
)
def list_clinical_notes(
    patient_id: UUID,
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    user: dict = Depends(get_current_user),
):
    if "medico" not in user["roles"]:
        record_denied_event(
            actor_object_id=user["object_id"],
            action="clinical_note.list",
            resource_type="patient",
            resource_id=str(patient_id),
        )
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol medico",
        )

    assignment_query = """
        SELECT 1
        FROM dbo.patient_doctor_assignments
        WHERE patient_id = ?
          AND doctor_object_id = ?;
    """

    notes_query = """
        SELECT
            n.id,
            n.patient_id,
            n.author_object_id,
            n.content,
            n.created_at
        FROM dbo.clinical_notes AS n
        WHERE n.patient_id = ?
          AND EXISTS (
              SELECT 1
              FROM dbo.patient_doctor_assignments AS a
              WHERE a.patient_id = n.patient_id
                AND a.doctor_object_id = ?
          )
        ORDER BY n.created_at DESC, n.id
        OFFSET ? ROWS
        FETCH NEXT ? ROWS ONLY;
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(
                    assignment_query,
                    str(patient_id),
                    user["object_id"],
                )

                if cursor.fetchone() is None:
                    record_audit_event(
                        connection,
                        actor_object_id=user["object_id"],
                        action="clinical_note.list",
                        resource_type="patient",
                        resource_id=str(patient_id),
                        outcome="denied",
                    )
                    connection.commit()

                    raise HTTPException(
                        status_code=404,
                        detail="Paciente no encontrado",
                    )

                cursor.execute(
                    notes_query,
                    str(patient_id),
                    user["object_id"],
                    offset,
                    limit,
                )
                rows = cursor.fetchall()

                response = [
                    ClinicalNoteResponse(
                        id=str(row[0]),
                        patient_id=str(row[1]),
                        author_object_id=str(row[2]),
                        content=row[3],
                        created_at=row[4].replace(
                            tzinfo=timezone.utc
                        ),
                    )
                    for row in rows
                ]

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="clinical_note.list",
                    resource_type="patient",
                    resource_id=str(patient_id),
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
            "Error al consultar notas clínicas. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudieron consultar las notas clínicas",
        ) from None