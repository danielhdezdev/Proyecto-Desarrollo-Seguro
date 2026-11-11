"""Pruebas de cierre con dobles SQL: decisiones, parámetros y transacciones."""
from datetime import datetime, timezone
from unittest.mock import Mock
from uuid import UUID

import pyodbc
import pytest
from fastapi import HTTPException, Request
from fastapi.testclient import TestClient

import routes.clinical_notes as notes
import routes.identities as identity_routes
import routes.assignments as assignments
import services.identities as identities
import services.http_security as http_security
from services.auth import get_current_user
from server import app

PATIENT = 'bbde11a6-9cf9-4717-b732-38dc78e2670a'
NOTE = '7edfb3ae-010a-4ac6-94f6-3141740ca8a3'
CORRECTION = '2df928dc-e857-43f3-9e85-d0ab49f39518'
ACTOR = 'cc8d7814-1d44-4b8c-af17-96306a05a60d'
OTHER = '82ab198e-c688-4657-95ac-ae970e85d67b'
NOW = datetime(2026, 11, 11, 6, 0)
PATH = f'/patients/{PATIENT}/notes/{NOTE}/corrections'
PAYLOAD = {'content': 'Corrección ficticia', 'reason': 'Aclaración', 'expected_revision': 0}


class Connection:
    def __init__(self, *results):
        self.results = iter(results)
        self.executed, self.commits, self.closed = [], 0, False
    def cursor(self):
        return Cursor(self)
    def commit(self):
        self.commits += 1
    def close(self):
        self.closed = True


class Cursor:
    def __init__(self, connection):
        self.connection, self.rows = connection, []
    def execute(self, sql, *params):
        self.connection.executed.append((sql, params))
        result = next(self.connection.results)
        if isinstance(result, Exception):
            raise result
        self.rows = list(result)
        return self
    def fetchone(self):
        return self.rows.pop(0) if self.rows else None
    def fetchall(self):
        rows, self.rows = self.rows, []
        return rows
    def close(self):
        pass


@pytest.fixture
def client():
    user = {'object_id': ACTOR, 'tenant_id': 'test', 'roles': ['medico']}
    def identity(request: Request):
        request.state.audit_actor = user['object_id']
        return user
    previous = app.dependency_overrides.copy()
    app.dependency_overrides[get_current_user] = identity
    try:
        with TestClient(app) as c:
            yield c, user
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(previous)


def inject(monkeypatch, module, connection):
    monkeypatch.setattr(module, 'get_connection', lambda: connection)
    audit = Mock()
    monkeypatch.setattr(module, 'record_audit_event', audit)
    return audit


def test_correction_is_append_only_and_audited(client, monkeypatch):
    db = Connection([(ACTOR,)], [(0,)], [(CORRECTION, NOTE, 1, ACTOR, PAYLOAD['content'], PAYLOAD['reason'], NOW)])
    audit = inject(monkeypatch, notes, db)
    r = client[0].post(PATH, json=PAYLOAD)
    assert r.status_code == 201, r.text
    assert r.json()['revision_number'] == 1
    assert r.json()['author_object_id'] == ACTOR
    assert db.commits == 1 and db.closed
    assert not any('UPDATE dbo.clinical_notes' in sql for sql, _ in db.executed)
    assert db.executed[-1][1] == (NOTE, 1, ACTOR, PAYLOAD['content'], PAYLOAD['reason'])
    assert audit.call_args.kwargs['related_object_id'] == NOTE


@pytest.mark.parametrize('results,status', [
    ([], 404),
    ([(OTHER,)], 403),
])
def test_correction_rejects_missing_access_or_other_author(client, monkeypatch, results, status):
    db = Connection(results)
    audit = inject(monkeypatch, notes, db)
    assert client[0].post(PATH, json=PAYLOAD).status_code == status
    assert db.commits == 0 and db.closed
    audit.assert_not_called()


def test_stale_revision_prevents_insert(client, monkeypatch):
    db = Connection([(ACTOR,)], [(2,)])
    inject(monkeypatch, notes, db)
    assert client[0].post(PATH, json=PAYLOAD).status_code == 409
    assert db.commits == 0 and db.closed
    assert not any('INSERT' in sql for sql, _ in db.executed)


