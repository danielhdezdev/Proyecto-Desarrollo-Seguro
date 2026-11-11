"""Estado local de identidades verificadas por Entra, sin contraseñas."""
import logging
from contextlib import closing
from datetime import datetime, timezone

import pyodbc
from azure.core.exceptions import AzureError
from fastapi import HTTPException

from database.connection import get_connection

logger = logging.getLogger(__name__)


def ensure_active_identity(object_id, roles, issued_at, display_name=None):
    # Sólo se invoca después de validar firma, tenant, cliente, scope y grupos.
    issued_at = datetime.fromtimestamp(issued_at, timezone.utc).replace(tzinfo=None)
    if not isinstance(display_name, str):
        display_name = None
    else:
        display_name = display_name.encode('utf-16-le', errors='replace')[:400].decode('utf-16-le', errors='ignore')

    try:
        with closing(get_connection()) as connection:
            with closing(connection.cursor()) as cursor:
                cursor.execute("""
                    SELECT is_active, tokens_valid_after
                    FROM dbo.app_users WITH (UPDLOCK, HOLDLOCK)
                    WHERE object_id = ?;
                """, object_id)
                row = cursor.fetchone()
                if row is None:
                    cursor.execute("""
                        INSERT INTO dbo.app_users
                            (object_id, display_name, is_doctor)
                        VALUES (?, ?, ?);
                    """, object_id, display_name, int('medico' in roles))
                else:
                    if not row[0] or issued_at < row[1]:
                        logger.warning(
                            "Acceso local rechazado: "
                            "oid=%s active=%s iat_utc=%s corte_utc=%s",
                            object_id,
                            bool(row[0]),
                            issued_at.isoformat(),
                            row[1].isoformat(),
                        )
                        raise HTTPException(
                            403,
                            'Identidad deshabilitada o sesión retirada',
                        )
                    cursor.execute("""
                        UPDATE dbo.app_users
                        SET display_name = ?, is_doctor = ?,
                            last_seen_at = SYSUTCDATETIME()
                        WHERE object_id = ?;
                    """, display_name, int('medico' in roles), object_id)
                connection.commit()
    except (pyodbc.Error, AzureError):
        logger.error('No se pudo verificar el estado local de identidad')
        raise HTTPException(503, 'No se pudo verificar el estado de la identidad') from None


def require_active_doctor(cursor, doctor_object_id):
    # La condición de médico se registra únicamente a partir de un token verificado.
    cursor.execute("""
        SELECT 1 FROM dbo.app_users WITH (HOLDLOCK)
        WHERE object_id = ? AND is_active = 1 AND is_doctor = 1;
    """, str(doctor_object_id))
    if cursor.fetchone() is None:
        raise HTTPException(404, 'Médico activo no encontrado; debe iniciar sesión primero')
