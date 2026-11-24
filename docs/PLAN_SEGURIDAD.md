# Plan de Seguridad — Sistema de Expedientes Clínicos (S2)

## 1. Objetivo y Alcance

### Objetivo

Verificar que el backend, el frontend y la configuración versionada mantienen la separación de roles, la asignación médico-paciente, la integridad de notas y citas, y la trazabilidad de auditoría descritas en la arquitectura del proyecto.

### In-Scope

| Componente | Alcance verificable |
|---|---|
| API local | `http://localhost:8000`, rutas de `/openapi.json`, autenticación JWT y autorización RBAC |
| Frontend local | `http://localhost:3000`, flujo OIDC Authorization Code con PKCE, almacenamiento de sesión y adaptación por rol |
| Azure SQL de laboratorio | Lectura/escritura funcional de `clinica-db` desde `sql-clinica-dany-dev.database.windows.net` usando `clinic_backend` |
| Código versionado | Backend FastAPI, frontend Flutter, SQL, scripts de migración, workflows y configuración del repositorio |
| Controles locales | CORS, límite de 120 solicitudes/minuto, cuerpo máximo, reintentos y errores HTTP |

La verificación usa exclusivamente el commit base `1aec0c1` salvo que el caso indique explícitamente el commit corregido sujeto a retest.

### Out-of-Scope

- Administración, recuperación o modificación de la infraestructura de Microsoft Entra ID.
- Pruebas contra servicios operados por el ITESO.
- Pruebas de denegación de servicio, inundación masiva o agotamiento de cuota sobre Azure SQL.
- Uso de datos reales o datos clínicos fuera de los fixtures ficticios.
- Alteración de fixtures compartidos, eventos de auditoría históricos, cuentas del equipo o estado de Luis.
- Escaneo o envío de tráfico fuera de `localhost:3000`, `localhost:8000` y `clinica-db` del laboratorio.
- Certificación de cumplimiento regulatorio ni autorización para operar el sistema con expedientes reales.

## 2. Entorno, Cuentas y Reglas de Aislamiento de Datos

### 2.1 Entorno

- Backend: FastAPI en `http://localhost:8000`.
- Frontend: Flutter Web en `http://localhost:3000`.
- Identidad: Microsoft Entra ID, Authority `https://login.microsoftonline.com/2b50cacc-7274-4976-b71f-5df60e0fdfe3/v2.0`.
- Base: `clinica-db` en `sql-clinica-dany-dev.database.windows.net`.
- Conexión SQL: Entra-only; el backend usa el rol SQL limitado `clinic_backend`, sin contraseñas SQL.
- El acceso OIDC debe usar Authorization Code con PKCE. Flutter no almacena secretos ni un secreto de cliente.
- Toda petición protegida usa `Authorization: Bearer <access_token>` de la API, no un ID token ni un token de Microsoft Graph.

### 2.2 Cuentas

| Uso | Cuenta o grupo |
|---|---|
| Desarrollo/depuración | Cuenta `<usuario>.dev@danyawspruebasgmail.onmicrosoft.com` |
| Médico | Cuenta `<usuario>.medico@danyawspruebasgmail.onmicrosoft.com`; grupo `Clinica-Medicos` |
| Recepción | Cuenta `<usuario>.recepcion@danyawspruebasgmail.onmicrosoft.com`; grupo `Clinica-Recepcion` |
| Administración | Cuenta `<usuario>.admin@danyawspruebasgmail.onmicrosoft.com`; grupo `Clinica-AdminApp` |
| Auditoría | Cuenta `<usuario>.auditor@danyawspruebasgmail.onmicrosoft.com`; grupo `Clinica-Auditores` |

Usar cuentas separadas por rol para probar separación de funciones. Si una cuenta posee varios grupos, registrar los resultados como combinación de roles y no usarla como sustituto de una cuenta dedicada.

Ejecutar primero `GET /auth/me` con el rol correspondiente y confirmar `200` antes de iniciar otro caso. Una cuenta reactivada necesita un token nuevo.

### 2.3 Datos y aislamiento

