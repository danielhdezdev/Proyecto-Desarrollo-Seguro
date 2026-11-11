from fastapi import Depends, FastAPI, HTTPException
from routes.patients import router as patients_router
from routes.assignments import router as assignments_router
from routes.clinical_notes import router as clinical_notes_router
from routes.appointments import router as appointments_router
from routes.audit import router as audit_router
from services.auth import API_SCOPE, WEB_CLIENT_ID, get_current_user


app = FastAPI(
    title="Expedientes clínicos",
    swagger_ui_init_oauth={
        "clientId": WEB_CLIENT_ID,
        "usePkceWithAuthorizationCodeGrant": True,
        "scopes": [API_SCOPE],
    },
    swagger_ui_parameters={
        "persistAuthorization": False,
    },
)


@app.get("/")
def home():
    return {"message": "Servidor funcionando"}


@app.get("/auth/me")
def me(user: dict = Depends(get_current_user)):
    return user


@app.get("/auth/medico")
def medico(user: dict = Depends(get_current_user)):
    if "medico" not in user["roles"]:
        raise HTTPException(
            status_code=403,
            detail="Se requiere el rol medico",
        )

    return {"message": "Permiso médico verificado"}

app.include_router(patients_router)
app.include_router(assignments_router)
app.include_router(clinical_notes_router)
app.include_router(audit_router)
app.include_router(appointments_router)