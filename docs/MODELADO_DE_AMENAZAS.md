# Modelado de Amenazas (STRIDE)

**Proyecto:** Sistema de Expedientes Clínicos  
**Fecha:** 11 de noviembre de 2026  
**Base:** [Diagrama de Flujo de Datos y Límites de Confianza](DIAGRAMA_DE_FLUJO_DE_DATOS.md), versión 1.1  
**Estado del sistema:** FastAPI + Microsoft Entra ID (OIDC/PKCE) + Azure SQL (`clinica-db`), ejecución local de laboratorio con datos ficticios. El DFD v1.1 define un proxy TLS (P4) delante del backend que **aún no está implementado**.

---

## 1. Alcance y metodología

### 1.1 Alcance

Se analizan los elementos, flujos y límites de confianza del DFD: entidades externas (Médico, Recepción, Administrador de App, Auditor, Microsoft Entra ID), procesos P1 a P4, almacenes D1 y D2, flujos F01 a F07 (incluidos F03-P, F04-P, F05-R y F06-C) y límites TB1 a TB3.

Quedan fuera de alcance: la seguridad física, la infraestructura interna de Microsoft y un despliegue público. Según `backend/README.md`, el despliegue actual es local y no debe usarse como producción. La alternativa ngrok del DFD (TB4) se analiza solo como amenaza condicional (T-P4-07).

### 1.2 Metodología

Se aplica **STRIDE por elemento**:

| Letra | Amenaza | Propiedad violada |
|---|---|---|
| S | Suplantación (Spoofing) | Autenticidad |
| T | Manipulación (Tampering) | Integridad |
| R | Repudio (Repudiation) | No repudio |
| I | Divulgación de información (Information disclosure) | Confidencialidad |
| D | Denegación de servicio (Denial of service) | Disponibilidad |
| E | Elevación de privilegios (Elevation of privilege) | Autorización |

Matriz de aplicabilidad usada:

| Tipo de elemento | S | T | R | I | D | E |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Entidad externa | X | | X | | | |
| Proceso | X | X | X | X | X | X |
| Almacén de datos | | X | X* | X | X | |
| Flujo de datos | | X | | X | X | |

\* Aplica a almacenes de logs y auditoría.

### 1.3 Valoración del riesgo

Riesgo = Probabilidad × Impacto, cada una en escala 1 a 3 (1 baja, 2 media, 3 alta).

| Riesgo | Resultado | Acción |
|---|---|---|
| Crítico | 9 | Resolver antes de cualquier uso con datos reales |
| Alto | 6 | Planificar corrección en el siguiente ciclo |
| Medio | 3 a 4 | Mitigar o aceptar con justificación |
| Bajo | 1 a 2 | Aceptar y monitorear |

La probabilidad e impacto se refieren al **riesgo residual**, es decir, considerando los controles ya documentados.
---

## 2. Activos a proteger

| ID | Activo | Ubicación | Sensibilidad |
|---|---|---|---|
| A1 | Notas clínicas y su historial de correcciones | D1 | Muy alta |
| A2 | Datos personales de pacientes (identidad, contacto) | D1 | Alta |
| A3 | Citas y agenda | D1 | Media |
| A4 | Relaciones médico-paciente (asignaciones) | D1 | Alta (define quién ve qué) |
| A5 | Registros de auditoría | D1 (D2 solo diagnóstico mínimo) | Alta (integridad) |
| A6 | Access tokens JWT | Memoria del navegador, red | Alta |
| A7 | Credenciales y sesión de desarrollo (`backend.dev`, caché de Azure CLI) | Equipo del desarrollador | Alta |
| A8 | Configuración (`.env`, IDs de tenant y aplicaciones) | Equipo del desarrollador | Media |
| A9 | Estado local de identidades (activa/inactiva) | D1 | Alta |

---

## 3. Observaciones sobre el DFD (resueltas en la v1.1)

La versión 1.0 del DFD tenía las inconsistencias siguientes. Todas se corrigieron en la v1.1 (ver su sección 5). Se conservan aquí para trazabilidad, junto con su efecto en este modelo.

| # | Observación en v1.0 | Resolución en v1.1 | Efecto en este modelo |
|---|---|---|---|
| O1 | F01 no aparecía en el diagrama. | Se dibujan los pasos de F01 y F02. | Se amplía el análisis de F01 (T-F01-03). |
| O2 | F03 figuraba como HTTP y como HTTPS. | Se añade P4 (Proxy TLS). F03/F04 son HTTPS; el tramo a P2 es F03-P/F04-P por loopback. | Nuevo elemento P4 (T-P4-xx). T-P2-19 y T-F03-01 dependen de implementar P4. |
| O3 | F06 se dibujaba solo hacia D2. | F06 escribe en D1; F06-C escribe en D2. | T-F06-01 aplica a D1. Se añade T-F06-03 para D2. |
| O4 | D2 estaba fuera de todo límite. | D2 dentro de `Boundary_Local`. | Sin cambios en T-D2-xx. |
| O5 | El flujo de resultados SQL no tenía ID. | Se nombra F05-R. | Ya usado en este documento. |
| O6 | P1 estaba en el entorno local. | P1 en `Boundary_User` (navegador). | Sin cambios; ya se trataba como TB1. |
| O7 | Formato de F02 y F05. | Corregido. | Ninguno. |
| (nuevo) | Faltaba la descarga de claves de firma que P2 usa para validar JWT. | Se agrega F07 (JWKS). | Nuevas amenazas T-F07-xx. T-P2-02 se vincula a F07. |

