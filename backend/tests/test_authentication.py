import importlib

import pytest
from fastapi.testclient import TestClient

from server import app


PATIENT_ID = "bbde11a6-9cf9-4717-b732-38dc78e2670a"


@pytest.fixture
def client(monkeypatch):
    def forbidden_database_connection(*args, **kwargs):
        raise AssertionError(
            "Una solicitud sin sesión intentó acceder a SQL"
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

    with TestClient(app) as test_client:
        yield test_client


@pytest.mark.parametrize(
    "path",
    [
        "/auth/me",
        "/patients",
        f"/patients/{PATIENT_ID}",
        f"/patients/{PATIENT_ID}/notes",
        "/appointments",
        "/audit/events",
    ],
)
def test_protected_queries_require_authentication(client, path):
    response = client.get(path)

    assert response.status_code == 401, response.text
    assert response.headers.get("www-authenticate") == "Bearer"