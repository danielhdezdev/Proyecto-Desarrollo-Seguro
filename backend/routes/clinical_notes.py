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
    ClinicalNoteCorrectionCreate,
    ClinicalNoteCorrectionResponse,
)
from services.audit import record_audit_event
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
            n.created_at,
            c.id,
            c.content,
            c.revision_number
        FROM dbo.clinical_notes AS n
        OUTER APPLY (
            SELECT TOP (1) id, content, revision_number
            FROM dbo.clinical_note_corrections
            WHERE note_id = n.id
            ORDER BY revision_number DESC
        ) AS c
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
                        latest_correction_id=str(row[5]) if row[5] is not None else None,
                        effective_content=row[6] if row[6] is not None else row[3],
                        revision_number=row[7] or 0,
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



def correction_response(row):
    return ClinicalNoteCorrectionResponse(
        id=str(row[0]), note_id=str(row[1]), revision_number=row[2],
        author_object_id=str(row[3]), content=row[4], reason=row[5],
        created_at=row[6].replace(tzinfo=timezone.utc),
    )


def require_note_access(cursor, patient_id, note_id, user, *, editing=False):
    cursor.execute("""
        SELECT n.author_object_id
        FROM dbo.clinical_notes AS n WITH (UPDLOCK, HOLDLOCK)
        WHERE n.id = ? AND n.patient_id = ?
          AND EXISTS (
              SELECT 1 FROM dbo.patient_doctor_assignments AS a WITH (HOLDLOCK)
              WHERE a.patient_id = n.patient_id AND a.doctor_object_id = ?
          );
    """, str(note_id), str(patient_id), user['object_id'])
    row = cursor.fetchone()
    if row is None:
        raise HTTPException(404, 'Nota no encontrada')
    if editing and str(row[0]).lower() != user['object_id'].lower():
        raise HTTPException(403, 'Sólo el autor original puede corregir su nota')


@router.post('/{patient_id}/notes/{note_id}/corrections',
             response_model=ClinicalNoteCorrectionResponse, status_code=201)
def create_note_correction(patient_id: UUID, note_id: UUID,
                           correction: ClinicalNoteCorrectionCreate,
                           user: dict = Depends(get_current_user)):
    if 'medico' not in user['roles']:
        raise HTTPException(403, 'Se requiere el rol medico')
    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            require_note_access(cursor, patient_id, note_id, user, editing=True)
            cursor.execute("""
                SELECT COALESCE(MAX(revision_number), 0)
                FROM dbo.clinical_note_corrections WITH (UPDLOCK, HOLDLOCK)
                WHERE note_id = ?;
            """, str(note_id))
            revision = cursor.fetchone()[0]
            if revision != correction.expected_revision:
                raise HTTPException(409, 'La nota cambió; consulta su revisión vigente')
            cursor.execute("""
                INSERT INTO dbo.clinical_note_corrections
                    (note_id, revision_number, author_object_id, content, reason)
                OUTPUT INSERTED.id, INSERTED.note_id, INSERTED.revision_number,
                       INSERTED.author_object_id, INSERTED.content,
                       INSERTED.reason, INSERTED.created_at
                VALUES (?, ?, ?, ?, ?);
            """, str(note_id), revision + 1, user['object_id'],
                 correction.content, correction.reason)
            response = correction_response(cursor.fetchone())
        record_audit_event(connection, actor_object_id=user['object_id'],
                           action='clinical_note.correct', resource_type='clinical_note_correction',
                           resource_id=str(response.id), outcome='success',
                           related_object_id=str(note_id))
        connection.commit()
        return response


@router.get('/{patient_id}/notes/{note_id}/corrections',
            response_model=list[ClinicalNoteCorrectionResponse])
def list_note_corrections(patient_id: UUID, note_id: UUID,
                          limit: int = Query(20, ge=1, le=100),
                          offset: int = Query(0, ge=0),
                          user: dict = Depends(get_current_user)):
    if 'medico' not in user['roles']:
        raise HTTPException(403, 'Se requiere el rol medico')
    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            require_note_access(cursor, patient_id, note_id, user)
            cursor.execute("""
                SELECT id, note_id, revision_number, author_object_id,
                       content, reason, created_at
                FROM dbo.clinical_note_corrections
                WHERE note_id = ?
                ORDER BY revision_number DESC
                OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
            """, str(note_id), offset, limit)
            response = [correction_response(row) for row in cursor.fetchall()]
        record_audit_event(connection, actor_object_id=user['object_id'],
                           action='clinical_note.corrections.list', resource_type='clinical_note',
                           resource_id=str(note_id), outcome='success')
        connection.commit()
        return response