---

## 4. Resumen de la superficie de ataque

| Flujo | Origen | Destino | Datos | Protocolo | Límite cruzado |
|---|---|---|---|---|---|
| F01 | Usuario / P1 | Entra ID | Credenciales, MFA, código de autorización, PKCE | HTTPS | TB1 |
| F02 | Entra ID | P1 | Access token JWT con grupos | HTTPS | TB1 |
| F03 | P1 | P4 | Petición REST con Bearer, datos clínicos | HTTPS (**Plan.**; hoy HTTP en local) | TB1 |
| F03-P | P4 | P2 | Misma petición reenviada | HTTP loopback | Ninguno (`Boundary_Local`) |
| F04-P | P2 | P4 | JSON con datos clínicos y errores | HTTP loopback | Ninguno (`Boundary_Local`) |
| F04 | P4 | P1 | JSON con datos clínicos y errores | HTTPS (**Plan.**; hoy HTTP en local) | TB1 |
| F05 | P2 | D1 | SQL parametrizado con token Entra | TLS | TB2 |
| F05-R | D1 | P2 | Resultados SQL | TLS | TB2 |
| F06 | P2 | D1 | Eventos de auditoría (misma transacción) | TLS (canal de F05) | TB2 |
| F06-C | P2 | D2 | Diagnóstico mínimo de errores | Local | Ninguno (`Boundary_Local`) |
| F07 | P2 | Entra ID | Petición y respuesta de claves públicas JWKS | HTTPS | TB1 (hacia el IdP) |
| Auth P3 | P3 | P2 | Identidad de desarrollador para SQL | Local | Interno |

Mientras P4 no esté implementado, P1 se comunica directamente con P2 por HTTP y las filas F03-P/F04-P no existen.

---

## 5. Análisis de amenazas por elemento

Leyenda de estado: **Doc.** = control documentado, pendiente de verificar. **Parcial** = control documentado con límite conocido. **Plan.** = control definido en el DFD v1.1, aún sin implementar. **Falta** = sin control documentado. Los controles **Plan.** (proxy TLS P4 y sus configuraciones asociadas) están definidos en el DFD v1.1 pero no implementados: la columna de riesgo de esas filas muestra el riesgo **una vez implementados**, y el riesgo vigente hasta entonces se indica en la sección 7.3. Este documento tampoco verifica el código; cada control debe confirmarse con las pruebas de la sección 8.

### 5.1 Entidades externas

#### Usuarios (Médico, Recepción, Admin de App, Auditor)

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-U-01 | S | Un atacante roba credenciales de un usuario mediante phishing, reutilización de contraseñas o fuerza bruta. | Autenticación delegada a Entra ID con MFA. La app no maneja contraseñas. | Doc. | 2 | 3 | Alto (6) |
| T-U-02 | S | Una cuenta de un usuario dado de baja en la organización conserva acceso hasta que expira su token. | Baja local en `PATCH /admin/users/{id}` bloquea solicitudes aunque el JWT no haya vencido. | Parcial | 2 | 3 | Alto (6) |
| T-U-03 | R | Un usuario niega haber leído, creado o corregido un expediente. | Auditoría de mutaciones y consultas, con actor verificado, en la misma transacción. | Doc. | 1 | 2 | Bajo (2) |
| T-U-04 | R | El abuso interno (por ejemplo, recepción consultando pacientes sin motivo) no se detecta porque nadie revisa la auditoría. | Existe el rol Auditor y `GET /audit/events`. No hay alertas ni revisión periódica definida. | Parcial | 2 | 2 | Medio (4) |

#### Microsoft Entra ID

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-IDP-01 | S | Un sitio falso imita el inicio de sesión de Entra para capturar credenciales. | El usuario es redirigido al dominio `login.microsoftonline.com` con el tenant específico. MFA reduce el impacto. | Parcial | 2 | 3 | Alto (6) |
| T-IDP-02 | R | Cambios de grupos o roles en Entra no quedan reflejados en la auditoría de la aplicación. | Los registros de Entra pertenecen a Microsoft. La app no los consume. | Falta | 2 | 2 | Medio (4) |

