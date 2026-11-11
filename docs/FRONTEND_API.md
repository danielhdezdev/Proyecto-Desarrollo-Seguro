# Contrato para el integrante de Flutter

## Arranque

API: http://localhost:8000. Flutter Web: usar puerto fijo 3000 (`flutter run -d chrome --web-port 3000`). Entra debe tener exactamente la redirección `http://localhost:3000/` registrada como SPA. Si el paquete OIDC elegido requiere otra ruta, acordarla y registrarla antes de usarla; no improvisar redirects en el backend.

Tenant `2b50cacc-7274-4976-b71f-5df60e0fdfe3`, client ID público de Flutter `75f0131f-4e76-4bd7-bcd6-18d0e0f65473`. Authority tenant-specific: `https://login.microsoftonline.com/2b50cacc-7274-4976-b71f-5df60e0fdfe3/v2.0`. Solicitar `openid`, `profile` y `api://46ba60f3-2a24-44b9-84ec-9b0fc37610a1/access_as_user`. Usar Authorization Code + PKCE mediante una librería OIDC compatible con navegador. No introducir client secret ni contraseñas en Flutter.

Cada llamada a la API lleva `Authorization: Bearer <access_token>` para esta API; no usar el ID token ni un token de Microsoft Graph. Al iniciar sesión llamar GET /auth/me: registra el estado local y devuelve object_id, tenant_id y roles. La interfaz adapta sus vistas a roles; la autorización efectiva la decide el servidor.

La conexión a SQL sólo la realiza el backend. Nunca incluir una conexión SQL en Flutter. Para la integración conjunta se recomienda que Dany ejecute FastAPI y Flutter en su laptop; cada desarrollador que ejecute su propio backend necesita su cuenta SQL limitada e IP autorizada.

## Flujo de pantallas

1. Login, GET /auth/me y navegación por rol.
2. Recepción: pacientes (POST/GET/PATCH), directorio GET /directory/doctors y citas (POST/GET/cancel).
3. Admin: GET /admin/users para estado local; asignación por UUID de paciente y doctor del directorio; DELETE de asignación para retirar acceso. Admin sólo gestiona relaciones y estado, no recibe notas clínicas ni listado clínico de pacientes. El UUID del paciente puede recibirse del flujo de recepción.
4. Médico: GET /patients devuelve sus asignados. Seleccionar paciente, GET/POST /patients/{id}/notes y GET /appointments para su agenda. Reservar una cita no crea una asignación.
5. Historial: GET /patients/{patient_id}/notes/{note_id}/corrections. Mostrar original (`content`), texto vigente (`effective_content`) y versiones. Crear corrección como autor con content, reason y expected_revision. Ante 409 releer antes de permitir una nueva decisión; no sobrescribir automáticamente.
6. Auditor: GET /audit/events. Son metadatos; no hay contenido de notas.

## Comportamiento HTTP

- 401: renovar token mediante la librería; si no es posible, volver a login. No reintentar indefinidamente.
- 403: mostrar falta de permiso/baja; no seguir descargando contenido protegido. Una identidad reactivada necesita token nuevo.
- 404 en clínica: mensaje genérico, sin diferenciar paciente inexistente y no asignado.
- 409: horario ocupado, asignación duplicada, cita ya cancelada o revisión desactualizada, según detail.
- 422: errores detail con loc/type/msg; sin input completo. Asociar con el campo.
- 429: esperar Retry-After.
- 503: base pausada/reanudándose o servicio no disponible. No repetir POST automáticamente si el resultado anterior es incierto.

Los GET listados devuelven arrays, no un objeto paginado. `limit` 1–100, `offset` >=0. Cargar otra página cuando corresponda; no asumir que la primera página contiene todos los registros. Fechas de respuesta UTC con Z: convertir para visualización local. Los formularios de citas envían ISO8601 con zona y segundos completos.

Guardar tokens en memoria cuando la librería lo permita, limpiar vistas y datos sensibles al salir/cambiar de usuario, evitar imprimir tokens o notas en la consola. Renderizar texto de notas como texto, no como HTML. Desactivar el botón de envío mientras la petición esté pendiente: el MVP no incorpora claves de idempotencia para altas.

## Configuración de CORS

Se permiten http://localhost:3000 y http://127.0.0.1:3000 por defecto. La redirección OIDC registrada sigue siendo localhost. Un nuevo origen requiere modificar CORS_ORIGINS y el redirect de Entra en coordinación con Dany. El navegador hace preflight automáticamente. No enviar cookies (`credentials: include`); el mecanismo es Bearer.

Contrato generado por el código: http://localhost:8000/openapi.json. No desarrollar tomando los UUID de Example Value de Swagger; usar Server response / Response body.
