# Guía de presentación: sistema de expedientes clínicos

> Resumen preparado a partir del código y la documentación del repositorio. Describe un prototipo académico para trabajar exclusivamente con datos ficticios; no es una certificación de seguridad ni una autorización para usar datos reales.

## 1. Resumen ejecutivo

El proyecto implementa una aplicación web para administrar expedientes clínicos con separación de responsabilidades por rol. La solución combina:

- **Frontend SPA:** Flutter Web y Dart.
- **API:** Python con FastAPI.
- **Identidad y roles:** Microsoft Entra ID; la API valida tokens JWT y traduce grupos autorizados a roles.
- **Persistencia:** Azure SQL Database, accedida únicamente desde el backend.
- **Seguridad:** autorización por rol y por asignación médico-paciente, auditoría, validación de entradas, límites HTTP y pruebas automatizadas.

La aplicación cubre pacientes, asignaciones, citas, notas clínicas, correcciones versionadas, estado local de identidades y eventos de auditoría. El navegador no se conecta directamente a SQL. La autorización importante siempre se vuelve a aplicar en el backend: ocultar una opción en la interfaz no concede ni revoca permisos.

## 2. Cómo explicar la arquitectura

```text
Usuario
  ├─ Navegador: Flutter Web (localhost:3000)
  ├─ Microsoft Entra ID: inicio de sesión OIDC
  └─ API FastAPI (localhost:8000)
       ├─ valida el access token y el rol
       ├─ comprueba asignaciones/estado local
       ├─ aplica reglas de negocio y audita
       └─ Azure SQL Database (conexión TLS)
```

### Componentes y límites

1. **Flutter Web** se ejecuta en el navegador; se considera un cliente no confiable. Presenta las funciones correspondientes a los roles, maneja sesión y llama a la API.
2. **Microsoft Entra ID** autentica al usuario y emite tokens. La aplicación no recibe ni administra contraseñas.
3. **FastAPI** es el punto de cumplimiento de las reglas. Verifica criptográficamente el token, determina roles, valida las solicitudes y consulta la base.
4. **Azure SQL** conserva los datos y la auditoría. Solo el backend realiza conexiones SQL.
5. **Azure CLI** proporciona la identidad de desarrollo usada por el backend para obtener un token de acceso a Azure SQL. No es la cuenta clínica del usuario que inició sesión en la web.

La documentación del DFD también define un proxy local TLS opcional (P4), pero **no está implementado**. En la configuración local actual, navegador y API usan HTTP en `localhost`; la conexión a Azure SQL sí exige cifrado TLS.

## 3. Funciones por rol

| Rol | Funciones | Límites deliberados |
|---|---|---|
| **Recepción (`recepcion`)** | Alta/consulta/actualización de datos generales de pacientes; consulta de médicos; creación, consulta y cancelación de citas. | No puede leer ni crear notas clínicas. |
| **Médico (`medico`)** | Consulta de sus pacientes asignados; lectura y creación de notas; consulta de agenda propia; lectura de historial de correcciones y corrección de sus propias notas. | No ve pacientes no asignados. No puede corregir una nota cuyo autor original sea otro médico. |
| **Administración de aplicación (`admin_app`)** | Asigna o retira relaciones médico-paciente; consulta el estado local de identidades y puede activar/desactivar a otros usuarios. | No recibe acceso a expedientes ni notas por ser administrador. No puede deshabilitarse a sí mismo. |
| **Auditor (`auditor`)** | Consulta eventos y metadatos de auditoría mediante la API. | No obtiene contenido de notas. La pantalla de auditoría en Flutter está anunciada en la navegación, pero su vista todavía no está implementada. |

Si una cuenta pertenece a varios grupos autorizados, sus permisos se combinan. Para demostrar separación de funciones, conviene iniciar sesión con una cuenta de prueba distinta por rol.

## 4. Flujos funcionales que conviene demostrar

1. **Inicio de sesión:** Flutter inicia Authorization Code + PKCE, restaura la sesión cuando es posible y consulta `GET /auth/me`. La API devuelve el identificador de Entra y los roles.
2. **Recepción:** registra o actualiza un paciente y reserva una cita con un médico reconocido por el directorio.
3. **Administración:** asigna un paciente a un médico. La asignación es lo que habilita el acceso clínico; una cita por sí sola **no** lo habilita.
4. **Médico:** consulta la lista de asignados, abre un expediente y crea/consulta notas. La API verifica la asignación vigente en cada operación.
5. **Corrección clínica:** la nota original no se sobrescribe. El autor agrega una corrección con motivo y `expected_revision`; la nueva versión queda en el historial. Si otra corrección ya avanzó la revisión, la API responde `409` para que el cliente relea y decida.
6. **Auditoría:** las consultas y mutaciones generan metadatos auditables; el evento no contiene el texto clínico ni el motivo de la corrección.
7. **Baja de aplicación:** Administración puede desactivar localmente una identidad. El bloqueo se aplica aunque el JWT todavía no haya expirado. Al reactivarla, un token anterior al momento de reactivación sigue sin ser aceptado: el usuario debe obtener uno nuevo.

