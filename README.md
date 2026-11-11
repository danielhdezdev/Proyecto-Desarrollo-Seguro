# Expedientes clínicos

Proyecto académico de Desarrollo de Software Seguro.

Backend en Python con FastAPI. Frontend previsto en Flutter Web. La integración con Microsoft Entra ID y Azure SQL está pendiente.

## Requisitos

- Python 3. Entorno local probado con Python 3.15.2.
- Git.
- Flutter SDK para quienes desarrollen el frontend; incluye Dart.

## Iniciar el backend en Windows

Desde la raíz del proyecto, ejecutar en PowerShell:

```powershell
cd backend
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn server:app --reload
```

Si el entorno virtual ya existe, omitir su creación.

Abrir http://127.0.0.1:8000. La respuesta esperada es:

```json
{ "message": "Servidor funcionando" }
```

La documentación automática de la API está en http://127.0.0.1:8000/docs.

Para detener el servidor, presionar `Ctrl+C`.

## Estructura inicial

- `backend/server.py`: servidor básico.
- `backend/routes/`: rutas de la API.
- `backend/models/`: modelos de datos.
- `backend/services/`: lógica del negocio e integración de identidad.
- `backend/database/`: conexión y acceso a la base de datos.
- `frontend/`: espacio reservado para el equipo de Flutter.

Los archivos de las carpetas del backend están vacíos para iniciar el desarrollo.

## Trabajo con Git

Trabajar en ramas por funcionalidad e integrar los cambios a `main` mediante pull requests.

No subir `.venv`, archivos `.env`, contraseñas ni tokens. Utilizar exclusivamente datos ficticios.