def test_failed_audit_prevents_correction_commit(client, monkeypatch):
    db = Connection([(ACTOR,)], [(0,)], [(CORRECTION, NOTE, 1, ACTOR, 'Contenido', 'Razón', NOW)])
    audit = inject(monkeypatch, notes, db)
    audit.side_effect = pyodbc.Error('HY000', 'sensitive details')
    r = client[0].post(PATH, json=PAYLOAD)
    assert r.status_code == 503
    assert db.commits == 0 and db.closed
    assert 'sensitive' not in r.text


def test_assigned_doctor_can_read_other_authors_history(client, monkeypatch):
    db = Connection([(OTHER,)], [(CORRECTION, NOTE, 1, OTHER, 'Contenido', 'Razón', NOW)])
    inject(monkeypatch, notes, db)
    r = client[0].get(PATH)
    assert r.status_code == 200, r.text
    assert r.json()[0]['author_object_id'] == OTHER
    assert db.commits == 1


def test_notes_preserve_original_and_expose_latest(client, monkeypatch):
    db = Connection([(1,)], [(NOTE, PATIENT, ACTOR, 'Original', NOW, CORRECTION, 'Corregida', 2)])
    inject(monkeypatch, notes, db)
    r = client[0].get(f'/patients/{PATIENT}/notes')
    assert r.status_code == 200, r.text
    assert r.json()[0]['content'] == 'Original'
    assert r.json()[0]['effective_content'] == 'Corregida'
    assert r.json()[0]['revision_number'] == 2


@pytest.mark.parametrize('body', [
    {**PAYLOAD, 'author_object_id': OTHER},
    {**PAYLOAD, 'expected_revision': -1},
    {**PAYLOAD, 'expected_revision': True},
    {**PAYLOAD, 'content': ' '},
    {**PAYLOAD, 'reason': ''},
])
def test_invalid_correction_does_not_reach_sql(client, monkeypatch, body):
    getter = Mock(side_effect=AssertionError('SQL no permitido'))
    monkeypatch.setattr(notes, 'get_connection', getter)
    assert client[0].post(PATH, json=body).status_code == 422
    getter.assert_not_called()


@pytest.mark.parametrize('role', ['recepcion', 'admin_app', 'auditor'])
def test_non_doctors_cannot_correct(client, monkeypatch, role):
    client[1]['roles'] = [role]
    getter = Mock(side_effect=AssertionError('SQL no permitido'))
    monkeypatch.setattr(notes, 'get_connection', getter)
    assert client[0].post(PATH, json=PAYLOAD).status_code == 403
    getter.assert_not_called()


@pytest.mark.parametrize('active,cutoff,age', [
    (False, datetime(2000, 1, 1), 0),
    (True, NOW, 60),
])
def test_disabled_identity_or_old_token_denied(monkeypatch, active, cutoff, age):
    db = Connection([(active, cutoff)])
    monkeypatch.setattr(identities, 'get_connection', lambda: db)
    with pytest.raises(HTTPException) as e:
        identities.ensure_active_identity(ACTOR, ['medico'], NOW.replace(tzinfo=timezone.utc).timestamp()-age)
    assert e.value.status_code == 403
    assert db.commits == 0 and len(db.executed) == 1


@pytest.mark.parametrize('roles,is_doctor', [(['medico'], 1), (['recepcion'], 0)])
def test_only_verified_doctor_role_enters_directory(monkeypatch, roles, is_doctor):
    db = Connection([], [])
    monkeypatch.setattr(identities, 'get_connection', lambda: db)
    identities.ensure_active_identity(ACTOR, roles, NOW.replace(tzinfo=timezone.utc).timestamp())
    assert db.commits == 1
    assert db.executed[-1][1][-1] == is_doctor


def test_identity_db_failure_fails_closed(monkeypatch):
    monkeypatch.setattr(identities, 'get_connection', Mock(side_effect=pyodbc.Error('private details')))
    with pytest.raises(HTTPException) as e:
        identities.ensure_active_identity(ACTOR, ['medico'], NOW.replace(tzinfo=timezone.utc).timestamp())
    assert e.value.status_code == 503
    assert 'private' not in e.value.detail


def test_unknown_doctor_cannot_receive_assignment(client, monkeypatch):
    client[1]['roles'] = ['admin_app']
    db = Connection([])
    inject(monkeypatch, assignments, db)
    assert client[0].post(f'/patients/{PATIENT}/assignments', json={'doctor_object_id': OTHER}).status_code == 404
    assert not any('INSERT' in sql for sql, _ in db.executed)