## 5. Datos y modelo relacional

Las migraciones describen estas entidades principales:

- `patients`: datos generales del paciente.
- `patient_doctor_assignments`: relación paciente-médico; su clave primaria compuesta evita duplicar la asignación.
- `clinical_notes`: nota original, autor y fecha.
- `clinical_note_corrections`: versiones posteriores, autor, motivo y número de revisión; cada revisión es única por nota.
- `appointments`: paciente, médico, inicio/fin, estado y creador.
- `app_users`: estado local (`is_active`), indicador de médico y fecha a partir de la cual aceptar tokens.
- `audit_events`: actor, acción, recurso, resultado, fecha e identificador relacionado.

Los identificadores de usuario y médico corresponden a Object ID de Entra. No todas las relaciones tienen una FK SQL: por ejemplo, no se declara FK desde el directorio local a Entra ni desde los eventos de auditoría a cada tabla de negocio. La base incluye restricciones e índices para validaciones y consultas habituales.

### Particularidades de integridad

- **Notas append-only:** el original se conserva. Las correcciones son registros separados; el rol de ejecución de SQL tiene `DENY UPDATE, DELETE` sobre notas, correcciones y eventos de auditoría.
- **Corrección optimista:** `expected_revision` y restricciones únicas por `(note_id, revision_number)` evitan aceptar revisiones obsoletas o duplicadas.
- **Citas:** se convierten a UTC, se guardan en `DATETIME2` y se comprueba solapamiento por médico con bloqueos SQL. Cancelar cambia el estado y libera el horario sin borrar el registro.
- **Asignaciones:** retirar una asignación revoca acceso futuro del médico, pero no borra notas.
- **Sin idempotencia de escrituras:** el MVP no tiene claves de idempotencia. La UI desactiva el botón durante el envío y el cliente no reintenta automáticamente un POST cuyo resultado sea incierto.

## 6. Autenticación, autorización y controles de seguridad

### Identidad

- Flutter usa una librería OIDC para navegador y el flujo **Authorization Code + PKCE**, sin client secret.
- La API acepta un **access token destinado a esta API** en `Authorization: Bearer`. No acepta el ID token ni un token de Microsoft Graph como sustituto.
- La validación incluye firma RS256 mediante JWKS y comprobaciones de emisor, audiencia, tenant, cliente autorizado, versión, tiempos, scope y grupos.
- Si Entra indica que los grupos están sobrecargados/incompletos, la API rechaza la solicitud en vez de autorizar con una lista parcial.
- El rol `medico` y el directorio de médicos se derivan de una identidad/token verificados, no de un campo enviado por el cliente.
- La conexión SQL usa `AzureCliCredential` y token de Entra para Azure SQL, TLS y validación del certificado; no se guarda una contraseña SQL en Flutter.

### Autorización y privacidad

- Se comprueban tanto el rol como la relación médico-paciente en el servidor.
- Para rutas clínicas se devuelve un `404` genérico cuando el paciente no está disponible para ese médico, reduciendo la revelación de si existe o no.
- Administración de la aplicación no equivale a acceso clínico.
- Los errores no deben reflejar notas, tokens, contraseñas ni detalles internos de SQL.
- El cliente representa las notas como texto, maneja las respuestas HTTP y evita reintentos indefinidos. Un `401` puede provocar una renovación única; un `403` indica que no debe continuarse con el contenido protegido.

### Protección HTTP y auditoría

