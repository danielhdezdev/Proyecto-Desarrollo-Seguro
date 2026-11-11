import logging
from contextlib import closing
from datetime import timezone
from uuid import UUID

import pyodbc
from azure.core.exceptions import ClientAuthenticationError
from azure.identity import CredentialUnavailableError
from fastapi import APIRouter, Depends, HTTPException, status
from services.audit import record_audit_event

from database.connection import get_connection
from services.identities import require_active_doctor
from models.assignment import AssignmentCreate, AssignmentResponse
from services.auth import get_current_user

logger = logging.getLogger(__name__)

router = APIRouter(
    prefix="/patients",
    tags=["Asignaciones"],
)


@router.post(
    "/{patient_id}/assignments",
    response_model=AssignmentResponse,
    status_code=status.HTTP_201_CREATED,
)
def assign_doctor(
    patient_id: UUID,
    assignment: AssignmentCreate,
    user: dict = Depends(get_current_user),
):
    if "admin_app" not in user["roles"]:
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol admin_app",
        )

    query = """
        INSERT INTO dbo.patient_doctor_assignments (
            patient_id,
            doctor_object_id,
            assigned_by_object_id
        )
        OUTPUT
            INSERTED.patient_id,
            INSERTED.doctor_object_id,
            INSERTED.assigned_by_object_id,
            INSERTED.assigned_at
        VALUES (?, ?, ?);
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                require_active_doctor(cursor, assignment.doctor_object_id)
                cursor.execute(
                    query,
                    str(patient_id),
                    str(assignment.doctor_object_id),
                    user["object_id"],
                )
                row = cursor.fetchone()

                response = AssignmentResponse(
                    patient_id=str(row[0]),
                    doctor_object_id=str(row[1]),
                    assigned_by_object_id=str(row[2]),
                    assigned_at=row[3].replace(
                        tzinfo=timezone.utc
                    ),
                )

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="patient.assign_doctor",
                    related_object_id=str(assignment.doctor_object_id),
                    resource_type="patient",
                    resource_id=str(patient_id),
                    outcome="success",
                )

                connection.commit()
                return response

    except pyodbc.IntegrityError as exc:
        message = str(exc)

        if "(2627)" in message or "(2601)" in message:
            raise HTTPException(
                status_code=409,
                detail="El médico ya está asignado al paciente",
            ) from None

        if "(547)" in message:
            raise HTTPException(
                status_code=404,
                detail="Paciente no encontrado",
            ) from None

        logger.error("Error de integridad al crear la asignación")
        raise HTTPException(
            status_code=500,
            detail="No se pudo crear la asignación",
        ) from None

    except (CredentialUnavailableError, ClientAuthenticationError):
        logger.error("No se pudo autenticar la conexión a Azure SQL")
        raise HTTPException(
            status_code=503,
            detail="Servicio de datos temporalmente no disponible",
        ) from None

    except pyodbc.Error as exc:
        sqlstate = exc.args[0] if exc.args else "unknown"
        logger.error(
            "Error al crear la asignación. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo completar la asignación",
        ) from None


@router.delete('/{patient_id}/assignments/{doctor_object_id}')
def unassign_doctor(patient_id: UUID, doctor_object_id: UUID,
                    user: dict = Depends(get_current_user)):
    if 'admin_app' not in user['roles']:
        raise HTTPException(403, 'Se requiere el rol admin_app')
    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            cursor.execute("""
                DELETE FROM dbo.patient_doctor_assignments
                OUTPUT DELETED.patient_id
                WHERE patient_id = ? AND doctor_object_id = ?;
            """, str(patient_id), str(doctor_object_id))
            if cursor.fetchone() is None:
                raise HTTPException(404, 'Asignación no encontrada')
        record_audit_event(connection, actor_object_id=user['object_id'],
                           action='patient.unassign_doctor', resource_type='patient',
                           resource_id=str(patient_id), outcome='success',
                           related_object_id=str(doctor_object_id))
        connection.commit()
        return {'message': 'Asignación retirada'}
