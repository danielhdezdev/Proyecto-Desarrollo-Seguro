import logging
from contextlib import closing
from datetime import timezone
from uuid import UUID

import pyodbc
from azure.core.exceptions import ClientAuthenticationError
from azure.identity import CredentialUnavailableError
from fastapi import APIRouter, Depends, HTTPException, Query, status

from database.connection import get_connection
from models.appointment import AppointmentCreate, AppointmentResponse
from services.audit import record_audit_event, record_denied_event
from services.auth import get_current_user

logger = logging.getLogger(__name__)

router = APIRouter(
    prefix="/appointments",
    tags=["Citas"],
)


@router.post(
    "",
    response_model=AppointmentResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_appointment(
    appointment: AppointmentCreate,
    user: dict = Depends(get_current_user),
):
    if "recepcion" not in user["roles"]:
        record_denied_event(
            actor_object_id=user["object_id"],
            action="appointment.create",
            resource_type="patient",
            resource_id=str(appointment.patient_id),
        )
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol recepcion",
        )

    overlap_query = """
        SELECT TOP (1) id
        FROM dbo.appointments WITH (
            UPDLOCK,
            HOLDLOCK,
            INDEX(IX_appointments_doctor_starts)
        )
        WHERE doctor_object_id = ?
          AND starts_at < ?
          AND ends_at > ?
          AND status = N'scheduled';
    """

    insert_query = """
        INSERT INTO dbo.appointments (
            patient_id,
            doctor_object_id,
            starts_at,
            ends_at,
            created_by_object_id
        )
        OUTPUT
            INSERTED.id,
            INSERTED.patient_id,
            INSERTED.doctor_object_id,
            INSERTED.starts_at,
            INSERTED.ends_at,
            INSERTED.status,
            INSERTED.created_by_object_id,
            INSERTED.created_at
        VALUES (?, ?, ?, ?, ?);
    """

    # SQL almacena UTC sin información de zona horaria.
    starts_at = appointment.starts_at.replace(tzinfo=None)
    ends_at = appointment.ends_at.replace(tzinfo=None)

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute("SET LOCK_TIMEOUT 10000;")

                cursor.execute(
                    overlap_query,
                    str(appointment.doctor_object_id),
                    ends_at,
                    starts_at,
                )

                if cursor.fetchone() is not None:
                    raise HTTPException(
                        status_code=409,
                        detail="El médico ya tiene una cita en ese horario",
                    )

                cursor.execute(
                    insert_query,
                    str(appointment.patient_id),
                    str(appointment.doctor_object_id),
                    starts_at,
                    ends_at,
                    user["object_id"],
                )
                row = cursor.fetchone()

                response = AppointmentResponse(
                    id=str(row[0]),
                    patient_id=str(row[1]),
                    doctor_object_id=str(row[2]),
                    starts_at=row[3].replace(tzinfo=timezone.utc),
                    ends_at=row[4].replace(tzinfo=timezone.utc),
                    status=row[5],
                    created_by_object_id=str(row[6]),
                    created_at=row[7].replace(tzinfo=timezone.utc),
                )

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="appointment.create",
                    resource_type="appointment",
                    resource_id=str(response.id),
                    outcome="success",
                )

                connection.commit()
                return response

    except pyodbc.IntegrityError as exc:
        if "(547)" in str(exc):
            raise HTTPException(
                status_code=404,
                detail="Paciente no encontrado",
            ) from None

        logger.error("Error de integridad al registrar cita")
        raise HTTPException(
            status_code=500,
            detail="No se pudo registrar la cita",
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
            "Error al registrar cita. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo completar el registro de la cita",
        ) from None
        
@router.get("", response_model=list[AppointmentResponse])
def list_appointments(
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    user: dict = Depends(get_current_user),
):
    roles = user["roles"]

    if "recepcion" not in roles and "medico" not in roles:
        record_denied_event(
            actor_object_id=user["object_id"],
            action="appointment.list",
            resource_type="appointment",
            resource_id=None,
        )
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol recepcion o medico",
        )

    can_view_all = int("recepcion" in roles)

    query = """
        SELECT
            id,
            patient_id,
            doctor_object_id,
            starts_at,
            ends_at,
            status,
            created_by_object_id,
            created_at
        FROM dbo.appointments
        WHERE (? = 1 OR doctor_object_id = ?)
        ORDER BY starts_at DESC, id
        OFFSET ? ROWS
        FETCH NEXT ? ROWS ONLY;
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(
                    query,
                    can_view_all,
                    user["object_id"],
                    offset,
                    limit,
                )
                rows = cursor.fetchall()

                response = [
                    AppointmentResponse(
                        id=str(row[0]),
                        patient_id=str(row[1]),
                        doctor_object_id=str(row[2]),
                        starts_at=row[3].replace(tzinfo=timezone.utc),
                        ends_at=row[4].replace(tzinfo=timezone.utc),
                        status=row[5],
                        created_by_object_id=str(row[6]),
                        created_at=row[7].replace(tzinfo=timezone.utc),
                    )
                    for row in rows
                ]

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="appointment.list",
                    resource_type="appointment",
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
            "Error al consultar citas. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudieron consultar las citas",
        ) from None
        
@router.post(
    "/{appointment_id}/cancel",
    response_model=AppointmentResponse,
)
def cancel_appointment(
    appointment_id: UUID,
    user: dict = Depends(get_current_user),
):
    if "recepcion" not in user["roles"]:
        record_denied_event(
            actor_object_id=user["object_id"],
            action="appointment.cancel",
            resource_type="appointment",
            resource_id=str(appointment_id),
        )
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol recepcion",
        )

    query = """
        UPDATE dbo.appointments
        SET status = N'cancelled'
        OUTPUT
            INSERTED.id,
            INSERTED.patient_id,
            INSERTED.doctor_object_id,
            INSERTED.starts_at,
            INSERTED.ends_at,
            INSERTED.status,
            INSERTED.created_by_object_id,
            INSERTED.created_at
        WHERE id = ?
          AND status = N'scheduled';
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(query, str(appointment_id))
                row = cursor.fetchone()

                if row is None:
                    cursor.execute(
                        "SELECT 1 FROM dbo.appointments WHERE id = ?;",
                        str(appointment_id),
                    )

                    if cursor.fetchone() is None:
                        raise HTTPException(
                            status_code=404,
                            detail="Cita no encontrada",
                        )

                    raise HTTPException(
                        status_code=409,
                        detail="La cita ya está cancelada",
                    )

                response = AppointmentResponse(
                    id=str(row[0]),
                    patient_id=str(row[1]),
                    doctor_object_id=str(row[2]),
                    starts_at=row[3].replace(tzinfo=timezone.utc),
                    ends_at=row[4].replace(tzinfo=timezone.utc),
                    status=row[5],
                    created_by_object_id=str(row[6]),
                    created_at=row[7].replace(tzinfo=timezone.utc),
                )

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="appointment.cancel",
                    resource_type="appointment",
                    resource_id=str(appointment_id),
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
            "Error al cancelar cita. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo cancelar la cita",
        ) from None