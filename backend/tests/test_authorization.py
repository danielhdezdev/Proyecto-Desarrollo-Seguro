import importlib
from datetime import datetime, timedelta, timezone
from unittest.mock import Mock

import pytest
from fastapi.testclient import TestClient

from server import app
from services.auth import get_current_user


PATIENT_ID = "bbde11a6-9cf9-4717-b732-38dc78e2670a"
DOCTOR_ID = "cc8d7814-1d44-4b8c-af17-96306a05a60d"
APPOINTMENT_ID = "45ce67af-bdcf-4bf8-87d2-da6f871d0c3d"

PATIENT = {
    "first_name": "Paciente",
    "last_name": "Prueba",
    "birth_date": "2000-01-01",
    "phone": None,
}

START = (
    datetime.now(timezone.utc) + timedelta(days=1)
).replace(microsecond=0)

APPOINTMENT = {
    "patient_id": PATIENT_ID,
    "doctor_object_id": DOCTOR_ID,
    "starts_at": START.isoformat(),
    "ends_at": (START + timedelta(minutes=30)).isoformat(),
}


@pytest.fixture
def authenticated_client(monkeypatch):
    user = {
        "object_id": DOCTOR_ID,
        "tenant_id": "2b50cacc-7274-4976-b71f-5df60e0fdfe3",
        "roles": [],
    }

    def forbidden_database_connection(*args, **kwargs):
        raise AssertionError(
            "Una operación sin permisos intentó acceder a SQL"
        )

    modules = [
        "routes.patients",
        "routes.assignments",
        "routes.clinical_notes",
        "routes.appointments",
        "routes.audit",
        "services.audit",
    ]

    for module_name in modules:
        module = importlib.import_module(module_name)

        monkeypatch.setattr(
            module,
            "get_connection",
            forbidden_database_connection,
        )

        # Aislamos la escritura de auditoría en estas pruebas.
        if hasattr(module, "record_denied_event"):
            monkeypatch.setattr(
                module,
                "record_denied_event",
                Mock(),
            )

    previous_overrides = app.dependency_overrides.copy()
    app.dependency_overrides[get_current_user] = lambda: user

    try:
        with TestClient(app) as client:
            yield client, user
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(previous_overrides)


@pytest.mark.parametrize(
    "role,method,path,payload",
    [
        (
            "medico",
            "POST",
            "/patients",
            PATIENT,
        ),
        (
            "medico",
            "PATCH",
            f"/patients/{PATIENT_ID}",
            {"phone": "3312345678"},
        ),
        (
            "recepcion",
            "GET",
            f"/patients/{PATIENT_ID}/notes",
            None,
        ),
        (
            "admin_app",
            "GET",
            "/patients",
            None,
        ),
        (
            "recepcion",
            "POST",
            f"/patients/{PATIENT_ID}/assignments",
            {"doctor_object_id": DOCTOR_ID},
        ),
        (
            "medico",
            "POST",
            "/appointments",
            APPOINTMENT,
        ),
        (
            "medico",
            "POST",
            f"/appointments/{APPOINTMENT_ID}/cancel",
            None,
        ),
        (
            "medico",
            "GET",
            "/audit/events",
            None,
        ),
        (
            "auditor",
            "POST",
            f"/patients/{PATIENT_ID}/notes",
            {"content": "Nota ficticia de prueba"},
        ),
        (
            "auditor",
            "GET",
            "/appointments",
            None,
        ),
    ],
)
def test_role_cannot_execute_forbidden_operation(
    authenticated_client,
    role,
    method,
    path,
    payload,
):
    client, user = authenticated_client
    user["roles"] = [role]

    response = client.request(method, path, json=payload)

    assert response.status_code == 403, response.text
    assert "Se requiere el rol" in response.json()["detail"]