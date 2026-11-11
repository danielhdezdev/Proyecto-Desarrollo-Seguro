# Backend de expedientes clínicos

FastAPI + Microsoft Entra ID + Azure SQL. Destinado al laboratorio académico y a datos ficticios. El frontend Flutter pertenece a otro frente del equipo. Este directorio conserva los endpoints existentes y agrega directorio de médicos, bajas locales y correcciones de notas con historial.

## Instalación de esta entrega sobre el laboratorio de Dany

1. Detener Uvicorn con Ctrl+C.
2. Aplicar el paquete desde la raíz Git siguiendo `../ENTREGA_BACKEND.md`. El aplicador conserva `.env`, `.venv`, frontend y workflows existentes. Su copia de `requirements-dev.txt` contiene pytest y httpx; las herramientas SAST/SCA se dejan al responsable de seguridad.
3. En Azure > SQL databases > clinica-db > Query editor, entrar con la cuenta administradora y ejecutar **únicamente `database/007_backend_handoff.sql`**. Es aditiva y repetible; no reiniciar 001–006. No usar backend.dev para DDL.
4. Mantener Azure CLI conectado a backend.dev. Arrancar FastAPI y autorizar primero a medico.prueba; ejecutar GET /auth/me para registrar su identidad verificada. Luego repetir con admin.prueba, recepción y auditor. Los usuarios aparecen al hacer su primera solicitud autenticada después de la migración.
5. Ejecutar la comprobación de aceptación en `../docs/ACEPTACION_BACKEND.md`, hacer commit y push de la rama de entrega, e integrar en main cuando las comprobaciones de Azure pasen.

**Importante:** los tokens válidos ya no bastan si la identidad local está deshabilitada. Si la tabla de identidades no existe o SQL no está disponible, la autenticación falla con 503; no hay modo de acceso que omita esta comprobación.

## Preparar un equipo nuevo (Windows PowerShell)

Desde `backend`:

```powershell
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
Copy-Item .env.example .env
```

Completar `.env` por un canal interno. Los IDs y URI de aplicación no son contraseñas; la contraseña de backend.dev, tokens y secretos no se incluyen en Git. Para arrancar sólo el API basta instalar `requirements.txt`; `requirements-dev.txt` añade las pruebas.

Instalar Azure CLI y Microsoft ODBC Driver 18 x64. Reiniciar la terminal después de instalar Azure CLI. La IP pública de cada equipo que conecte a SQL debe estar permitida en el firewall del servidor; no habilitar acceso global. Crear una identidad individual de desarrollo con los permisos SQL del rol `clinic_backend` para cada desarrollador, sin repartir la contraseña de backend.dev.

```powershell
az login --tenant 2b50cacc-7274-4976-b71f-5df60e0fdfe3 --allow-no-subscriptions
.\.venv\Scripts\python.exe -m database.connection
.\.venv\Scripts\python.exe -m uvicorn server:app --reload --host 127.0.0.1 --port 8000 --no-access-log
```

Elegir la cuenta de desarrollo SQL (actualmente backend.dev), no la de médico/recepción. La cuenta SQL tiene permisos técnicos; el rol del usuario de la app se obtiene de su access token y se comprueba en FastAPI. Swagger está en http://localhost:8000/docs. Al usar un cliente web, el hostname de callback debe ser localhost, no 127.0.0.1.

El log de acceso de Uvicorn se desactiva con el comando documentado; adicionalmente se elimina la query string del callback si se habilita. No capturar el bloque Curl con el token en los reportes.

## Entra y permisos

- Tenant: `2b50cacc-7274-4976-b71f-5df60e0fdfe3`.
- API client ID: `46ba60f3-2a24-44b9-84ec-9b0fc37610a1`.
- Cliente SPA: `75f0131f-4e76-4bd7-bcd6-18d0e0f65473`.
- Scope: `api://46ba60f3-2a24-44b9-84ec-9b0fc37610a1/access_as_user`.
- Authorization Code + PKCE; API single tenant; access tokens v2; grupos de seguridad por Object ID. Sin client secret en Flutter/Swagger.
- Redirecciones registradas: `http://localhost:8000/docs/oauth2-redirect` y `http://localhost:3000/`.

| Grupo | Rol API | Permiso |
|---|---|---|
| Clinica-Recepcion | recepcion | Pacientes generales, agenda, cancelación y directorio médico |
| Clinica-Medicos | medico | Agenda propia; pacientes y notas de asignaciones vigentes |
| Clinica-AdminApp | admin_app | Asignar/retirar médicos y activar/desactivar identidades locales |
| Clinica-Auditores | auditor | Eventos de auditoría; sin acceso a notas |