def test_known_doctor_assignment_audits_recipient(client, monkeypatch):
    client[1]['roles'] = ['admin_app']
    db = Connection([(1,)], [(PATIENT, OTHER, ACTOR, NOW)])
    audit = inject(monkeypatch, assignments, db)
    r = client[0].post(f'/patients/{PATIENT}/assignments', json={'doctor_object_id': OTHER})
    assert r.status_code == 201, r.text
    assert audit.call_args.kwargs['related_object_id'] == OTHER


def test_admin_cannot_disable_self(client, monkeypatch):
    client[1]['roles'] = ['admin_app']
    getter = Mock(side_effect=AssertionError('SQL no permitido'))
    monkeypatch.setattr(identity_routes, 'get_connection', getter)
    assert client[0].patch(f'/admin/users/{ACTOR}', json={'is_active': False}).status_code == 409
    getter.assert_not_called()


def test_admin_can_disable_another_identity(client, monkeypatch):
    client[1]['roles'] = ['admin_app']
    db = Connection([(OTHER, 'Prueba', False, True, NOW, NOW)])
    audit = inject(monkeypatch, identity_routes, db)
    r = client[0].patch(f'/admin/users/{OTHER}', json={'is_active': False})
    assert r.status_code == 200, r.text
    assert r.json()['is_active'] is False and db.commits == 1
    assert audit.call_args.kwargs['action'] == 'identity.disable'


def test_non_admin_cannot_disable(client, monkeypatch):
    getter = Mock(side_effect=AssertionError('SQL no permitido'))
    monkeypatch.setattr(identity_routes, 'get_connection', getter)
    assert client[0].patch(f'/admin/users/{OTHER}', json={'is_active': False}).status_code == 403
    getter.assert_not_called()


def test_assignment_can_be_withdrawn_and_audited(client, monkeypatch):
    client[1]['roles'] = ['admin_app']
    db = Connection([(PATIENT,)])
    audit = inject(monkeypatch, assignments, db)
    assert client[0].delete(f'/patients/{PATIENT}/assignments/{OTHER}').status_code == 200
    assert db.commits == 1
    assert audit.call_args.kwargs['related_object_id'] == OTHER


@pytest.mark.parametrize('origin,status,allowed', [
    ('http://localhost:3000', 200, True),
    ('https://untrusted.example', 400, False),
])
def test_cors_origin_policy(client, origin, status, allowed):
    r = client[0].options('/patients', headers={
        'Origin': origin, 'Access-Control-Request-Method': 'GET',
        'Access-Control-Request-Headers': 'authorization',
    })
    assert r.status_code == status
    assert ('access-control-allow-origin' in r.headers) is allowed


def test_validation_error_does_not_echo_clinical_input(client):
    secret = 'contenido clinico privado'
    r = client[0].post(PATH, json={**PAYLOAD, 'extra': secret})
    assert r.status_code == 422
    assert secret not in r.text


def test_body_limit_blocks_before_route(client, monkeypatch):
    getter = Mock(side_effect=AssertionError('SQL no permitido'))
    monkeypatch.setattr(notes, 'get_connection', getter)
    assert client[0].post(f'/patients/{PATIENT}/notes', json={'content': 'x'*70000}).status_code == 413
    getter.assert_not_called()


def test_security_headers_and_request_id(client):
    r = client[0].get('/auth/me')
    assert r.headers['cache-control'] == 'no-store'
    assert r.headers['x-content-type-options'] == 'nosniff'
    UUID(r.headers['x-request-id'])


def test_rejection_audited_once(client, monkeypatch):
    monkeypatch.setenv('AUDIT_FAILURE_EVENTS_ENABLED', '1')
    sink = Mock()
    monkeypatch.setattr(http_security, 'record_outcome_event', sink)
    client[1]['roles'] = ['recepcion']
    assert client[0].get(f'/patients/{PATIENT}/notes').status_code == 403
    sink.assert_called_once_with(actor_object_id=ACTOR, action='clinical_note.list',
                                 resource_type='patient', resource_id=PATIENT, outcome='denied')


