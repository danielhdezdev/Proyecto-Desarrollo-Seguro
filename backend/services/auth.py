import os
import math
import time
from pathlib import Path
from uuid import UUID

import jwt
from dotenv import load_dotenv
from fastapi import Depends, HTTPException, Request
from fastapi.security import OAuth2AuthorizationCodeBearer
from jwt.exceptions import PyJWKClientConnectionError, PyJWKClientError

from services.identities import ensure_active_identity


load_dotenv(Path(__file__).resolve().parents[1] / ".env")


def required(name):
    value = os.getenv(name, "").strip()

    if not value:
        raise RuntimeError(f"Falta configurar {name} en backend/.env")

    return value


TENANT_ID = str(UUID(required("ENTRA_TENANT_ID")))
API_CLIENT_ID = str(UUID(required("ENTRA_API_CLIENT_ID")))
WEB_CLIENT_ID = str(UUID(required("ENTRA_WEB_CLIENT_ID")))

API_SCOPE = required("ENTRA_API_SCOPE")
SCOPE_NAME = API_SCOPE.rsplit("/", 1)[-1]

AUTHORITY = f"https://login.microsoftonline.com/{TENANT_ID}"
ISSUER = f"{AUTHORITY}/v2.0"

GROUP_ROLES = {
    str(UUID(required("ENTRA_GROUP_MEDICOS_ID"))): "medico",
    str(UUID(required("ENTRA_GROUP_RECEPCION_ID"))): "recepcion",
    str(UUID(required("ENTRA_GROUP_AUDITORES_ID"))): "auditor",
    str(UUID(required("ENTRA_GROUP_ADMIN_APP_ID"))): "admin_app",
}

jwks_client = jwt.PyJWKClient(
    f"{AUTHORITY}/discovery/v2.0/keys",
    timeout=5,
    lifespan=300,
)

oauth2_scheme = OAuth2AuthorizationCodeBearer(
    authorizationUrl=f"{AUTHORITY}/oauth2/v2.0/authorize",
    tokenUrl=f"{AUTHORITY}/oauth2/v2.0/token",
    scopes={
        API_SCOPE: "Acceder a expedientes en nombre del usuario",
    },
)


def get_current_user(request: Request, token: str = Depends(oauth2_scheme)):
    try:
        signing_key = jwks_client.get_signing_key_from_jwt(token)

        claims = jwt.decode(
            token,
            signing_key.key,
            algorithms=["RS256"],
            audience=API_CLIENT_ID,
            issuer=ISSUER,
            leeway=30,
            options={
                "require": [
                    "exp",
                    "iat",
                    "nbf",
                    "iss",
                    "aud",
                    "sub",
                    "tid",
                    "oid",
                ]
            },
        )

        if (
            claims.get("ver") != "2.0"
            or claims["tid"] != TENANT_ID
            or claims.get("azp") != WEB_CLIENT_ID
        ):
            raise jwt.InvalidTokenError()

        if not isinstance(claims['oid'], str):
            raise jwt.InvalidTokenError()
        if isinstance(claims['iat'], bool) or not isinstance(claims['iat'], (int, float)):
            raise jwt.InvalidTokenError()
        if not math.isfinite(claims['iat']) or not 0 <= claims['iat'] <= time.time() + 30:
            raise jwt.InvalidTokenError()
        object_id = str(UUID(claims["oid"]))

    except PyJWKClientConnectionError:
        raise HTTPException(
            status_code=503,
            detail="No se pudieron obtener las claves de Entra",
        ) from None

    except (jwt.InvalidTokenError, PyJWKClientError, ValueError, TypeError):
        raise HTTPException(
            status_code=401,
            detail="Token inválido o vencido",
            headers={"WWW-Authenticate": "Bearer"},
        ) from None

    request.state.audit_actor = object_id

    scopes = claims.get("scp")

    if not isinstance(scopes, str) or SCOPE_NAME not in scopes.split():
        raise HTTPException(
            status_code=403,
            detail="El token no incluye el scope requerido",
        )

    # Si Entra no pudo incluir todos los grupos, denegamos el acceso.
    claim_names = claims.get("_claim_names", {})

    if claims.get("hasgroups") or (
        isinstance(claim_names, dict) and "groups" in claim_names
    ):
        raise HTTPException(
            status_code=403,
            detail="Membresía de grupos pendiente de resolver",
        )

    groups = claims.get("groups", [])

    if not isinstance(groups, list) or not all(
        isinstance(group, str) for group in groups
    ):
        raise HTTPException(
            status_code=403,
            detail="Membresía de grupos inválida",
        )

    roles = sorted({
        GROUP_ROLES[group]
        for group in groups
        if group in GROUP_ROLES
    })

    if not roles:
        raise HTTPException(
            status_code=403,
            detail="El usuario no pertenece a un grupo autorizado",
        )

    user = {
        "object_id": object_id,
        "tenant_id": TENANT_ID,
        "roles": roles,
    }
    # Conservar sólo una identidad criptográficamente verificada para auditoría.
    request.state.audit_actor = object_id
    ensure_active_identity(object_id, roles, claims['iat'], claims.get('name'))
    request.state.user = user
    return user
