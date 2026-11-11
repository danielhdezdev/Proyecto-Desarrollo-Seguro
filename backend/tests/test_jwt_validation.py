import time
from types import SimpleNamespace
from uuid import UUID

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

import services.auth as auth
from server import app


USER_ID = "cc8d7814-1d44-4b8c-af17-96306a05a60d"

def different_uuid(value):
    return str(UUID(int=UUID(value).int ^ 1))


@pytest.fixture(scope="module")
def signing_keys():
    trusted_key = rsa.generate_private_key(
        public_exponent=65537,
        key_size=2048,
    )
    untrusted_key = rsa.generate_private_key(
        public_exponent=65537,
        key_size=2048,
    )
    return trusted_key, untrusted_key


@pytest.fixture
def jwt_client(monkeypatch, signing_keys):
    trusted_key, _ = signing_keys

    # Sustituimos la descarga de claves, no la validación JWT.
    monkeypatch.setattr(
        auth.jwks_client,
        "get_signing_key_from_jwt",
        lambda token: SimpleNamespace(
            key=trusted_key.public_key()
        ),
    )

    previous_overrides = app.dependency_overrides.copy()
    app.dependency_overrides.pop(auth.get_current_user, None)

    try:
        with TestClient(app) as client:
            yield client
    finally:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(previous_overrides)


@pytest.fixture
def make_token(signing_keys):
    trusted_key, _ = signing_keys

    doctor_group = next(
        group_id
        for group_id, role in auth.GROUP_ROLES.items()
        if role == "medico"
    )

    def create_token(updates=None, omit=(), key=None):
        now = int(time.time())

        claims = {
            "exp": now + 3600,
            "iat": now - 60,
            "nbf": now - 60,
            "iss": auth.ISSUER,
            "aud": auth.API_CLIENT_ID,
            "sub": "test-subject",
            "tid": auth.TENANT_ID,
            "oid": USER_ID,
            "ver": "2.0",
            "azp": auth.WEB_CLIENT_ID,
            "scp": auth.SCOPE_NAME,
            "groups": [doctor_group],
        }

        if updates:
            claims.update(updates)

        for name in omit:
            claims.pop(name, None)

        return jwt.encode(
            claims,
            key if key is not None else trusted_key,
            algorithm="RS256",
            headers={"kid": "test-key"},
        )

    return create_token


def request_me(client, token):
    return client.get(
        "/auth/me",
        headers={"Authorization": f"Bearer {token}"},
    )


def test_valid_signed_token(jwt_client, make_token):
    response = request_me(jwt_client, make_token())

    assert response.status_code == 200, response.text
    assert response.json() == {
        "object_id": USER_ID,
        "tenant_id": auth.TENANT_ID,
        "roles": ["medico"],
    }


@pytest.mark.parametrize(
    "updates",
    [
        {"exp": 1},
        {"nbf": 4102444800},
        {"iss": "https://invalid.example/v2.0"},
        {"aud": "another-api"},
        {"tid": different_uuid(auth.TENANT_ID)},
        {"azp": different_uuid(auth.WEB_CLIENT_ID)},
        {"ver": "1.0"},
    ],
    ids=[
        "expired",
        "not-yet-valid",
        "wrong-issuer",
        "wrong-audience",
        "wrong-tenant",
        "wrong-client",
        "wrong-version",
    ],
)
def test_invalid_claims_are_rejected(
    jwt_client,
    make_token,
    updates,
):
    response = request_me(jwt_client, make_token(updates))

    assert response.status_code == 401, response.text


def test_wrong_signature_is_rejected(
    jwt_client,
    make_token,
    signing_keys,
):
    _, untrusted_key = signing_keys

    response = request_me(
        jwt_client,
        make_token(key=untrusted_key),
    )

    assert response.status_code == 401, response.text


def test_missing_expiration_is_rejected(jwt_client, make_token):
    response = request_me(
        jwt_client,
        make_token(omit=("exp",)),
    )

    assert response.status_code == 401, response.text


def test_missing_required_scope_is_rejected(jwt_client, make_token):
    response = request_me(
        jwt_client,
        make_token({"scp": "another_scope"}),
    )

    assert response.status_code == 403, response.text


def test_unrecognized_group_is_rejected(jwt_client, make_token):
    response = request_me(
        jwt_client,
        make_token({
            "groups": [
                "00000000-0000-0000-0000-000000000003"
            ]
        }),
    )

    assert response.status_code == 403, response.text