### 5.2 Procesos

#### P1: Flutter Web App (cliente en navegador, TB1)

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-P1-01 | S | Robo del access token mediante XSS, extensión maliciosa o dependencia comprometida, y reutilización desde otro cliente. | Tokens en memoria cuando la librería lo permita. Notas renderizadas como texto, no HTML. No se imprimen tokens en consola. | Parcial | 2 | 3 | Alto (6) |
| T-P1-02 | S | Intercepción del código de autorización o manipulación del `redirect_uri` para redirigir el código a un sitio atacante. | Authorization Code + PKCE. Redirects exactos registrados en Entra (hoy `http://localhost:3000/`; con P4, `https://localhost:3000/`). Sin client secret. Al migrar a HTTPS, retirar el redirect HTTP antes registrado para no dejar dos variantes válidas. | Doc. | 1 | 3 | Medio (3) |
| T-P1-03 | T | El usuario altera el cliente (herramientas de desarrollo, proxy) para mostrar opciones de otro rol o enviar datos manipulados. | La autorización efectiva la decide el servidor. La UI solo adapta vistas. | Doc. | 3 | 1 | Medio (3) |
| T-P1-04 | I | Datos clínicos permanecen en memoria, caché o consola tras cerrar sesión o cambiar de usuario en un equipo compartido. | Limpiar vistas y datos al salir. Respuestas con `no-store`. | Doc. | 2 | 2 | Medio (4) |
| T-P1-05 | E | Un paquete de Dart/Flutter o de la librería OIDC comprometido ejecuta código con los privilegios de la sesión. | Ninguno documentado para el frontend. | Falta | 1 | 3 | Medio (3) |
| T-P1-06 | D | Pulsaciones repetidas o reintentos automáticos duplican altas (pacientes, citas, notas). | Botón de envío deshabilitado durante la petición. No hay claves de idempotencia. No repetir POST con resultado incierto. | Parcial | 2 | 2 | Medio (4) |

#### P2: FastAPI Backend (TB1 hacia TB3)

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-P2-01 | S | Un JWT falsificado, de otro tenant, de otra API o de tipo incorrecto (ID token, token de Graph) es aceptado. | Validación RS256 con JWKS, `iss`, `aud`, `tid`, `azp`, versión, tiempos, `scope` y grupos. Pruebas con claves temporales. | Doc. | 1 | 3 | Medio (3) |
| T-P2-02 | S | Fallo o manipulación de la obtención de JWKS (F07) permite aceptar claves no legítimas o bloquea toda autenticación. | Si el estado de identidad no está disponible, la autenticación falla con 503 (fail closed). Ver T-F07-01 y T-F07-02. | Parcial | 1 | 3 | Medio (3) |
| T-P2-03 | T | Inyección SQL mediante parámetros de ruta, query o cuerpo. | Consultas parametrizadas, validación con modelos (422). | Doc. | 1 | 3 | Medio (3) |
| T-P2-04 | T | Asignación masiva de campos: un `PATCH /patients/{id}` modifica campos que no corresponden. | Recepción solo puede modificar "campos generales permitidos". `is_doctor` se deriva del rol verificado, no del JSON. | Doc. | 2 | 2 | Medio (4) |
| T-P2-05 | T | Modificación o sustitución de notas clínicas por dos escrituras simultáneas o por un médico distinto del autor. | Notas inmutables. Correcciones solo por el autor con asignación vigente. `expected_revision` y 409 ante conflicto. | Doc. | 1 | 3 | Medio (3) |
| T-P2-06 | R | Operaciones sin registro, o registro que falla silenciosamente. | Eventos success confirmados en la misma transacción. Middleware registra 401, 403, 404, 422 y errores finales. | Parcial | 2 | 2 | Medio (4) |
| T-P2-07 | R | La auditoría en SQL no se registra durante una caída de SQL. | Solo mensaje mínimo en consola (F06-C hacia D2). No hay cola persistente. | Falta | 2 | 2 | Medio (4) |
| T-P2-08 | I | IDOR/BOLA: un médico consulta `GET /patients/{id}` o `/notes` de un paciente no asignado cambiando el UUID. | Verificación de asignación vigente en cada consulta. 404 genérico sin distinguir inexistente de no asignado. | Doc. | 2 | 3 | Alto (6) |
| T-P2-09 | I | Mensajes de error, trazas o respuestas 422 revelan SQL, estructura interna o contenido clínico. | Errores sin input completo, sin mensajes SQL y sin notas. `X-Request-ID` para correlación. | Doc. | 1 | 2 | Bajo (2) |
| T-P2-10 | I | `/docs` y `/openapi.json` expuestos en un despliegue público facilitan el reconocimiento de la API. | Solo entorno local. Sin control específico para producción. | Parcial | 2 | 1 | Bajo (2) |
| T-P2-11 | I | Una política CORS permisiva permite que un sitio malicioso lea respuestas con el token del usuario. | Orígenes configurables (`CORS_ORIGINS`), hoy solo `http://localhost:3000` y `http://127.0.0.1:3000`. Con P4 deben cambiar a los orígenes `https` equivalentes y retirarse los `http`. Bearer sin cookies. | Doc. | 1 | 2 | Bajo (2) |
| T-P2-12 | D | Inundación de solicitudes agota el servicio. | Límite de 120 solicitudes/IP/min, cuerpo máximo 64 KiB (413). | Parcial | 2 | 2 | Medio (4) |
| T-P2-13 | D | El limitador por proceso en memoria se evade con varios workers, múltiples IP o cabeceras `X-Forwarded-For` falsificadas. Con P4, ver también T-P4-05. | Se recomienda un solo worker en laboratorio. Se reconoce que no es distribuido. | Parcial | 2 | 2 | Medio (4) |
| T-P2-14 | D | Bloqueos transaccionales de citas (`HOLDLOCK`/`UPDLOCK`) provocan contención y 503 prolongados. | Respuesta 503, sin reintentos automáticos de escrituras inciertas. | Parcial | 1 | 2 | Bajo (2) |
| T-P2-15 | E | Fallo de autorización a nivel de función (BFLA): un rol invoca endpoints de otro (recepción llama a `/audit/events`, admin lee notas). | RBAC por grupo en cada ruta. Admin sin acceso clínico. Auditor sin acceso a notas. | Doc. | 2 | 3 | Alto (6) |
| T-P2-16 | E | Un usuario con varios grupos acumula permisos y rompe la separación de funciones. | Se documenta que los permisos se suman. Se recomienda usar cuentas separadas. | Parcial | 2 | 2 | Medio (4) |
| T-P2-17 | E | Un administrador se otorga o conserva privilegios modificando su propio estado. | No se permite modificar el propio estado administrativo. | Doc. | 1 | 2 | Bajo (2) |
| T-P2-18 | E | Un administrador y un médico coluden: el administrador asigna al médico a cualquier paciente y obtiene acceso a su expediente. | Admin no lee notas. Las asignaciones y consultas quedan auditadas. No hay aprobación ni doble control. | Parcial | 2 | 3 | Alto (6) |
| T-P2-19 | T/I | Tráfico F03/F04 en claro en el equipo local o en una red compartida expone tokens y datos clínicos. | P4 termina TLS (F03/F04 en HTTPS) y P2 escucha solo en `127.0.0.1`. Ver T-P4-01 a T-P4-04. Hasta implementarlo, el tráfico va en HTTP sobre `localhost` (sección 7.3). | Plan. | 1 | 3 | Medio (3) |

