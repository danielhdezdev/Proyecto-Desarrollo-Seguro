from contextlib import closing
from datetime import timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query

from database.connection import get_connection
from models.identity import IdentityResponse, IdentityUpdate
from services.auth import get_current_user
from services.audit import record_audit_event

router = APIRouter(tags=['Identidades'])


def identity_response(row):
    return IdentityResponse(
        object_id=str(row[0]), display_name=row[1], is_active=bool(row[2]),
        is_doctor=bool(row[3]), tokens_valid_after=row[4].replace(tzinfo=timezone.utc),
        last_seen_at=row[5].replace(tzinfo=timezone.utc),
    )


@router.get('/directory/doctors', response_model=list[IdentityResponse])
def list_doctors(limit: int = Query(20, ge=1, le=100),
                 offset: int = Query(0, ge=0),
                 user: dict = Depends(get_current_user)):
    if not {'admin_app', 'recepcion'}.intersection(user['roles']):
        raise HTTPException(403, 'Se requiere el rol recepcion o admin_app')
    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            cursor.execute("""
                SELECT object_id, display_name, is_active, is_doctor,
                       tokens_valid_after, last_seen_at
                FROM dbo.app_users WHERE is_active = 1 AND is_doctor = 1
                ORDER BY object_id OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
            """, offset, limit)
            response = [identity_response(row) for row in cursor.fetchall()]
        record_audit_event(connection, actor_object_id=user['object_id'],
                           action='doctor.list', resource_type='identity',
                           resource_id=None, outcome='success')
        connection.commit()
        return response


@router.get('/admin/users', response_model=list[IdentityResponse])
def list_users(limit: int = Query(20, ge=1, le=100),
               offset: int = Query(0, ge=0),
               user: dict = Depends(get_current_user)):
    if 'admin_app' not in user['roles']:
        raise HTTPException(403, 'Se requiere el rol admin_app')
    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            cursor.execute("""
                SELECT object_id, display_name, is_active, is_doctor,
                       tokens_valid_after, last_seen_at
                FROM dbo.app_users
                ORDER BY object_id OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
            """, offset, limit)
            response = [identity_response(row) for row in cursor.fetchall()]
        record_audit_event(connection, actor_object_id=user['object_id'],
                           action='identity.list', resource_type='identity',
                           resource_id=None, outcome='success')
        connection.commit()
        return response


@router.patch('/admin/users/{object_id}', response_model=IdentityResponse)
def update_identity(object_id: UUID, update: IdentityUpdate,
                    user: dict = Depends(get_current_user)):
    if 'admin_app' not in user['roles']:
        raise HTTPException(403, 'Se requiere el rol admin_app')
    if str(object_id) == user['object_id']:
        raise HTTPException(409, 'No puedes modificar tu propio estado de acceso')
    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            cursor.execute("""
                UPDATE dbo.app_users
                SET is_active = ?, tokens_valid_after = SYSUTCDATETIME()
                OUTPUT INSERTED.object_id, INSERTED.display_name,
                       INSERTED.is_active, INSERTED.is_doctor,
                       INSERTED.tokens_valid_after, INSERTED.last_seen_at
                WHERE object_id = ?;
            """, int(update.is_active), str(object_id))
            row = cursor.fetchone()
            if row is None:
                raise HTTPException(404, 'Identidad no encontrada')
            response = identity_response(row)
        record_audit_event(connection, actor_object_id=user['object_id'],
                           action='identity.enable' if update.is_active else 'identity.disable',
                           resource_type='identity', resource_id=str(object_id), outcome='success')
        connection.commit()
        return response
