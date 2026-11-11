import logging
import os
import time
from collections import deque
from uuid import UUID, uuid4

from starlette.concurrency import run_in_threadpool
from starlette.responses import JSONResponse

from services.audit import record_outcome_event

logger = logging.getLogger(__name__)

# Metadatos constantes. Nunca se registra el cuerpo, query string o token.
AUDIT_ACTIONS = {
    'me': ('auth.session', 'identity'),
    'medico': ('auth.medico', 'identity'),
    'create_patient': ('patient.create', 'patient'),
    'list_patients': ('patient.list', 'patient'),
    'get_patient': ('patient.read', 'patient'),
    'update_patient': ('patient.update', 'patient'),
    'assign_doctor': ('patient.assign_doctor', 'patient'),
    'unassign_doctor': ('patient.unassign_doctor', 'patient'),
    'create_clinical_note': ('clinical_note.create', 'patient'),
    'list_clinical_notes': ('clinical_note.list', 'patient'),
    'create_note_correction': ('clinical_note.correct', 'clinical_note'),
    'list_note_corrections': ('clinical_note.corrections.list', 'clinical_note'),
    'create_appointment': ('appointment.create', 'patient'),
    'list_appointments': ('appointment.list', 'appointment'),
    'cancel_appointment': ('appointment.cancel', 'appointment'),
    'list_audit_events': ('audit_event.list', 'audit_event'),
    'list_doctors': ('doctor.list', 'identity'),
    'list_users': ('identity.list', 'identity'),
    'update_identity': ('identity.update', 'identity'),
}


class SlidingWindowLimiter:
    """Límite acotado por IP para un proceso local. No es un limitador distribuido."""
    def __init__(self, limit=120, window=60, max_clients=4096):
        self.limit, self.window, self.max_clients = limit, window, max_clients
        self.clients = {}

    def allowed(self, key, now=None):
        if self.limit == 0:
            return True
        now = time.monotonic() if now is None else now
        cutoff = now - self.window
        if key not in self.clients and len(self.clients) >= self.max_clients:
            self.clients = {k: q for k, q in self.clients.items() if q and q[-1] > cutoff}
            if len(self.clients) >= self.max_clients:
                return False
        queue = self.clients.setdefault(key, deque())
        while queue and queue[0] <= cutoff:
            queue.popleft()
        if len(queue) >= self.limit:
            return False
        queue.append(now)
        return True


class BodyLimitMiddleware:
    def __init__(self, app, max_bytes=65536):
        self.app, self.max_bytes = app, max_bytes

    async def __call__(self, scope, receive, send):
        if scope['type'] != 'http':
            return await self.app(scope, receive, send)
        chunks, size = [], 0
        while True:
            message = await receive()
            if message['type'] == 'http.disconnect':
                return
            chunk = message.get('body', b'')
            size += len(chunk)
            if size > self.max_bytes:
                response = JSONResponse({'detail': 'Cuerpo de petición demasiado grande'}, 413)
                return await response(scope, receive, send)
            chunks.append(chunk)
            if not message.get('more_body', False):
                break
        consumed = False

        async def replay():
            nonlocal consumed
            if not consumed:
                consumed = True
                return {'type': 'http.request', 'body': b''.join(chunks), 'more_body': False}
            return await receive()

        await self.app(scope, replay, send)


def failure_resource(request, resource_type):
    names = {
        'identity': ('object_id',),
        'clinical_note': ('note_id',),
        'appointment': ('appointment_id',),
        'patient': ('patient_id',),
    }.get(resource_type, ())
    for name in names:
        value = request.path_params.get(name)
        if value is not None:
            try:
                return str(UUID(str(value)))
            except ValueError:
                return None
    return None


def install_security_middleware(app):
    app.state.limiter = SlidingWindowLimiter(
        limit=int(os.getenv('RATE_LIMIT_PER_MINUTE', '120')),
    )

    @app.middleware('http')
    async def security_middleware(request, call_next):
        request_id = str(uuid4())
        request.state.request_id = request_id
        ip = request.client.host if request.client else 'unknown'
        if not app.state.limiter.allowed(ip):
            response = JSONResponse({'detail': 'Demasiadas solicitudes'}, 429,
                                    headers={'Retry-After': '60'})
        else:
            try:
                response = await call_next(request)
            except Exception:
                # No se vuelcan excepciones con parámetros SQL o contenido clínico.
                logger.error('Error interno de API request_id=%s', request_id)
                response = JSONResponse({'detail': 'Error interno del servidor'}, 500)

            route = request.scope.get('route')
            metadata = AUDIT_ACTIONS.get(getattr(route, 'name', ''))
            if metadata and response.status_code >= 400:
                action, resource_type = metadata
                outcome = 'denied' if response.status_code in (401, 403, 404) else 'error'
                logger.warning('API rechazada request_id=%s action=%s status=%s',
                               request_id, action, response.status_code)
                if os.getenv('AUDIT_FAILURE_EVENTS_ENABLED', '1') == '1':
                    await run_in_threadpool(
                        record_outcome_event,
                        actor_object_id=getattr(request.state, 'audit_actor', None),
                        action=action, resource_type=resource_type,
                        resource_id=failure_resource(request, resource_type),
                        outcome=outcome,
                    )
        response.headers['X-Request-ID'] = request_id
        response.headers['X-Content-Type-Options'] = 'nosniff'
        response.headers['X-Frame-Options'] = 'DENY'
        response.headers['Referrer-Policy'] = 'no-referrer'
        response.headers['Cache-Control'] = 'no-store'
        return response


class RedactQueryString(logging.Filter):
    def filter(self, record):
        # Uvicorn: (client, method, full_path, http_version, status_code).
        if isinstance(record.args, tuple) and len(record.args) == 5:
            values = list(record.args)
            if isinstance(values[2], str):
                values[2] = values[2].split('?', 1)[0]
                record.args = tuple(values)
        return True