- Ana: paciente asignado al médico original. UUID `bbde11a6-9cf9-4717-b732-38dc78e2670a`.
- Luis: paciente testigo sin asignación. UUID `9adcc945-3fdc-4d63-8b35-7526252ba2a1`.
- Médico original: UUID `cc8d7814-1d44-4b8c-af17-96306a05a60d`.
- Nota original ficticia de Ana: UUID `7edfb3ae-010a-4ac6-94f6-3141740ca8a3`.

Las reglas siguientes son obligatorias:

1. Registrar el UUID leído de `Server response / Response body` antes de mutarlo.
2. No derivar IDs de los `Example Value` de Swagger.
3. No modificar, asignar ni cambiar el estado del paciente Luis.
4. No dejar deshabilitada ninguna cuenta del equipo. Restaurar el usuario bajo prueba a `is_active=true` al finalizar.
5. Restaurar la asignación Ana-médico original al finalizar pruebas que la retiren.
6. No borrar, editar ni reclasificar logs ni fixtures compartidos.
7. No incluir tokens, cookies, notas completas, razones clínicas, contraseñas, secretos `.env` ni resultados SQL crudos en evidencias.
8. Registrar únicamente fecha, commit, cuenta usada, rol, endpoint, estado HTTP, detalle censurado y identificadores UUID necesarios.

## 3. Matriz de Casos de Prueba de Seguridad

**Criterio general:** Pasa cuando se obtiene exactamente el estado HTTP o comportamiento indicado, el servidor mantiene el objeto o relación sin cambios cuando corresponde, y no aparece contenido ajeno al rol o asignación.