#### P3: Azure CLI (sesión de desarrollo)

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-P3-01 | S | Un tercero usa la sesión de Azure CLI o la caché de tokens (`~/.azure`) de un desarrollador comprometido para conectar a SQL. | Rol `clinic_backend` con permisos limitados. Firewall por IP. | Parcial | 2 | 3 | Alto (6) |
| T-P3-02 | S/R | Compartir la cuenta `backend.dev` impide atribuir acciones a una persona. | Se recomienda una identidad individual por desarrollador sin repartir la contraseña. | Parcial | 2 | 2 | Medio (4) |
| T-P3-03 | E | La cuenta de desarrollo se usa para DDL o tiene permisos mayores a los necesarios. | La documentación indica no usar `backend.dev` para DDL. La cuenta administradora es distinta. | Doc. | 1 | 3 | Medio (3) |
| T-P3-04 | I | `.env`, tokens o credenciales se suben a Git por accidente. | `.gitignore` y la norma de no subir `.venv`, `.env`, contraseñas ni tokens. | Parcial | 2 | 2 | Medio (4) |

#### P4: Proxy TLS (TB1 hacia `Boundary_Local`)

Elemento nuevo del DFD v1.1. Todos sus controles son **Plan.** o dependen de su configuración.

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-P4-01 | S | Con certificado autofirmado, los usuarios se habitúan a aceptar la advertencia del navegador y un atacante en la red local presenta su propio certificado (MITM). | Emitir el certificado con una CA local de desarrollo (mkcert) instalada como confiable, o instalar el autofirmado en el almacén del equipo. Prohibir "continuar de todos modos". | Plan. | 1 | 3 | Medio (3) |
| T-P4-02 | T/I | Se omite el proxy: P2 escucha en una interfaz distinta de loopback y recibe HTTP directo desde la red. | Arranque documentado con `--host 127.0.0.1`. Verificar que `0.0.0.0` no se use. | Parcial | 1 | 3 | Medio (3) |
| T-P4-03 | I | La llave privada del certificado o la llave de la CA local se sube a Git o se comparte. Quien la tenga puede suplantar `localhost` ante los equipos que confían en esa CA. | Ninguno documentado. Añadir `*.pem`, `*.key` y `*.crt` a `.gitignore`; cada desarrollador genera su propio certificado. | Falta | 2 | 2 | Medio (4) |
| T-P4-04 | I | Configuración TLS débil (TLS 1.0/1.1, cifrados obsoletos) permite degradar la conexión. | Exigir TLS 1.2 como mínimo y valores por defecto modernos del proxy. | Plan. | 1 | 2 | Bajo (2) |
| T-P4-05 | D | P2 solo ve la IP de loopback del proxy, así que el límite de 120 solicitudes/IP/min se comparte entre todos los usuarios. Si P2 confía ciegamente en `X-Forwarded-For`, un cliente puede falsificarla y evadir el límite. | Configurar P2 para aceptar las cabeceras reenviadas solo desde `127.0.0.1` y que P4 sobrescriba `X-Forwarded-For`, sin concatenar el valor del cliente. | Plan. | 2 | 2 | Medio (4) |
| T-P4-06 | R | Los registros usan una IP de cliente incorrecta o falsificada por el mismo motivo de T-P4-05. | Mismo control. Verificar si la auditoría almacena la IP. | Plan. | 2 | 2 | Medio (4) |
| T-P4-07 | I/E | **Solo si se usa ngrok:** ngrok termina TLS en su infraestructura y ve en claro los tokens y los datos clínicos. La URL pública expone la API a Internet. El inspector local de ngrok (`127.0.0.1:4040`) muestra cabeceras y cuerpos, incluido `Authorization`. | Usar solo con datos ficticios. Restringir el túnel (autenticación o lista de IP). No dejar el túnel abierto. Proteger el equipo contra acceso al inspector. Preferir el proxy local. | Plan. | 3 | 3 | Crítico (9) |
| T-P4-08 | D | P4 es un punto único de fallo: si cae, la API no es accesible. | Aceptable en laboratorio. | Parcial | 2 | 1 | Bajo (2) |

