# Aceptación de entrega en el tenant del laboratorio

Esta lista distingue código probado localmente y cambios que requieren el Azure SQL del equipo. El autor del paquete no tiene credenciales del tenant y no aplicó remotamente 007. Registrar el commit final, fecha y resultado real de cada caso; no marcar esta lista como ejecutada por recibir el paquete.

## Preparación

- Detener el servidor anterior. Aplicar archivos en feature/backend-handoff y conservar .env.
- Ejecutar database/007_backend_handoff.sql como administrador Entra en clinica-db. Ejecutarlo otra vez debe conservar datos y terminar correctamente.
- En una terminal reiniciada, `az` debe funcionar y la sesión CLI debe ser la identidad SQL limitada; la sesión de Swagger es independiente.
- Arrancar FastAPI con el comando del README. Verificar que todas las rutas nuevas aparezcan en /docs.
- Médico de prueba: entrar y ejecutar GET /auth/me (200) antes de usar el directorio. El admin, recepción y auditor se registran de igual forma.

## Datos existentes

| Dato | Object ID / UUID |
|---|---|
| Ana (asignada) | bbde11a6-9cf9-4717-b732-38dc78e2670a |
| Luis (sin asignar) | 9adcc945-3fdc-4d63-8b35-7526252ba2a1 |
| medico.prueba | cc8d7814-1d44-4b8c-af17-96306a05a60d |
| admin.prueba | 82ab198e-c688-4657-95ac-ae970e85d67b |
| Recepción | f40a0814-7706-4c9b-9dfb-bfdd0c7daeec |
| Nota original ficticia de Ana | 7edfb3ae-010a-4ac6-94f6-3141740ca8a3 |

## Casos remotos mínimos

1. Médico GET /auth/me → 200; recepción GET /directory/doctors → 200 e incluye al médico. Un UUID nunca autenticado no puede recibir una cita/asignación (404).
2. Médico GET /patients → incluye Ana, excluye Luis. GET Luis y notas de Luis → 404. Recepción GET notas de Ana → 403.
3. Médico GET notas de Ana → conserva originales y muestra revisión 0 salvo correcciones nuevas. Corregir la nota original con content ficticio, reason y expected_revision vigente → 201. Repetir con expected_revision viejo → 409.
4. GET historial → conserva motivo, texto, autor, versión y fecha; GET notas → `content` original intacto y `effective_content` nuevo. Probar con otro médico asignado: puede leer, no corregir la nota ajena (403).
5. Admin GET /admin/users, elegir un usuario de prueba distinto al propio. PATCH {"is_active":false} → 200. Con el token anterior del usuario deshabilitado, GET /auth/me → 403. Admin no puede deshabilitarse a sí mismo (409).
6. Admin PATCH del usuario a true. El token antiguo sigue 403; salir/obtener token nuevo y repetir → 200. No dejar deshabilitadas cuentas del equipo al terminar.
7. Admin DELETE /patients/{Ana}/assignments/{medico} → 200. Médico GET Ana y sus notas → 404. Reasignar como admin al médico reconocido, comprobar 201 y restaurar la relación para las pruebas de integración.
8. Recepción crear una cita futura para médico reconocido → 201. Repetir horario → 409. Cancelar → 200, repetir cancelación → 409. Reservar ese horario otra vez → 201. Cambiar la fecha del ejemplo si ya quedó en el pasado.
9. Auditor GET /audit/events → 200: eventos success de consultas y mutaciones, denied por roles/asignación/baja y error de validación/conflicto. No debe haber contenido de notas/reasons/tokens. Probar 401 sin token y confirmar actor null.
10. Flutter en puerto 3000: preflight y GET con Bearer funcionan. Origen no permitido no recibe permiso CORS. No hay error 500 por caracteres del formulario; las respuestas fallidas no reflejan el texto completo.

## Pruebas locales y CI

`python -m pytest tests -q` debe pasar las pruebas locales y saltar las cuatro de Azure. El workflow ya existente del repositorio no se reemplaza; ejecutará el conjunto nuevo al hacer push. Los tests se ejecutaron en el entorno del autor con Python 3.12 y las dependencias indicadas en el informe; falta confirmar el entorno Windows/Python 3.15 del equipo tras aplicar.

## Verificación que queda al frente de seguridad/datos

- Dos solicitudes simultáneas al mismo médico/intervalo: sólo una cita scheduled; la otra debe fallar con conflicto o indisponibilidad temporal. No anunciar verificada esta propiedad sólo por tener bloqueos SQL.
- Dos correcciones simultáneas con el mismo expected_revision: una sola nueva revisión. Verificar que fallos de auditoría reviertan cambios en SQL real.
- Reproducir en una base vacía, verificar DENY UPDATE/DELETE en notas, correcciones y eventos con la identidad de runtime.
- SAST/SCA/DAST autenticado/pentesting, distinguir falsos positivos y documentar antes/después. No escanear Microsoft ni ITESO.
- Cuota SQL Free, firewall por IP, backups y disponibilidad. Si SQL está pausado, esperar/reintentar conexión; no cambiar al cobro por excedentes.

Estos casos son trabajo de aceptación e integración del equipo. El backend incluye controles y pruebas locales, no una certificación de seguridad ni autorización para usar datos reales.