Si una cuenta está en varios grupos, reúne sus permisos. Usar cuentas de prueba separadas para comprobar separación de funciones. Un administrador con sólo admin_app no recibe acceso clínico. La API valida firma RS256, issuer, audience, tid, azp, versión, tiempos, scope y grupos; rechaza overage en vez de interpretar una lista incompleta.

### Identidad activa y directorio médico

Después de validar el token, el API registra/actualiza la identidad local. `is_doctor` sólo se obtiene del rol medico verificado, nunca de JSON administrativo. Recepción/admin consultan `/directory/doctors`; los destinatarios de asignaciones y citas deben estar activos en ese directorio.

`PATCH /admin/users/{object_id}` con `{"is_active":false}` bloquea solicitudes posteriores aunque el JWT no haya vencido. No interrumpe una operación que ya pasó su comprobación y está en curso. No se permite modificar el propio estado administrativo. Al habilitar de nuevo se actualiza el corte temporal: hay que obtener un token emitido después de ese instante; un token antiguo sigue rechazado.

Esta baja es de **la aplicación**, no deshabilita la cuenta de Microsoft. Sin permisos Graph no se consulta Entra en vivo por cada solicitud: cambios de grupo/baja sólo en Entra pueden conservarse en un access token hasta su vencimiento. Para retiro inmediato del laboratorio, deshabilitar primero en `/admin/users/{id}` y después gestionar Entra. El directorio refleja el último token verificado; no es una sincronización Graph. Esta política y su límite son parte de la entrega.

## API disponible

| Método y ruta | Rol/regla |
|---|---|
| GET / | Público, estado básico |
| GET /auth/me | Identidad válida y activa |
| GET /auth/medico | Médico, comprobación técnica |
| POST /patients | Recepción |
| GET /patients | Recepción: todos; médico: asignados |
| GET /patients/{id} | Misma restricción por paciente |
| PATCH /patients/{id} | Recepción: campos generales permitidos |
| POST /patients/{id}/assignments | Admin; médico activo reconocido |
| DELETE /patients/{id}/assignments/{doctor_id} | Admin; revoca relación sin borrar notas |
| POST /patients/{id}/notes | Médico asignado |
| GET /patients/{id}/notes | Médico asignado |
| POST /patients/{id}/notes/{note_id}/corrections | Médico asignado y autor original |
| GET /patients/{id}/notes/{note_id}/corrections | Médico asignado, cualquier autor |
| POST /appointments | Recepción; valida doctor y conflictos |
| GET /appointments | Recepción: todas; médico: propias |
| POST /appointments/{id}/cancel | Recepción; conserva registro |
| GET /audit/events | Auditor |
| GET /directory/doctors | Recepción o admin |
| GET /admin/users | Admin |
| PATCH /admin/users/{id} | Admin, excepto sobre sí mismo |

Las listas usan `limit` (1–100, por defecto 20) y `offset` (>=0). La descripción exacta de entrada/salida está en `/openapi.json` y `/docs`.

Códigos: 201 creación; 200 consulta/cambio; 401 autenticación; 403 rol o estado insuficiente; 404 recurso inexistente o clínico no autorizado; 409 conflicto; 413 cuerpo >64 KiB; 422 validación; 429 límite de solicitudes; 503 servicio de identidad/datos temporalmente no disponible. Los errores no incluyen notas, input completo ni mensajes SQL internos. `X-Request-ID` permite correlacionar fallas.

## Notas y correcciones

La nota original permanece inmutable. Una corrección contiene el texto completo vigente y un motivo; no reemplaza el original. Sólo el autor original con asignación actual puede corregirla. Otros médicos asignados pueden consultar original e historial. No hay borrado/edición ordinaria de notas, correcciones ni eventos mediante el rol SQL del backend.

```json
{
  "content": "Texto completo corregido, ficticio",
  "reason": "Aclaración del registro",
  "expected_revision": 0
}
```

`expected_revision` empieza en 0 y debe coincidir con la revisión vigente. Dos cambios sobre la misma revisión no se aceptan ambos: el segundo recibe 409. El cliente relee y decide. GET de notas conserva `content` original y añade `effective_content`, `revision_number` y `latest_correction_id`. Mostrar `effective_content` como versión vigente, ofreciendo el original y las correcciones en el historial.

## Citas