### 5.3 Almacenes de datos

#### D1: Azure SQL Database (`clinica-db`)

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-D1-01 | T | El rol SQL del backend modifica o borra notas, correcciones o eventos de auditoría. | El rol `clinic_backend` no tiene UPDATE/DELETE ordinarios sobre notas, correcciones ni eventos. | Doc. | 1 | 3 | Medio (3) |
| T-D1-02 | T/R | Un administrador de la base de datos altera registros o auditoría directamente, sin pasar por la app. | Ninguno documentado. | Falta | 1 | 3 | Medio (3) |
| T-D1-03 | I | Acceso directo al endpoint público de SQL desde Internet, fuerza bruta o credenciales filtradas. | Firewall del servidor por IP, sin acceso global. Autenticación Entra. | Parcial | 2 | 3 | Alto (6) |
| T-D1-04 | I | Datos en reposo, copias de seguridad o exportaciones expuestos. | Cifrado en reposo por defecto de Azure SQL (TDE). Datos ficticios. | Parcial | 1 | 3 | Medio (3) |
| T-D1-05 | I | Si se usaran datos reales, incumplimiento de normativa de datos personales y de expediente clínico. | Política de datos ficticios en el README. | Parcial | 1 | 3 | Medio (3) |
| T-D1-06 | D | La base de datos gratuita se pausa o alcanza límites y el servicio queda inoperante. | 503 documentado y mensaje en cliente. | Parcial | 3 | 2 | Alto (6) |
| T-D1-07 | R | Una migración de esquema (001 a 007) mal aplicada pierde datos o cambia permisos sin trazabilidad. | 007 es aditiva y repetible. 001 a 006 no son repetibles. | Parcial | 1 | 2 | Bajo (2) |

#### D2: Logs de aplicación / consola

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-D2-01 | I | Los logs contienen tokens, query strings del callback, notas clínicas o datos personales. | Uvicorn con `--no-access-log`. Eventos sin contenido clínico, `reason` ni tokens. Se pide no capturar el bloque Curl con el token. | Parcial | 2 | 3 | Alto (6) |
| T-D2-02 | T | Inyección de logs: entradas del usuario con saltos de línea falsifican registros. | Ninguno documentado. | Falta | 2 | 1 | Bajo (2) |
| T-D2-03 | R/D | La consola es volátil: los eventos se pierden al cerrar el proceso. | La auditoría vive en D1 (F06). D2 solo recibe diagnóstico mínimo (F06-C). | Parcial | 3 | 1 | Medio (3) |
| T-D2-04 | T | Cualquiera con acceso al equipo puede borrar o editar los logs locales. | Ninguno. Es un entorno de laboratorio. | Falta | 1 | 2 | Bajo (2) |

### 5.4 Flujos de datos