| ID | Vector / amenaza (STRIDE) | Rol / token | Acción concreta | Resultado HTTP / comportamiento esperado |
|---|---|---|---|---|
| SEC-001 | IDOR médico-paciente (I/E) | `.medico`, médico original | `GET /patients/{Luis}` | Pasa con `404`; no revela existencia ni datos de Luis. |
| SEC-002 | IDOR médico-paciente (I/E) | `.medico`, médico original | `GET /patients/{Luis}/notes` | Pasa con `404`; no devuelve lista ni metadatos clínicos. |
| SEC-003 | IDOR horizontal médico-paciente (I/E) | `.medico` sin asignación a Ana | `GET /patients/{Ana}/notes` | Pasa con `404`; no devuelve notas ni asignación ajena. |
| SEC-004 | IDOR de agenda (I/E) | `.medico` sin asignación requerida | `GET /appointments` | Pasa con `200`; solo devuelve citas visibles para el médico autenticado, sin datos ajenos. |
| SEC-005 | Separación de funciones (E) | `.recepcion` | `GET /patients/{Ana}/notes` | Pasa con `403`, sin SQL ni texto de notas. |
| SEC-006 | Separación de funciones (E) | `.recepcion` | `POST /patients/{Ana}/notes` | Pasa con `403`; no se crea ninguna nota. |
| SEC-007 | Separación de funciones (E) | `.admin` | `GET /patients` | Pasa con `403`; no se entrega listado clínico. |
| SEC-008 | Separación de funciones (E) | `.admin` | `GET /patients/{Ana}/notes` | Pasa con `403`; no se entrega contenido clínico. |
| SEC-009 | Separación de funciones (E) | `.auditor` | `GET /patients/{Ana}/notes` | Pasa con `403`; no se entrega contenido clínico. |
| SEC-010 | Separación de funciones (E) | `.auditor` | `POST /patients/{Ana}/notes` | Pasa con `403`; no se crea contenido. |
| SEC-011 | Escalada horizontal de corrección (E/T) | Otro médico asignado a Ana, no autor | `POST /patients/{Ana}/notes/{note}/corrections` con payload válido | Pasa con `403`; no se crea revisión. |
| SEC-012 | Integridad de corrección (T) | Médico original, asignación vigente | Primera corrección con `expected_revision` vigente | Pasa con `201`; conserva el original y crea una nueva revisión. |
| SEC-013 | Concurrencia / modificación perdida (T) | Médico original, asignación vigente | Repetir una corrección con revision anterior o simultáneamente otro payload | Pasa con `409` para la revisión desactualizada; una sola revisión puede existir por la versión esperada. |
| SEC-014 | Integridad de cita (T/D) | Recepción | Crear cita futura válida para médico reconocido | Pasa con `201`; crea una sola cita. |
| SEC-015 | Concurrencia de citas (T/D) | Dos sesiones de recepción/médico autorizadas | Enviar simultáneamente el mismo médico e intervalo a `POST /appointments` | Una petición pasa con `201`; la otra pasa con `409` o `503` temporal; no quedan dos citas scheduled activas para el mismo intervalo. |
| SEC-016 | Repetición de cancelación (T) | Recepción o rol autorizado | `POST /appointments/{appointment}/cancel` dos veces | Primera pasa con `200`; segunda pasa con `409`. |
| SEC-017 | Autenticación ausente (S) | Sin `Authorization` | `GET /auth/me` y una ruta protegida | Pasa con `401` para ambas solicitudes. |
| SEC-018 | Token inválido (S) | Bearer aleatorio o firma alterada | `GET /auth/me` | Pasa con `401` y detalle genérico `Token inválido o vencido`; no se crea identidad. |
| SEC-019 | Token vencido (S) | Token cuya fecha `exp` ha vencido | Cualquier ruta protegida | Pasa con `401`; el cliente inicia renovación o login sin reintentos indefinidos. |
| SEC-020 | Audiencia incorrecta (S) | Token válido de Microsoft Graph/otra API | Cualquier ruta protegida | Pasa con `401` o `403` según validación; no se acepta por contenido de claim. |
| SEC-021 | Emisor/tenant incorrecto (S) | Token firmado válido pero con `iss`, `tid` o `azp` distinto | Cualquier ruta protegida | Pasa con `401`; no se crea sesión ni identidad local. |
| SEC-022 | ID de baja local (S/E) | Usuario deshabilitado mediante `PATCH /admin/users/{object_id}` | Reutilizar su token anterior en `GET /auth/me` | Pasa con `403`; no se devuelve estado autorizado. |
| SEC-023 | Protección contra auto-baja (E) | `.admin` usando su propio UUID | `PATCH /admin/users/{self}` con `{"is_active":false}` | Pasa con `409`; el estado no cambia. |
| SEC-024 | Reactivación local (S/E) | `.admin` | Deshabilitar y luego reactivar la cuenta bajo prueba, luego usar token nuevo | Pasa con `200` en PATCH; token antiguo sigue `403`; token nuevo obtiene `200` en `/auth/me`. |
| SEC-025 | Asignación / IDOR médico (E/I) | `.admin` | `DELETE /patients/{Ana}/assignments/{medico_original}` y luego médico consulta Ana | Pasa con `200` para retirada y `404` para consultas del médico sin asignación; restaurar la relación al finalizar. |
| SEC-026 | Asignación duplicada (T) | `.admin` | `POST /patients/{Ana}/assignments` con una relación vigente | Pasa con `409`; no duplica la asignación. |
| SEC-027 | Inyección SQL | `.medico` o cuenta autorizada | Enviar `' OR 1=1 --`, comillas y terminadores SQL en un campo textual o parámetro existente | Pasa con `422` si el modelo rechaza el campo, o con error controlado sin ejecutar SQL; nunca `200` con datos ajenos ni detalle SQL. |
| SEC-028 | Inyección SQL en UUID | Cuenta autorizada | Sustituir UUID de ruta por texto SQL `../../` o cadenas con `'` | Pasa con `422`, sin alteración ni información de esquema. |
| SEC-029 | XSS almacenado | `.recepcion` o `.medico`, según campo permitido | Enviar `<script>alert(1)</script>` en un campo de texto permitido | Pasa solo si se rechaza o escapa; no se ejecuta HTML; la respuesta no debe reflejar el payload completo. |
| SEC-030 | Fuga de errores | Todas | Provocar 422, 409, 404, 503 y una entrada inválida controlada | Pasa sin traceback, tokens, contenido clínico, razón, contraseña o texto SQL; usa `detail`/mensaje genérico y `X-Request-ID` cuando aplique. |
| SEC-031 | Rate limit | Cliente local | Ejecutar 121 solicitudes dentro de una ventana de 60 segundos desde una misma IP del laboratorio | Las primeras 120 pasan según el endpoint solicitado; solicitudes excedentes pasan con `429` y `Retry-After: 60`. Detener al alcanzar el umbral. |
| SEC-032 | CORS permitido | Origen `http://localhost:3000` | Ejecutar preflight y petición Bearer al API | Pasa con autorización CORS y respuesta del endpoint. |
| SEC-033 | CORS denegado | Origen no permitido | Ejecutar preflight desde otro origen | Pasa sin cabeceras CORS que permitan la lectura; respuesta o bloqueo según navegador sin ejecutar operación. |
| SEC-034 | Cuerpo excesivo | Cuenta autorizada | Enviar más de 64 KiB a una ruta de mutación | Pasa con `413`; no se procesa ni persiste el cuerpo. |
| SEC-035 | Auditoría sin datos sensibles | `.auditor` | `GET /audit/events` tras casos exitosos y denegados | Pasa con `200`; incluye actor/outcome/actions/metadatos sin notas, razones, tokens ni contraseñas. |
| SEC-036 | Auditoría de intentos | Sin token / rol indebido | Ejecutar una petición `401` o `403` y consultar eventos | Pasa si el evento registra actor compatible y resultado; una petición sin token puede tener actor `null`. |