- CORS limitado a los orígenes locales configurados; Bearer token y sin cookies de sesión.
- Límite local de **120 solicitudes por IP/minuto** y tamaño máximo de cuerpo de **64 KiB**.
- Encabezados `Cache-Control: no-store`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer` y `X-Request-ID`.
- Los parámetros de query se eliminan de los access logs para reducir el riesgo de registrar códigos de callback OIDC.
- Las operaciones exitosas y su evento de auditoría se confirman en la misma transacción SQL.
- El middleware registra rechazos/errores de rutas conocidas con metadatos. No registra cuerpos, tokens ni contenido de notas.
- Si SQL no está disponible, algunas operaciones de auditoría no pueden persistirse; el fallback es un mensaje mínimo de consola, no una cola durable.

## 7. Tecnologías y dependencias

| Área | Tecnología |
|---|---|
| Frontend | Flutter Web, Dart (SDK declarado `^3.13.5`), Material 3 |
| HTTP/OIDC | `http`, `oidc`, `oidc_web_core`; Authorization Code + PKCE |
| Backend | Python, FastAPI, Uvicorn, Pydantic |
| JWT/secretos de configuración | PyJWT, `python-dotenv` |
| Base de datos | Azure SQL, SQL Server, Microsoft ODBC Driver 18, `pyodbc` |
| Acceso a Azure | `azure-identity` / Azure CLI Credential |
| Pruebas API | `pytest`, `httpx`, `TestClient` |
| Pruebas UI | `flutter_test` |
| Contrato API | OpenAPI generado/servido por FastAPI (`/openapi.json`, `/docs`) |
| Migraciones | Scripts SQL versionados `001`–`007` |

Versiones fijadas en `backend/requirements.txt`: FastAPI 0.162.2, Uvicorn 0.54.0, PyJWT 2.15.1, python-dotenv 1.2.4, pyodbc 5.5.0 y azure-identity 1.27.0. Las herramientas de prueba del backend se declaran aparte en `requirements-dev.txt`.

## 8. API disponible

| Grupo | Rutas principales |
|---|---|
| Estado e identidad | `GET /`, `GET /auth/me`, `GET /auth/medico` |
| Pacientes | `POST /patients`, `GET /patients`, `GET /patients/{id}`, `PATCH /patients/{id}` |
| Directorio | `GET /directory/doctors` |
| Asignaciones | `POST /patients/{id}/assignments`, `DELETE /patients/{id}/assignments/{doctor_id}` |
| Notas | `POST /patients/{id}/notes`, `GET /patients/{id}/notes` |
| Correcciones | `POST /patients/{id}/notes/{note_id}/corrections`, `GET` a la misma ruta |
| Citas | `POST /appointments`, `GET /appointments`, `POST /appointments/{id}/cancel` |
| Administración | `GET /admin/users`, `PATCH /admin/users/{object_id}` |
| Auditoría | `GET /audit/events` |

Las listas utilizan `limit` de 1 a 100 y `offset` desde 0; por defecto la API no entrega más de 20 elementos. Las respuestas son arrays, no objetos paginados. El cliente debe cargar páginas adicionales. Las fechas de respuesta se representan en UTC con `Z`; el frontend las presenta en hora local y debe enviar fechas de cita con zona.

Estados a reconocer: `401` token ausente/inválido/vencido; `403` rol/estado insuficiente; `404` recurso no disponible; `409` conflicto o revisión desactualizada; `413` cuerpo grande; `422` validación; `429` límite excedido (incluye `Retry-After`); `503` SQL/identidad temporalmente no disponible.

## 9. Pruebas y estado verificable

El informe [TEST_RESULTS.md](TEST_RESULTS.md) registra una ejecución local del backend con **82 passed, 4 skipped y 1 warning**. Las pruebas cubren autenticación/JWT, roles, validación, baja local, asignaciones, correcciones, auditoría, CORS, límites HTTP, errores y encabezados. Se reporta también compilación de módulos Python y generación de OpenAPI.

Los cuatro casos omitidos son integración con Azure, que requiere habilitación explícita y un laboratorio preparado. Los dobles de SQL prueban decisiones, parámetros y transacciones, pero no sustituyen pruebas sobre SQL Server real, permisos del tenant ni concurrencia. Hay pruebas Flutter para comportamiento del cliente HTTP, pantallas y roles; el informe consultado no certifica una ejecución actual de `flutter test`.

**No presentar como verificados** el despliegue actual de Azure, la migración remota 007, las pruebas de aceptación remotas, la concurrencia real, ni los análisis SAST/SCA/DAST o pentesting. La documentación los identifica como comprobaciones pendientes.

## 10. Cómo ejecutar una demostración local

Usar Windows PowerShell, datos ficticios y la configuración interna ya autorizada. No copiar `.env`, tokens ni contraseñas a una presentación.

### Backend (terminal 1)

```powershell
cd backend
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
.\.venv\Scripts\python.exe -m uvicorn server:app --reload --host 127.0.0.1 --port 8000 --no-access-log
```

El acceso a Azure SQL requiere Azure CLI autenticada, ODBC Driver 18, `.env` local configurado y la IP autorizada en el firewall. Abrir `http://127.0.0.1:8000/docs` para inspeccionar el contrato.

### Frontend (terminal 2)

```powershell
cd frontend
flutter pub get
flutter run -d chrome --web-port 3000
```

