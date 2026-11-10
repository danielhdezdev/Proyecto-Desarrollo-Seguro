# Expedientes clínicos

Esqueleto inicial. Backend en Python con FastAPI. Frontend reservado para Flutter.

## Iniciar el backend en Windows

Instalar Python 3.12 y ejecutar desde la carpeta del proyecto:

```powershell
cd backend
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn server:app --reload
```

Abrir http://127.0.0.1:8000. Las carpetas `routes`, `models`, `services` y
`database` contienen archivos vacíos para empezar a trabajar.

El frontend lo inicia el equipo con Flutter SDK, que incluye Dart. Para subir el
proyecto a GitHub se necesita Git.