No ejecutar SEC-031 contra Azure SQL ni repetir solicitudes con mutaciones inciertas. Ante `503`, detener POST automáticos y conservar el identificador de petición para soporte.

## 4. Estrategia SAST, SCA y DAST Autenticado

### 4.1 Baseline de pruebas locales

Ejecutar desde la raíz del repositorio:

```powershell
cd backend
.\.venv\Scripts\python.exe -m pytest tests -q
```

La ejecución debe omitir las pruebas Azure no habilitadas por configuración. Ejecutar las integraciones Azure únicamente con `RUN_AZURE_INTEGRATION=1` y el fixture real preparado.

### 4.2 SAST

Herramienta: **Bandit** sobre Python.

```powershell
cd backend
python -m pip install bandit
python -m bandit -r . -x "./tests,./.venv"
```

Criterio de aceptación:

- Pasa el caso si no aparecen hallazgos nuevos en commit de prueba respecto al commit base.
- Falla si aparece una vulnerabilidad nueva en SQL, autenticación, serialización, criptografía o ejecución de procesos.
- Registrar las exclusiones por línea solo con justificación técnica y ticket asociado.

Frontend: ejecutar `flutter analyze` dentro de `frontend`.

```powershell
cd frontend
flutter analyze
```

Criterio: pasa con cero errores o fallos de análisis nuevos respecto a la línea base; los warnings preexistentes se registran sin atribuirlos automáticamente al cambio.

### 4.3 SCA

Herramienta: **pip-audit** sobre dependencias Python.

```powershell
cd backend
python -m pip install pip-audit
python -m pip_audit -r requirements.txt
python -m pip_audit -r requirements-dev.txt
```

Pasa si no quedan vulnerabilidades críticas o altas sin remediar ni excepción aprobada. Para cada hallazgo registrar paquete, versión instalada, versión corregida, CVE/advisory y commit afectado. No actualizar dependencias fuera de una corrección probada.

### 4.4 DAST autenticado con OWASP ZAP

1. Iniciar FastAPI y Flutter localmente.
2. Acceder a `http://localhost:3000`, iniciar OIDC con una cuenta por rol y llegar a una vista protegida.
3. Obtener el `Authorization: Bearer <access_token>` desde el depurador del navegador sin copiarlo a archivos ni logs.
4. Importar `http://localhost:8000/openapi.json` en OWASP ZAP como contexto/API.
5. Limitar el contexto a `http://localhost:8000` y excluir cualquier destino externo, Microsoft Entra y el frontend salvo que se vaya a validar CORS.
6. Mantener activa la sesión Bearer durante el spider/active scan:
   - Configurar ZAP Replacer para agregar `Authorization: Bearer <access_token>` a las solicitudes del contexto.
   - Mantener el token inactivo en disco fuera de capturas, exports o respuestas.
   - Revisar que ZAP no reutilice el token después de expiración, baja local o cambio de usuario.
   - Para cambiar de rol, reemplazar el contexto/token y reiniciar la sesión ZAP sin mezclar cuentas.
   - Si ZAP pierde el encabezado, detener el scan y recrear la sesión autenticada; no asumir que las rutas protegidas fueron probadas.