def test_rate_limiter_and_forwarded_ip(client, monkeypatch):
    previous = app.state.limiter
    app.state.limiter = http_security.SlidingWindowLimiter(limit=1)
    try:
        assert client[0].get('/').status_code == 200
        r = client[0].get('/', headers={'X-Forwarded-For': 'different'})
        assert r.status_code == 429 and r.headers['retry-after'] == '60'
    finally:
        app.state.limiter = previous
    limiter = http_security.SlidingWindowLimiter(limit=1, window=60)
    assert limiter.allowed('ip', now=0)
    assert not limiter.allowed('ip', now=59)
    assert limiter.allowed('ip', now=60)


def test_rate_limiter_memory_bound():
    limiter = http_security.SlidingWindowLimiter(limit=1, max_clients=2)
    assert limiter.allowed('a', now=0) and limiter.allowed('b', now=0)
    assert not limiter.allowed('c', now=0)
    assert len(limiter.clients) == 2
    assert limiter.allowed('c', now=61)
    assert len(limiter.clients) <= 2


def test_oidc_callback_query_is_redacted_from_access_log():
    import logging
    r = logging.LogRecord('uvicorn.access', 20, '', 0, '%s %s %s %s %s',
        ('client', 'GET', '/docs/oauth2-redirect?code=secret&state=private', '1.1', 200), None)
    http_security.RedactQueryString().filter(r)
    assert 'secret' not in r.getMessage() and 'private' not in r.getMessage()


def test_unknown_doctor_cannot_receive_appointment(client, monkeypatch):
    from datetime import timedelta
    import routes.appointments as routes
    client[1]['roles'] = ['recepcion']
    db = Connection([])
    inject(monkeypatch, routes, db)
    start = (datetime.now(timezone.utc)+timedelta(days=1)).replace(microsecond=0)
    r = client[0].post('/appointments', json={
        'patient_id': PATIENT, 'doctor_object_id': OTHER,
        'starts_at': start.isoformat(), 'ends_at': (start+timedelta(minutes=30)).isoformat(),
    })
    assert r.status_code == 404
    assert db.commits == 0
    assert not any('INSERT' in sql for sql, _ in db.executed)


def test_overlap_conflict_does_not_insert_appointment(client, monkeypatch):
    from datetime import timedelta
    import routes.appointments as routes
    client[1]['roles'] = ['recepcion']
    # Doctor activo; SET LOCK_TIMEOUT; horario ocupado.
    db = Connection([(1,)], [], [(CORRECTION,)])
    inject(monkeypatch, routes, db)
    start = (datetime.now(timezone.utc)+timedelta(days=1)).replace(microsecond=0)
    r = client[0].post('/appointments', json={
        'patient_id': PATIENT, 'doctor_object_id': OTHER,
        'starts_at': start.isoformat(), 'ends_at': (start+timedelta(minutes=30)).isoformat(),
    })
    assert r.status_code == 409
    assert db.commits == 0
    assert not any('INSERT' in sql for sql, _ in db.executed)


def test_doctor_directory_contains_only_active_registered_doctors(client, monkeypatch):
    client[1]['roles'] = ['recepcion']
    db = Connection([(OTHER, 'Médico prueba', True, True, NOW, NOW)])
    inject(monkeypatch, identity_routes, db)
    r = client[0].get('/directory/doctors')
    assert r.status_code == 200, r.text
    assert r.json()[0]['object_id'] == OTHER
    assert r.json()[0]['is_doctor'] is True
    assert db.commits == 1


def test_global_service_error_does_not_expose_sql(client, monkeypatch):
    client[1]['roles'] = ['admin_app']
    monkeypatch.setattr(identity_routes, 'get_connection', Mock(side_effect=pyodbc.Error('private SQL content')))
    r = client[0].get('/admin/users')
    assert r.status_code == 503
    assert 'private SQL' not in r.text


@pytest.mark.parametrize('field,value', [('content', '😀'*2001), ('reason', '😀'*251)])
def test_utf16_sql_limits_are_validated_before_insert(client, field, value):
    response = client[0].post(PATH, json={**PAYLOAD, field: value})
    assert response.status_code == 422


def test_utf16_name_limit_is_validated_before_insert(client):
    client[1]['roles'] = ['recepcion']
    response = client[0].post('/patients', json={
        'first_name': '😀'*51, 'last_name': 'Prueba', 'birth_date': '2000-01-01',
    })
    assert response.status_code == 422
