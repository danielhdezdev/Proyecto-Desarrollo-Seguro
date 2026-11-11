import logging
from contextlib import closing

import pyodbc
from azure.core.exceptions import AzureError

from database.connection import get_connection

logger = logging.getLogger(__name__)


def record_audit_event(connection, *, actor_object_id, action, resource_type,
                       resource_id, outcome, related_object_id=None):
    with closing(connection.cursor()) as cursor:
        cursor.execute("""
            INSERT INTO dbo.audit_events (
                actor_object_id, action, resource_type, resource_id,
                outcome, related_object_id
            ) VALUES (?, ?, ?, ?, ?, ?);
        """, actor_object_id, action, resource_type, resource_id,
             outcome, related_object_id)


def record_outcome_event(*, actor_object_id, action, resource_type,
                         resource_id, outcome, related_object_id=None):
    """Eventos sin cambios de negocio: transacción independiente y fallback seguro."""
    try:
        with closing(get_connection()) as connection:
            record_audit_event(
                connection, actor_object_id=actor_object_id, action=action,
                resource_type=resource_type, resource_id=resource_id,
                outcome=outcome, related_object_id=related_object_id,
            )
            connection.commit()
    except (pyodbc.Error, AzureError, KeyError, ValueError):
        # Sin tokens, cuerpos de petición, notas ni mensajes originales del driver.
        logger.error('Auditoría no persistida: actor=%s action=%s outcome=%s',
                     actor_object_id, action, outcome)


def record_denied_event(**kwargs):
    # Compatibilidad con los módulos originales. Los nuevos rechazos se auditan
    # centralmente para evitar registros dobles.
    record_outcome_event(outcome='denied', **kwargs)
