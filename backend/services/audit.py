import logging
from contextlib import closing

import pyodbc
from azure.core.exceptions import AzureError

from database.connection import get_connection

logger = logging.getLogger(__name__)


def record_audit_event(
    connection,
    *,
    actor_object_id: str,
    action: str,
    resource_type: str,
    resource_id: str | None,
    outcome: str,
):
    query = """
        INSERT INTO dbo.audit_events (
            actor_object_id,
            action,
            resource_type,
            resource_id,
            outcome
        )
        VALUES (?, ?, ?, ?, ?);
    """

    with closing(connection.cursor()) as cursor:
        cursor.execute(
            query,
            actor_object_id,
            action,
            resource_type,
            resource_id,
            outcome,
        )


def record_denied_event(
    *,
    actor_object_id: str,
    action: str,
    resource_type: str,
    resource_id: str | None,
):
    try:
        with closing(get_connection()) as connection:
            record_audit_event(
                connection,
                actor_object_id=actor_object_id,
                action=action,
                resource_type=resource_type,
                resource_id=resource_id,
                outcome="denied",
            )
            connection.commit()

    except (pyodbc.Error, AzureError):
        logger.error(
            "No se pudo persistir un acceso denegado. "
            "actor=%s action=%s resource_type=%s resource_id=%s",
            actor_object_id,
            action,
            resource_type,
            resource_id,
        )