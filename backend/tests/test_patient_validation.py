import pytest
from fastapi.testclient import TestClient

import routes.patients as patients_routes
from server import app
from services.auth import get_current_user


PATIENT_ID = "bbde11a6-9cf9-4717-b732-38dc78e2670a"

VALID_PATIENT = {
    "first_name": "Ana",
    "last_name": "Paciente Prueba",
    "birth_date": "2000-01-01",
    "phone": None,
}


@pytest.fixture
def client(monkeypatch):
    def forbidden_database_connection(*args, **kwargs):
        raise AssertionError(
            "Una solicitud inválida intentó acceder a SQL"
        )

    def reception_user():
        return {
            "object_id": "f40a0814-7706-4c9b-9dfb-bfdd0c7daeec",
            "tenant_id": "2b50cacc-7274-4976-b71f-5df60e0fdfe3",
            "roles": ["recepcion"],
        }

    monkeypatch.setattr(
        patients_routes,
        "get_connection",
        forbidden_database_connection,
    )

    previous_overrides = app.dependency_overrides.copy()
    app.dependency_overrides[get_current_user] = reception_user

    try:
        with TestClient(app) as test_client:
            yield test_client
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(previous_overrides)


@pytest.mark.parametrize(
    "method,path,payload,expected_location",
    [
        (
            "GET",
            "/patients?limit=101",
            None,
            ["query", "limit"],
        ),
        (
            "GET",
            "/patients?offset=-1",
            None,
            ["query", "offset"],
        ),
        (
            "GET",
            "/patients/abc",
            None,
            ["path", "patient_id"],
        ),
        (
            "POST",
            "/patients",
            {**VALID_PATIENT, "first_name": "   "},
            ["body", "first_name"],
        ),
        (
            "POST",
            "/patients",
            {**VALID_PATIENT, "birth_date": "2999-01-01"},
            ["body", "birth_date"],
        ),
        (
            "POST",
            "/patients",
            {**VALID_PATIENT, "id": PATIENT_ID},
            ["body", "id"],
        ),
        (
            "PATCH",
            f"/patients/{PATIENT_ID}",
            {},
            ["body"],
        ),
        (
            "PATCH",
            f"/patients/{PATIENT_ID}",
            {"first_name": None},
            ["body"],
        ),
    ],
)
def test_invalid_patient_requests(
    client,
    method,
    path,
    payload,
    expected_location,
):
    response = client.request(method, path, json=payload)

    assert response.status_code == 422, response.text

    errors = response.json()["detail"]
    assert any(
        error["loc"] == expected_location
        for error in errors
    ), errors