Abrir `http://localhost:3000`. El redirect SPA debe coincidir exactamente con el registrado en Entra. También se documenta Edge como alternativa.

### Recorrido sugerido

1. Mostrar el login y explicar PKCE; iniciar con una cuenta de rol preparada.
2. Mostrar cómo cambia la navegación por rol y aclarar que la API revalida cada permiso.
3. Con recepción, mostrar paciente y cita; con administración, la asignación.
4. Con médico asignado, mostrar expediente y nota; crear una corrección y observar que el original permanece.
5. Explicar el `409` ante revisión vieja y cómo la auditoría conserva metadatos sin texto clínico.
6. Cerrar aclarando las pantallas aún incompletas y las pruebas remotas pendientes.

No ejecutar demostraciones que alteren datos compartidos sin autorización. Si se prueba una baja o se retira una asignación, restaurar el estado de prueba al terminar.

## 11. Peculiaridades y límites que deben quedar claros

- **Prototipo académico/local:** no está preparado ni aprobado para expedientes reales o producción.
- **HTTP entre navegador y API:** CORS y `localhost` no sustituyen TLS. El DFD propone un proxy TLS, pero aún no se añadió; no afirmar que el tramo web/API está cifrado.
- **Roles de Entra frente a estado local:** los roles proceden de claims de grupos del token. No hay consulta Microsoft Graph por solicitud; los cambios hechos solo en Entra pueden tardar hasta que venza el token. La baja local bloquea antes.
- **Auditoría no omnipotente:** depende de SQL para persistencia durable; una caída de SQL impide garantizar el registro persistente de todos los intentos.
- **Limitador no distribuido:** el rate limit reside en memoria por proceso y su documentación presupone un solo worker local. No sirve como control de producción escalable.
- **Citas:** se controla el empalme por médico; el MVP no impide que un paciente reserve con médicos distintos a la misma hora.
- **Sin sincronización de médicos en vivo:** el directorio refleja identidades que el backend ya registró al procesar un token válido; no es una lectura de Graph.
- **Flutter y documentación no están totalmente alineados:** el código actual incluye OIDC/PKCE, sesión, cliente API y pantallas para los flujos principales. Algunos documentos dicen que el cliente OIDC está por elegirse o que la integración está pendiente. La navegación del auditor está definida, pero su página no está conectada. Conviene actualizar esos documentos antes de una entrega formal.
- **Revisión de datos pendiente:** la migración `007_backend_handoff.sql` es aditiva y repetible; en la base existente la guía indica ejecutar solo 007. Para una BD limpia se ejecutan 001–007 en orden; 001–006 no se deben volver a aplicar a una BD ya inicializada.
- **No confundir evidencia local con remota:** los resultados registrados no acreditan que el tenant se haya modificado ni que Azure haya aceptado la migración de esta entrega.

## 12. Cierre y siguientes pasos

Antes de afirmar que la entrega está aceptada, completar y registrar:

1. Aplicación y validación de 007 en Azure SQL por el responsable autorizado.
2. Pruebas de aceptación real de roles, asignaciones, baja/reactivación, historial y citas.
3. Pruebas de concurrencia sobre SQL Server para citas y correcciones.
4. Ejecución en el entorno Windows/Python declarado por el equipo y validación de CI.
5. `flutter analyze` y `flutter test` sobre la versión final.
6. SAST, SCA, DAST autenticado y revisión de hallazgos por el responsable de seguridad.
7. Verificación de firewall, backups/recuperación y configuración antes de cualquier despliegue distinto del laboratorio.
8. Alinear README y documentos de integración con el frontend que realmente está en el repositorio.

## 13. Documentos de referencia

- [README del proyecto](../README.md): propósito y arranque general.
- [README del backend](../backend/README.md): configuración, autenticación, API, base de datos y operación.
- [Contrato frontend/API](FRONTEND_API.md): pantallas, formatos, errores y reglas de integración.
- [Plan de seguridad](PLAN_SEGURIDAD.md): alcance, pruebas y estrategia SAST/SCA/DAST.
- [Modelo de amenazas STRIDE](MODELADO_DE_AMENAZAS.md): activos, riesgos y límites.
- [DFD y límites de confianza](DIAGRAMA_DE_FLUJO_DE_DATOS.md): componentes, flujos y diseño de TLS.
- [Entrega de datos y base de datos](ENTREGA_DATOS_BD.md): ERD, diccionario y migraciones.
- [Aceptación del backend](ACEPTACION_BACKEND.md): lista de comprobaciones remotas pendientes.
- [Resultados de pruebas](TEST_RESULTS.md): evidencia local y límites de la validación.
