import logging
from contextlib import closing
from datetime import timezone
from uuid import UUID

import pyodbc
from azure.core.exceptions import ClientAuthenticationError
from azure.identity import CredentialUnavailableError
from fastapi import APIRouter, Depends, HTTPException, Query, status
from services.audit import record_audit_event

from database.connection import get_connection
from models.patient import PatientCreate, PatientResponse, PatientUpdate
from services.auth import get_current_user

logger = logging.getLogger(__name__)

router = APIRouter(
    prefix="/patients",
    tags=["Pacientes"],
)


@router.post(
    "",
    response_model=PatientResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_patient(
    patient: PatientCreate,
    user: dict = Depends(get_current_user),
):
    if "recepcion" not in user["roles"]:
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol recepcion",
        )

    query = """
        INSERT INTO dbo.patients (
            first_name,
            last_name,
            birth_date,
            phone
        )
        OUTPUT
            INSERTED.id,
            INSERTED.first_name,
            INSERTED.last_name,
            INSERTED.birth_date,
            INSERTED.phone,
            INSERTED.created_at
        VALUES (?, ?, ?, ?);
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(
                    query,
                    patient.first_name,
                    patient.last_name,
                    patient.birth_date,
                    patient.phone,
                )
                row = cursor.fetchone()

                response = PatientResponse(
                    id=str(row[0]),
                    first_name=row[1],
                    last_name=row[2],
                    birth_date=row[3],
                    phone=row[4],
                    created_at=row[5].replace(
                        tzinfo=timezone.utc
                    ),
                )

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="patient.create",
                    resource_type="patient",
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
            "Error al registrar paciente. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo completar el registro del paciente",
        ) from None


@router.get("", response_model=list[PatientResponse])
def list_patients(
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    user: dict = Depends(get_current_user),
):
    roles = user["roles"]

    if "recepcion" not in roles and "medico" not in roles:
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol recepcion o medico",
        )

    can_view_all = int("recepcion" in roles)

    query = """
        SELECT
            p.id,
            p.first_name,
            p.last_name,
            p.birth_date,
            p.phone,
            p.created_at
        FROM dbo.patients AS p
        WHERE (
            ? = 1
            OR EXISTS (
                SELECT 1
                FROM dbo.patient_doctor_assignments AS a
                WHERE a.patient_id = p.id
                  AND a.doctor_object_id = ?
            )
        )
        ORDER BY p.created_at DESC, p.id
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
                    PatientResponse(
                        id=str(row[0]),
                        first_name=row[1],
                        last_name=row[2],
                        birth_date=row[3],
                        phone=row[4],
                        created_at=row[5].replace(
                            tzinfo=timezone.utc
                        ),
                    )
                    for row in rows
                ]
                record_audit_event(
                    connection, actor_object_id=user['object_id'],
                    action='patient.list', resource_type='patient',
                    resource_id=None, outcome='success',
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
            "Error al consultar pacientes. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo consultar la lista de pacientes",
        ) from None


@router.get("/{patient_id}", response_model=PatientResponse)
def get_patient(
    patient_id: UUID,
    user: dict = Depends(get_current_user),
):
    roles = user["roles"]

    if "recepcion" not in roles and "medico" not in roles:
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol recepcion o medico",
        )

    can_view_all = int("recepcion" in roles)

    query = """
        SELECT
            p.id,
            p.first_name,
            p.last_name,
            p.birth_date,
            p.phone,
            p.created_at
        FROM dbo.patients AS p
        WHERE p.id = ?
          AND (
              ? = 1
              OR EXISTS (
                  SELECT 1
                  FROM dbo.patient_doctor_assignments AS a
                  WHERE a.patient_id = p.id
                    AND a.doctor_object_id = ?
              )
          );
    """

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(
                    query,
                    str(patient_id),
                    can_view_all,
                    user["object_id"],
                )
                row = cursor.fetchone()

                if row is None:
                    raise HTTPException(
                        status_code=404,
                        detail="Paciente no encontrado",
                    )

                response = PatientResponse(
                    id=str(row[0]),
                    first_name=row[1],
                    last_name=row[2],
                    birth_date=row[3],
                    phone=row[4],
                    created_at=row[5].replace(
                        tzinfo=timezone.utc
                    ),
                )

                record_audit_event(
                    connection, actor_object_id=user['object_id'],
                    action='patient.read', resource_type='patient',
                    resource_id=str(patient_id), outcome='success',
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
            "Error al consultar un paciente. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo consultar el paciente",
        ) from None


@router.patch("/{patient_id}", response_model=PatientResponse)
def update_patient(
    patient_id: UUID,
    patient: PatientUpdate,
    user: dict = Depends(get_current_user),
):
    if "recepcion" not in user["roles"]:
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol recepcion",
        )

    changes = patient.model_dump(exclude_unset=True)

    # Marcadores independientes distinguen campo omitido de un teléfono null.
    query = """
        UPDATE dbo.patients
        SET first_name = CASE WHEN ? = 1 THEN ? ELSE first_name END,
            last_name = CASE WHEN ? = 1 THEN ? ELSE last_name END,
            birth_date = CASE WHEN ? = 1 THEN ? ELSE birth_date END,
            phone = CASE WHEN ? = 1 THEN ? ELSE phone END
        OUTPUT INSERTED.id, INSERTED.first_name, INSERTED.last_name,
               INSERTED.birth_date, INSERTED.phone, INSERTED.created_at
        WHERE id = ?;
    """
    parameters = []
    for name in ('first_name', 'last_name', 'birth_date', 'phone'):
        parameters.extend((int(name in changes), changes.get(name)))
    parameters.append(str(patient_id))

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute(query, *parameters)
                row = cursor.fetchone()

                if row is None:
                    raise HTTPException(
                        status_code=404,
                        detail="Paciente no encontrado",
                    )

                response = PatientResponse(
                    id=str(row[0]),
                    first_name=row[1],
                    last_name=row[2],
                    birth_date=row[3],
                    phone=row[4],
                    created_at=row[5].replace(
                        tzinfo=timezone.utc
                    ),
                )

                record_audit_event(
                    connection,
                    actor_object_id=user["object_id"],
                    action="patient.update",
                    resource_type="patient",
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
            "Error al actualizar paciente. SQLSTATE=%s",
            sqlstate,
        )
        raise HTTPException(
            status_code=503,
            detail="No se pudo actualizar el paciente",
        ) from None
