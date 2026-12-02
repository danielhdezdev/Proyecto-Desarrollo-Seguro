# Expedientes clínicos

Proyecto académico de Desarrollo de Software Seguro.

Backend en Python con FastAPI. Frontend en Flutter Web. La integración con Microsoft Entra ID y Azure SQL está en el backend; el cliente OIDC del navegador sigue en una rama posterior.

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

## Iniciar el frontend en Windows

En otra terminal, desde la raíz del proyecto:

```powershell
cd frontend
flutter pub get
flutter run -d chrome --web-port 3000
```

Abrir http://localhost:3000. Ese origen es el redirect registrado y el que permite CORS. El inicio de sesión todavía no está en esta rama.

Si Chrome no está instalado, el mismo puerto sirve en Edge:

```powershell
flutter run -d edge --web-port 3000
```

## Estructura inicial

- `backend/server.py`: servidor básico.
- `backend/routes/`: rutas de la API.
- `backend/models/`: modelos de datos.
- `backend/services/`: lógica del negocio e integración de identidad.
- `backend/database/`: conexión y acceso a la base de datos.
- `frontend/`: aplicación Flutter Web.

## Trabajo con Git

Trabajar en ramas por funcionalidad e integrar los cambios a `main` mediante pull requests.

Antes de realizar el primer commit, instalar y activar el hook obligatorio de pre-commit:

```powershell
py -m pip install pre-commit
py -m pre_commit install
```

El hook debe ejecutarse en todos los commits y valida secretos con TruffleHog, además de auditar dependencias según los archivos modificados. No omitir la validación con `git commit --no-verify`.

Para ejecutar las validaciones manualmente sobre todos los archivos:

```powershell
py -m pre_commit run --all-files
```

No subir `.venv`, archivos `.env`, contraseñas ni tokens. Utilizar exclusivamente datos ficticios.
