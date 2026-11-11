# Validación del paquete de entrega

Fecha: 11 de noviembre de 2026. Base recibida: e29af0fb321c769e03e7fdba3ad6e44ee3ba9b0d.

## Resultado local final

Comando ejecutado desde backend:

```text
python -m pytest tests -q
82 passed, 4 skipped, 1 warning
```

La advertencia es StarletteDeprecationWarning por TestClient con httpx; no se ocultó ni se trató como resultado de seguridad. También se comprobó compilación de módulos Python y generación del contrato OpenAPI.

Entorno de verificación: Linux, Python 3.12.14. El equipo usa Windows/Python 3.15.2: se incluye ejecución de pytest en el aplicador y se conserva el workflow Windows existente para verificar ese entorno después del push.

| Dependencia comprobada | Versión |
|---|---|
| FastAPI | 0.162.2 |
| Starlette | 1.10.0 |
| Pydantic | 2.14.3 |
| PyJWT | 2.15.1 |
| cryptography | 50.0.2 |
| pyodbc | 5.5.0 |
| azure-identity | 1.27.0 |
| pytest | 9.2.0 |
| httpx | 0.28.1 |
| anyio | 4.16.0 |

## Cobertura

| Grupo | Casos | Método |
|---|---:|---|
| Solicitudes sin sesión | 6 | TestClient, protección real de las rutas |
| Validación de pacientes | 8 | Identidad simulada; SQL prohibido |
| Rechazo por rol | 10 | Identidad simulada; SQL/auditoría aislados |
| JWT y estado local | 16 | Firmas RSA reales de prueba; JWKS local y estado aislado |
| Cierres de entrega | 42 | Correcciones, permisos, revisión, commit/auditoría, identidad activa, directorio, CORS, errores, límites, logs y Unicode |
| Integración Azure | 4 omitidos | Requieren activar RUN_AZURE_INTEGRATION y el laboratorio real |

Los dobles de SQL comprueban decisiones, orden de llamadas, parámetros y que no se haga commit si falla auditoría; no prueban el motor SQL Server, los permisos reales del tenant ni los bloqueos concurrentes. Las cuatro pruebas de Azure habían pasado sobre el backend anterior en la sesión de Dany; no se afirman reejecutadas sobre este paquete.

## Aplicador

Se probó en un repositorio temporal: crea la rama, conserva .env y frontend/workflow, respalda el requirements-dev pendiente y aplica archivos. Otro intento con cambios adicionales sin guardar se detiene. No ejecuta SQL, commit, merge ni push.

## Comprobaciones pendientes antes de declarar instalada esta versión

1. Ejecutar 007 en Azure y validar sus permisos con la identidad de runtime.
2. Correr pytest en Windows/Python 3.15 y observar el workflow después del push.
3. Completar docs/ACEPTACION_BACKEND.md: login real, directorio, corrección/historial, baja/reactivación y retiro/restauración de asignación.
4. Integración real de Flutter y pruebas de simultaneidad contra SQL Server.
5. Evaluación SAST/SCA/DAST/pentesting y documentación por el integrante responsable.

No se accedió al tenant, no se modificaron datos remotos, no se ejecutaron escáneres ni se declara resuelta una evaluación que no se realizó. Se conserva el alcance local académico, con datos ficticios.