7. Ejecutar primero spider de API y prueba pasiva. Ejecutar prueba activa únicamente sobre datos ficticios y sin reglas que realicen inundaciones.
8. Repetir por separado con `.medico`, `.recepcion`, `.admin` y `.auditor`.

Criterio de ejecución:

- Pasa si ZAP cubrió las rutas protegidas del rol, conservó el encabezado Bearer en las solicitudes, no cruzó contexto externo y generó evidencia sin secretos.
- Falla si ZAP solo escaneó `/docs`/login sin Bearer, mezcló tokens o roles, modificó Luis, o produjo solicitudes fuera del alcance.
- Excluir no es aceptación: documentar cada regla excluida y la razón.

No ejecutar DAST contra Entra, el servidor SQL público, servicios del ITESO ni ventanas de carga masiva.

## 5. Criterios de Severidad

| Nivel | Criterio binario |
|---|---|
| Crítica | Acceso no autorizado y comprobado a notas reales o contenido clínico, compromiso de capacidad administrativa, aceptación de identidad forjada, o exposición masiva de datos. |
| Alta | Bypass comprobado de RBAC/asignación, lectura o modificación horizontal de expediente, ejecución persistente de código cliente, o imposibilidad de preservar integridad/auditoría. |
| Media | Control debilitado pero limitado por rol, asignación o entorno; fuga parcial de metadatos; falta de control que exige una combinación de pasos; o disponibilidad limitada sin pérdida de datos. |
| Baja | Hallazgo de hardening, fuga mínima sin dato sensible, o desviación sin impacto demostrable dentro de los datos ficticios y controles existentes. |

La severidad se asigna según impacto verificable y facilidad de explotación. No bajar una severidad por “entorno local” si el defecto sería explotable en el despliegue protegido por el mismo backend.

## 6. Flujo de Remediación y Cierre

1. Crear un ticket por hallazgo antes de iniciar la corrección.
2. Registrar commit vulnerable, víctima/endpoint, rol, resultado esperado, resultado observado, evidencia censurada y severidad.
3. Asignar el PR al dueño del módulo afectado: frontend, autenticación/RBAC, notas/citas/asignaciones, SQL o configuración.
4. El PR debe incluir una corrección y un test que falle sin ella.
5. Ejecutar el test más pequeño que cubra el defecto y luego el conjunto correspondiente de backend/frontend.
6. Retestear sobre el commit corregido con la misma cuenta, fixture y vector.
7. Marcar el hallazgo como cerrado solo si:
   - el resultado esperado es binario Pasa;
   - no hay regresión en pruebas relacionadas;
   - el hallazgo no aparece en SAST/SCA/DAST aplicable;
   - la evidencia no contiene tokens ni datos sensibles.
8. Mantener riesgo aceptado, si existe, con dueño, fecha de revisión y mitigación temporal.

### Riesgo conocido registrado

| Riesgo | Estado | Acción requerida |
|---|---|---|
| Firewall temporal de Azure SQL con rango `0.0.0.0 - 255.255.255.255` | Activo solo durante desarrollo | Retirar la regla inmediatamente al finalizar la integración. Antes de cerrar el plan, verificar en Azure que solo quedan IPs autorizadas individuales del equipo. Registrar en el hallazgo si permanece activa; no probar ni documentar como control efectivo. |

## 7. Plantilla de Hallazgo

```markdown
# HLZ-[ID]

## Estado
- Estado:
- Severidad:
- Módulo:
- Dueño:
- Commit vulnerable:
- Commit corregido:
- Fecha:

## Resumen

## Vector / STRIDE

## Precondiciones
- Rol/cuenta:
- Token/audience:
- Fixture asignado:
- Commit/rama:

## Pasos reproducibles
1.
2.
3.

## Resultado esperado

## Resultado observado
- HTTP:
- Cuerpo censurado:
- Persistencia/efecto lateral:

## Evidencias
- Captura:
- ID de petición:
- Salida de test:
- Log de ZAP:

## Datos censurados
- Tokens:
- Secretos:
- Notas/razones:

## Corrección

## Test de regresión

## Resultado de retest
- Fecha:
- Commit:
- Resultado Pasa/Falla:

## Seguimiento
- Ticket/PR:
- Fecha objetivo:
- Riesgo residual:
```