Se envían fechas con zona (`2026-11-12T10:00:00-06:00` es sólo ejemplo, elegir una fecha futura). La API convierte a UTC y SQL almacena UTC en DATETIME2. La respuesta incluye Z. Los horarios aceptan segundos completos. Una cita cancelada libera el horario sin borrar evidencia. Una cita no concede acceso al expediente. Se comprueba empalme del médico mediante bloqueos transaccionales; la contención puede devolver 503. No se reintentan automáticamente escrituras cuyo commit sea incierto. Este MVP no impide que un paciente reserve con médicos distintos en horas coincidentes.

## Auditoría y controles HTTP

Mutaciones y eventos success se confirman en la misma transacción. Consultas de pacientes, notas, citas, directorio y auditoría registran acceso. El middleware registra los rechazos/errores finales de las rutas conocidas, incluidos 401 y 422, con actor null si no hay identidad verificada; nunca toma el actor de un JWT sin validar. Si no puede guardar un rechazo, conserva el bloqueo y emite un mensaje mínimo en consola. La auditoría en SQL no se promete durante una caída del propio SQL; no hay cola persistente externa en este laboratorio.

`related_object_id` correlaciona médico destinatario en asignaciones o nota original en correcciones. No se guardan contenido clínico, reason, tokens o contraseñas en los eventos. Los registros viejos, incluido el evento con etiqueta incorrecta durante una prueba manual, permanecen como evidencia; no se reclasifican silenciosamente.

CORS sólo permite los orígenes configurados, con Authorization Bearer y sin cookies de sesión. Límite local de 120 solicitudes/IP/minuto, cuerpo máximo 64 KiB y no-store. El limitador es por proceso; ejecutar un solo worker en el laboratorio. No usar este despliegue local como producción: un despliegue público requiere HTTPS, identidad de workload para SQL y controles de acceso/red y limitación distribuida revisados.

## Pruebas

```powershell
.\.venv\Scripts\python.exe -m pytest tests -q
```

Sin Azure: conftest suministra IDs ficticios y aísla auditoría HTTP/rate limit. Los tests JWT verifican firma real con claves temporales, sustituyendo sólo JWKS y la consulta de estado local. Los tests de backend nuevos usan dobles SQL para validar decisiones y commit; no sustituyen probar T-SQL y concurrencia en Azure.

Integración existente con datos del laboratorio (sin levantar Uvicorn):

```powershell
$env:RUN_AZURE_INTEGRATION = "1"
.\.venv\Scripts\python.exe -m pytest tests/test_assignment_integration.py -v
Remove-Item Env:RUN_AZURE_INTEGRATION
```

Requiere Ana asignada al médico de prueba y Luis sin asignar. Mantener esa relación al terminar las pruebas. Las pruebas pueden insertar eventos de auditoría. No activar esta variable en el workflow sin preparar un entorno y credenciales adecuados.

## Crear una BD limpia y actualizar otra

Equipo de datos: en una BD limpia, ejecutar 001–006 y 007 en orden. El archivo 002 contiene el UPN actual del laboratorio: adaptarlo para otro tenant y ejecutar con una identidad administrativa Entra. Los permisos nuevos de 007 se conceden al rol existente clinic_backend. Las migraciones 001–006 no son repetibles; 007 sí lo es y se ejecuta sólo en la BD del proyecto. Para el laboratorio ya creado, aplicar exclusivamente 007. No ejecutar CREATE DATABASE ni cambiar SQL Free a pago por uso para esto.

## Reparto pendiente

Frontend: pantallas, cliente OIDC/PKCE, manejo de sesión y errores, integración real y pruebas de UI.
Datos: verificar 007 en Azure, reproducibilidad limpia, ERD/diccionario y recuperación.
Seguridad: SAST/SCA/DAST/pentesting, reportes y prueba de concurrencia; ampliar el workflow existente según rúbrica.
Dany: aplicar la entrega, completar la aceptación remota y atender correcciones que correspondan a su código. No es necesario implementar otro frontend ni un despliegue público para entregar este backend al equipo.

## Referencias técnicas

- FastAPI, CORS: https://fastapi.tiangolo.com/tutorial/cors/
- FastAPI, pruebas y overrides: https://fastapi.tiangolo.com/advanced/testing-dependencies/
- Microsoft, table hints y duración de HOLDLOCK/UPDLOCK: https://learn.microsoft.com/en-us/sql/t-sql/queries/hints-transact-sql-table
- PyJWT, firma, audience, issuer y claims requeridos: https://pyjwt.readthedocs.io/en/stable/usage.html

Estas referencias sustentan la implementación; las pruebas remotas y el alcance efectivamente evaluado se registran por separado.

Para regenerar el contrato desde backend con las variables de entorno configuradas:

```powershell
.\.venv\Scripts\python.exe -m scripts.export_openapi
```
