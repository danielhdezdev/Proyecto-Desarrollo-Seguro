import logging
import os

import pyodbc
from azure.core.exceptions import AzureError
from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.middleware.trustedhost import TrustedHostMiddleware

from routes.patients import router as patients_router
from routes.assignments import router as assignments_router
from routes.clinical_notes import router as clinical_notes_router
from routes.appointments import router as appointments_router
from routes.audit import router as audit_router
from routes.identities import router as identities_router
from services.auth import API_SCOPE, WEB_CLIENT_ID, get_current_user
from services.http_security import (
    BodyLimitMiddleware, RedactQueryString, install_security_middleware,
)

app = FastAPI(
    title='Expedientes clínicos',
    version='0.2.0',
    swagger_ui_init_oauth={
        'clientId': WEB_CLIENT_ID,
        'usePkceWithAuthorizationCodeGrant': True,
        'scopes': [API_SCOPE],
    },
    swagger_ui_parameters={'persistAuthorization': False},
)

# También protege mensajes del callback OIDC en los access logs de Uvicorn.
logging.getLogger('uvicorn.access').addFilter(RedactQueryString())

app.add_middleware(BodyLimitMiddleware, max_bytes=65536)
install_security_middleware(app)
app.add_middleware(
    TrustedHostMiddleware,
    allowed_hosts=os.getenv('ALLOWED_HOSTS', 'localhost,127.0.0.1').split(','),
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=[origin.strip() for origin in os.getenv(
        'CORS_ORIGINS', 'http://localhost:3000,http://127.0.0.1:3000'
    ).split(',') if origin.strip()],
    allow_credentials=False,
    allow_methods=['GET', 'POST', 'PATCH', 'DELETE', 'OPTIONS'],
    allow_headers=['Authorization', 'Content-Type'],
    expose_headers=['X-Request-ID', 'Retry-After'],
)


@app.exception_handler(RequestValidationError)
async def validation_error(request: Request, exc: RequestValidationError):
    # No reflejar notas, tokens o entradas completas en el cuerpo del error.
    errors = [{'loc': e['loc'], 'type': e['type'], 'msg': e['msg']} for e in exc.errors()]
    return JSONResponse({'detail': errors}, status_code=422)


@app.exception_handler(pyodbc.Error)
@app.exception_handler(AzureError)
async def data_service_error(request: Request, exc):
    logging.getLogger(__name__).error('Servicio de datos no disponible')
    return JSONResponse({'detail': 'Servicio de datos temporalmente no disponible'}, 503)


@app.get('/')
def home():
    return {'message': 'Servidor funcionando'}


@app.get('/auth/me')
def me(user: dict = Depends(get_current_user)):
    return user


@app.get('/auth/medico')
def medico(user: dict = Depends(get_current_user)):
    if 'medico' not in user['roles']:
        raise HTTPException(403, 'Se requiere el rol medico')
    return {'message': 'Permiso médico verificado'}


for router in (patients_router, assignments_router, clinical_notes_router,
               audit_router, appointments_router, identities_router):
    app.include_router(router)
