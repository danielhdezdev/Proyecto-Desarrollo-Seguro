import os
from contextlib import closing

import pytest
from fastapi.testclient import TestClient

from database.connection import get_connection
from server import app
from services.auth import get_current_user


ANA_ID = "bbde11a6-9cf9-4717-b732-38dc78e2670a"
LUIS_ID = "9adcc945-3fdc-4d63-8b35-7526252ba2a1"
DOCTOR_ID = "cc8d7814-1d44-4b8c-af17-96306a05a60d"

pytestmark = pytest.mark.skipif(
    os.getenv("RUN_AZURE_INTEGRATION") != "1",
    reason="Requiere habilitar las pruebas contra Azure SQL",
)


@pytest.fixture(scope="module")
def doctor_client():
    # Verifica que los datos de laboratorio sigan siendo válidos.
    query = """
        SELECT
            p.id,
            CASE WHEN EXISTS (
                SELECT 1
                FROM dbo.patient_doctor_assignments AS a
                WHERE a.patient_id = p.id
                  AND a.doctor_object_id = ?
            ) THEN 1 ELSE 0 END AS assigned
        FROM dbo.patients AS p
        WHERE p.id IN (?, ?);
    """

    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            cursor.execute(query, DOCTOR_ID, ANA_ID, LUIS_ID)
            assignments = {
                str(row[0]).lower(): row[1]
                for row in cursor.fetchall()
            }

    assert assignments == {
        ANA_ID: 1,
        LUIS_ID: 0,
    }, "El laboratorio requiere a Ana asignada y Luis sin asignar"

    def doctor_user():
        return {
            "object_id": DOCTOR_ID,
            "tenant_id": "2b50cacc-7274-4976-b71f-5df60e0fdfe3",
            "roles": ["medico"],
        }

    previous_overrides = app.dependency_overrides.copy()
    app.dependency_overrides[get_current_user] = doctor_user

    try:
        with TestClient(app) as client:
            yield client
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(previous_overrides)


def test_doctor_list_excludes_unassigned_patient(doctor_client):
    response = doctor_client.get(
        "/patients",
        params={"limit": 100, "offset": 0},
    )

    assert response.status_code == 200, response.text

    patient_ids = {
        patient["id"]
        for patient in response.json()
    }

    assert ANA_ID in patient_ids
    assert LUIS_ID not in patient_ids


def test_doctor_can_read_assigned_patient(doctor_client):
    response = doctor_client.get(f"/patients/{ANA_ID}")

    assert response.status_code == 200, response.text
    assert response.json()["id"] == ANA_ID


def test_doctor_cannot_read_unassigned_patient(doctor_client):
    response = doctor_client.get(f"/patients/{LUIS_ID}")

    assert response.status_code == 404, response.text
    assert response.json()["detail"] == "Paciente no encontrado"


def test_doctor_cannot_read_unassigned_notes(doctor_client):
    response = doctor_client.get(f"/patients/{LUIS_ID}/notes")

    assert response.status_code == 404, response.text
    assert response.json()["detail"] == "Paciente no encontrado"