| ID | Flujo | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|---|:-:|:-:|---|
| T-F01-01 | F01 | T | Manipulación de parámetros de autorización (`state`, `nonce`, `redirect_uri`, `scope`). | PKCE, redirects exactos, tenant específico. | Doc. | 1 | 3 | Medio (3) |
| T-F01-02 | F01 | I | Código de autorización o token filtrado por el historial del navegador o cabecera `Referer`. | PKCE invalida el código sin el verificador. | Doc. | 1 | 2 | Bajo (2) |
| T-F01-03 | F01 | S | Otro proceso local escucha en el puerto de la redirección (3000) y recibe el código de autorización. | PKCE: sin `code_verifier` el código no se puede canjear. Puerto fijo y redirect exacto. | Doc. | 1 | 3 | Medio (3) |
| T-F02-01 | F02 | I | El token JWT contiene identificadores y grupos que un tercero con acceso al token puede leer. | HTTPS desde Entra. Tokens de corta vida. | Doc. | 2 | 2 | Medio (4) |
| T-F02-02 | F02 | T | Token con grupos incompletos (overage) interpretado como lista completa. | Se rechaza el overage. | Doc. | 1 | 2 | Bajo (2) |
| T-F02-03 | F02 | D | Cambios de grupo o baja en Entra no se reflejan hasta que expira el token. | Baja local en la app (ver T-U-02). Sin consulta en vivo a Graph. | Parcial | 2 | 2 | Medio (4) |
| T-F03-01 | F03 | I | Intercepción de la petición con el token Bearer en una red no confiable. | TLS entre navegador y P4. Ver T-P4-01 a T-P4-04. Hoy el tráfico va en HTTP sobre `localhost`. | Plan. | 1 | 3 | Medio (3) |
| T-F03-02 | F03 | T | Repetición de una petición capturada (replay) para duplicar una escritura. | Expiración del token. Sin claves de idempotencia. | Parcial | 1 | 2 | Bajo (2) |
| T-F03-03 | F03 | D | Cuerpos grandes o ráfagas de peticiones. | Límite de 64 KiB y de 120 solicitudes/IP/min. Ver T-P4-05 sobre la IP vista por P2. | Doc. | 2 | 2 | Medio (4) |
| T-F03P-01 | F03-P / F04-P | I | Un proceso local malicioso lee el tráfico de loopback entre P4 y P2 (tokens y datos clínicos en claro). | P2 solo en `127.0.0.1`. El atacante ya necesita ejecución en el equipo, donde también alcanzaría la memoria de los procesos. | Parcial | 1 | 2 | Bajo (2) |
| T-F04-01 | F04 | I | Respuestas con datos clínicos cacheadas por el navegador o por un proxy intermedio. | Cabecera `no-store`. Verificar que P4 no cachea ni elimina la cabecera. | Doc. | 1 | 2 | Bajo (2) |
| T-F04-02 | F04 | T | Contenido de notas con HTML o scripts almacenado y ejecutado al renderizar. | El cliente renderiza como texto. | Doc. | 2 | 2 | Medio (4) |
| T-F05-01 | F05 / F05-R | I | Intercepción o suplantación del servidor SQL (MITM) sobre consultas o resultados. | TLS y token Entra. Validar que el certificado del servidor se verifica. | Parcial | 1 | 3 | Medio (3) |
| T-F05-02 | F05 | T | Inyección SQL (ver T-P2-03). | Parametrización. | Doc. | 1 | 3 | Medio (3) |
| T-F05-03 | F05 | D | Saturación de conexiones o transacciones largas por bloqueos. | 503 y sin reintentos automáticos inseguros. | Parcial | 1 | 2 | Bajo (2) |
| T-F06-01 | F06 | T/R | Un fallo al escribir auditoría no revierte la operación o se omite el registro. | F06 hacia D1: mutaciones y evento success en la misma transacción. | Doc. | 1 | 2 | Bajo (2) |
| T-F06-02 | F06 | I | Los eventos de auditoría exponen metadatos sensibles (qué médico consultó a qué paciente) al rol Auditor. | Sin contenido clínico. Solo auditor accede. | Parcial | 1 | 2 | Bajo (2) |
| T-F06-03 | F06-C | I | El diagnóstico a consola incluye tokens, query strings o datos clínicos. | Mensaje mínimo sin contenido. Uvicorn con `--no-access-log`. Ver T-D2-01. | Parcial | 2 | 3 | Alto (6) |
| T-F07-01 | F07 | S/T | Un atacante altera la descarga de claves (JWKS) o la URL de claves se obtiene de un valor controlable (por ejemplo `jku` del token), y P2 acepta claves del atacante. | HTTPS con verificación de certificado hacia el endpoint de claves del tenant. La URL debe venir de configuración, no del token. Verificar en el código. | Parcial | 1 | 3 | Medio (3) |
| T-F07-02 | F07 | D | Entra ID o la red no responden al pedir las claves y ningún token puede validarse. | Fallo cerrado (503). Verificar que existe caché de claves con expiración. | Parcial | 1 | 2 | Bajo (2) |

---

## 6. Análisis de límites de confianza

| Límite | Qué cruza | Amenazas principales | Controles clave | Brecha principal |
|---|---|---|---|---|
| **TB1** Navegador ↔ IdP / Proxy TLS (P4) | Credenciales, tokens, peticiones REST, datos clínicos (F01 a F04, F07) | T-U-01, T-P1-01, T-P1-02, T-P2-01, T-P2-08, T-P2-12, T-P2-15, T-P4-01, T-P4-05, T-F03-01 | OIDC con PKCE, TLS en P4, validación completa del JWT, RBAC por ruta, comprobación de asignación, CORS restringido, límite de tasa | HTTP en local hasta implementar P4. Tokens vigentes hasta expirar. Limitador no distribuido y dependiente de las cabeceras reenviadas. |
| **TB2** FastAPI local ↔ Azure SQL | Consultas SQL, resultados, eventos de auditoría (F05, F05-R, F06) | T-D1-01, T-D1-03, T-F05-01, T-P3-01 | TLS, token Entra, rol de mínimo privilegio, firewall por IP | Identidad de desarrollador en lugar de identidad de workload. Sin auditoría de la propia base de datos. |
| **TB3** Módulo Auth ↔ Lógica de negocio | Identidad, rol y estado del usuario ya validados | T-P2-01, T-P2-15, T-P2-16, T-P2-17 | Validación antes de la lógica. Comprobación de identidad local activa. Fallo cerrado (503). | Permisos acumulativos con varios grupos. Sin doble control en asignaciones. |
| **TB4** (condicional) Equipo local ↔ servicio ngrok | Todo el tráfico F03/F04 en claro para el proveedor del túnel | T-P4-07 | Ninguno por defecto | Solo existe si se elige ngrok. Un tercero ve tokens y datos clínicos. |

El tramo P4 → P2 (F03-P, F04-P) no cruza un límite mientras P2 escuche solo en `127.0.0.1` (T-P4-02, T-F03P-01).

---

## 7. Priorización y plan de tratamiento

### 7.1 Riesgos críticos y altos

| ID | Riesgo | Tratamiento recomendado | Prioridad |
|---|---|---|---|
| T-P4-07 | Uso de ngrok: un tercero ve tokens y datos clínicos (crítico, condicional) | Preferir el proxy TLS local (mkcert). Si se usa ngrok, solo con datos ficticios, con el túnel restringido y cerrado al terminar. Documentar la decisión. | 1 |
| T-P2-08 | IDOR en pacientes y notas | Pruebas automatizadas de acceso entre pacientes asignados y no asignados para cada rol. Incluir en DAST y pentesting. | 1 |
| T-P2-15 | Fallo de autorización por función | Matriz rol × endpoint probada con tokens de cada grupo. Verificar 403 en cada combinación no permitida. | 1 |
| T-P2-18 | Colusión admin y médico | Alertar en auditoría sobre asignaciones nuevas. Evaluar aprobación por segundo actor o notificación al paciente o a recepción. | 2 |
| T-U-01 / T-IDP-01 | Robo de credenciales y phishing | Confirmar acceso condicional y MFA obligatorio en el tenant. Capacitación breve del equipo. | 2 |
| T-U-02 | Acceso tras baja en la organización | Procedimiento obligatorio de baja: primero `PATCH /admin/users/{id}`, después Entra. Considerar reducir la vida del token. | 2 |
| T-P1-01 | Robo de token en el cliente | Content-Security-Policy estricta en Flutter Web, sin scripts de terceros, auditoría de dependencias. | 2 |
| T-P3-01 | Compromiso de sesión de desarrollo | Identidades individuales, equipos con cifrado de disco, revocar sesiones (`az logout`) al terminar. Pasar a identidad administrada en un despliegue. | 2 |
| T-D1-03 | Exposición del endpoint de SQL | Revisar reglas de firewall, retirar IP que ya no se usan, activar Microsoft Defender for SQL si el presupuesto lo permite. | 2 |
| T-D1-06 | Pausa de la base de datos | Aceptar para el laboratorio. Documentar procedimiento de reanudación. | 3 |
| T-D2-01 / T-F06-03 | Fuga de secretos o datos en logs | Revisar logs con herramientas de detección de secretos. Añadir filtro de redacción de `Authorization`. | 2 |

### 7.2 Riesgos medios relevantes

| ID | Tratamiento recomendado |
|---|---|
| T-P2-12 / T-P2-13 / T-P4-05 / T-P4-06 | Al añadir P4, configurar P2 para tomar la IP del cliente solo de las cabeceras que P4 sobrescribe, aceptadas únicamente desde `127.0.0.1`. Para un despliegue real, mover el límite de tasa a un componente compartido (gateway o Redis). |
| T-P4-01 / T-P4-03 | Generar el certificado con mkcert por desarrollador, añadir `*.pem`, `*.key` y `*.crt` a `.gitignore` y prohibir aceptar advertencias de certificado. |
| T-P4-02 | Comprobar que el puerto 8000 no responde desde otra máquina de la red. |
| T-P2-07 / T-D1-02 | Activar Azure SQL Auditing hacia un destino separado (Log Analytics o almacenamiento) para tener evidencia fuera del control del backend. |
| T-P1-05 | Ejecutar `dart pub outdated` y análisis de dependencias (SCA) en el flujo CI para el frontend. |
| T-P1-06 | Evaluar claves de idempotencia para altas de pacientes, citas y notas. |
| T-F05-01 | Confirmar que la cadena de conexión usa `Encrypt=yes` y `TrustServerCertificate=no`. |
| T-D1-05 | Antes de usar datos reales, evaluar requisitos de la legislación aplicable sobre datos personales sensibles y expediente clínico, con asesoría. |

### 7.3 Riesgos aceptados para el laboratorio

Se aceptan, con constancia, los siguientes riesgos por tratarse de un entorno académico con datos ficticios: logs volátiles en consola (T-D2-03, T-D2-04), Swagger accesible (T-P2-10), pausa de la base gratuita (T-D1-06) y la falta de redundancia del proxy (T-P4-08).

**Aceptado de forma transitoria:** mientras P4 no esté implementado, F03/F04 viajan en HTTP sobre `localhost` (T-P2-19, T-F03-01). En ese estado, el riesgo vigente es Alto (6) y no Medio (3), porque nada protege los tokens ni los datos clínicos contra un proceso o equipo con acceso a la interfaz de red. Este riesgo se acepta hasta la implementación de P4 y no más allá de ella.

Ningún riesgo aceptado lo sigue siendo si se despliega fuera del laboratorio o se usan datos reales.

---

## 8. Trazabilidad con pruebas de seguridad

| Verificación | Amenazas que cubre | Herramienta o método sugerido |
|---|---|---|
| Pruebas unitarias de JWT (firma, `iss`, `aud`, `tid`, `azp`, `scope`, expiración, overage) | T-P2-01, T-P2-02, T-F02-02 | `pytest` (ya existe en `backend/tests`) |
| Matriz de autorización rol × endpoint | T-P2-15, T-P2-16, T-P2-17 | `pytest` con tokens simulados por rol |
| Acceso entre pacientes asignados y no asignados (BOLA) | T-P2-08 | `pytest`, DAST manual, pentesting |
| Concurrencia en correcciones de notas y citas | T-P2-05, T-P2-14 | Prueba de concurrencia en Azure (pendiente según README) |
| Inyección SQL y validación de entrada | T-P2-03, T-P2-04, T-F05-02 | SAST (Bandit, Semgrep), DAST (OWASP ZAP) |
| Dependencias vulnerables de Python y Dart | T-P1-05 | SCA (`pip-audit`, `dart pub outdated`) |
| Búsqueda de secretos en el repositorio | T-P3-04, T-D2-01 | `gitleaks` o `trufflehog` |
| Cabeceras HTTP, CORS, `no-store`, límite de cuerpo y de tasa | T-P2-11, T-P2-12, T-F04-01 | DAST (ZAP), `curl` |
| Revisión de logs en busca de tokens o contenido clínico | T-D2-01, T-F06-02, T-F06-03 | Revisión manual y búsqueda con patrones |
| Revisión de firewall y permisos del rol SQL | T-D1-01, T-D1-03, T-P3-03 | Azure Portal, consultas a `sys.database_permissions` |
| Configuración TLS de P4 (versión mínima, cifrados, certificado) | T-P4-01, T-P4-04, T-F03-01 | `testssl.sh` o `nmap --script ssl-enum-ciphers` contra el puerto 8443 |
| P2 no accesible fuera de loopback | T-P4-02, T-F03P-01 | Intentar `http://<IP-LAN>:8000` desde otra máquina; `ss -ltn` / `netstat` |
| Límite de tasa e IP de cliente detrás de P4 | T-P4-05, T-P4-06 | Enviar `X-Forwarded-For` falsificado y comprobar que se ignora; ráfagas desde dos clientes distintos |
| Llaves y certificados fuera del repositorio | T-P4-03 | `gitleaks`, revisión de `.gitignore` |
| Validación de claves JWKS (origen de la URL, caché, comportamiento sin red) | T-F07-01, T-F07-02 | `pytest` con JWKS simulado y revisión de código |
| Redirects de Entra y orígenes de CORS tras migrar a HTTPS | T-P1-02, T-P2-11, T-F01-01 | Revisión del registro de aplicación en Entra y de `CORS_ORIGINS` |