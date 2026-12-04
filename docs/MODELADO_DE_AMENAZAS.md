# Modelado de Amenazas (STRIDE)

**Proyecto:** Sistema de Expedientes Clínicos  
**Fecha:** 11 de noviembre de 2026  
**Base:** [Diagrama de Flujo de Datos y Límites de Confianza](DIAGRAMA_DE_FLUJO_DE_DATOS.md), versión 1.2  
**Estado del sistema:** FastAPI + Microsoft Entra ID (OIDC/PKCE) + Azure SQL (`clinica-db`), ejecución local de laboratorio con datos ficticios. P1 se comunica directamente con P2 por HTTP; no existe un proxy TLS, terminación HTTPS local ni certificados HTTPS.

---

## 1. Alcance y metodología

### 1.1 Alcance

Se analizan las entidades externas (Médico, Recepción, Administrador de App, Auditor y Microsoft Entra ID), los procesos P1 a P3, los almacenes D1 y D2, los flujos F01 a F07 y los límites TB1 a TB3 definidos en el DFD.

Quedan fuera de alcance: la seguridad física, la infraestructura interna de Microsoft y un despliegue público. El despliegue actual es local y no debe usarse como producción. No se incluye ngrok ni otro túnel público, porque no forman parte del proyecto actual.

### 1.2 Metodología

Se aplica STRIDE por elemento:

| Letra | Amenaza | Propiedad violada |
|---|---|---|
| S | Suplantación (Spoofing) | Autenticidad |
| T | Manipulación (Tampering) | Integridad |
| R | Repudio (Repudiation) | No repudio |
| I | Divulgación de información (Information disclosure) | Confidencialidad |
| D | Denegación de servicio (Denial of service) | Disponibilidad |
| E | Elevación de privilegios (Elevation of privilege) | Autorización |

| Tipo de elemento | S | T | R | I | D | E |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Entidad externa | X | | X | | | |
| Proceso | X | X | X | X | X | X |
| Almacén de datos | | X | X* | X | X | |
| Flujo de datos | | X | | X | X | |

\* Aplica a almacenes de logs y auditoría.

### 1.3 Valoración del riesgo

Riesgo = Probabilidad × Impacto, en escala de 1 a 3.

| Riesgo | Resultado | Acción |
|---|---|---|
| Crítico | 9 | Resolver antes de cualquier uso con datos reales |
| Alto | 6 | Planificar corrección en el siguiente ciclo |
| Medio | 3 a 4 | Mitigar o aceptar con justificación |
| Bajo | 1 a 2 | Aceptar y monitorear |

La valoración corresponde al riesgo residual considerando los controles ya documentados.

---

## 2. Activos a proteger

| ID | Activo | Ubicación | Sensibilidad |
|---|---|---|---|
| A1 | Notas clínicas y historial de correcciones | D1 | Muy alta |
| A2 | Datos personales de pacientes | D1 | Alta |
| A3 | Citas y agenda | D1 | Media |
| A4 | Relaciones médico-paciente | D1 | Alta |
| A5 | Registros de auditoría | D1; D2 solo diagnóstico mínimo | Alta |
| A6 | Access tokens JWT | Memoria del navegador y red local | Alta |
| A7 | Credenciales y sesión de desarrollo (`backend.dev`, Azure CLI) | Equipo del desarrollador | Alta |
| A8 | Configuración (`.env`, IDs de tenant y aplicaciones) | Equipo del desarrollador | Media |
| A9 | Estado local de identidades | D1 | Alta |

---

## 3. Resumen de la superficie de ataque

| Flujo | Origen | Destino | Datos | Protocolo | Límite cruzado |
|---|---|---|---|---|---|
| F01 | P1 | Entra ID | Credenciales, MFA, código de autorización, PKCE | HTTPS | TB1 |
| F02 | Entra ID | P1 | Access token JWT | HTTPS | TB1 |
| F03 | P1 | P2 | Petición REST con Bearer y datos clínicos | HTTP local | TB1 |
| F04 | P2 | P1 | JSON con datos clínicos y errores | HTTP local | TB1 |
| F05 | P2 | D1 | SQL parametrizado con identidad Entra | TLS | TB2 |
| F05-R | D1 | P2 | Resultados SQL | TLS | TB2 |
| F06 | P2 | D1 | Auditoría en la misma transacción | Canal SQL/TLS | TB2 |
| F06-C | P2 | D2 | Diagnóstico mínimo | Local | Ninguno |
| F07 | P2 | Entra ID | JWKS | HTTPS | TB1 |
| Auth P3 | P3 | P2 | Identidad de desarrollo para SQL | Local | Interno |

P2 escucha exclusivamente en `127.0.0.1:8000`. Por tanto, F03/F04 no usan un proxy ni cifrado HTTPS en el estado actual; viajan en claro dentro de la máquina local y deben tratarse como HTTP.

---

## 4. Análisis de amenazas por elemento

Leyenda: **Doc.** = documentado y pendiente de verificar; **Parcial** = documentado con límite conocido; **Falta** = sin control documentado.

### 4.1 Entidades externas

#### Usuarios (Médico, Recepción, Administrador de App, Auditor)

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-U-01 | S | Robo de credenciales mediante phishing, reutilización o fuerza bruta. | Entra ID con MFA; la aplicación no administra contraseñas. | Parcial | 2 | 3 | Alto (6) |
| T-U-02 | S | Una cuenta dada de baja conserva acceso hasta que expire su token. | Baja local en `PATCH /admin/users/{id}` bloquea solicitudes posteriores. | Parcial | 2 | 3 | Alto (6) |
| T-U-03 | R | Un usuario niega haber leído, creado o corregido un expediente. | Auditoría en la misma transacción, con actor verificado. | Doc. | 1 | 2 | Bajo (2) |
| T-U-04 | R | Abuso interno no detectado por falta de revisión de auditoría. | Rol Auditor y `GET /audit/events`; sin alertas ni revisión obligatoria. | Parcial | 2 | 2 | Medio (4) |

#### Microsoft Entra ID

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-IDP-01 | S | Sitio falso imita el inicio de sesión de Entra. | Dominio y tenant específicos; MFA. | Parcial | 2 | 3 | Alto (6) |
| T-IDP-02 | R | Cambios de grupos o bajas en Entra no quedan registrados por la aplicación. | Baja local disponible; no hay Graph en vivo. | Falta | 2 | 2 | Medio (4) |

### 4.2 Procesos

#### P1: Flutter Web App

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-P1-01 | S/I | Robo de access token mediante XSS, extensión maliciosa o dependencia comprometida. | Tokens en memoria cuando la librería lo permite; no se imprimen. | Parcial | 2 | 3 | Alto (6) |
| T-P1-02 | S | Manipulación del `redirect_uri`, `state` o código de autorización. | Authorization Code + PKCE y redirects exactos. | Doc. | 1 | 3 | Medio (3) |
| T-P1-03 | T | Manipulación del cliente para enviar datos o mostrar opciones falsas. | La autorización efectiva se realiza en el servidor. | Doc. | 3 | 1 | Medio (3) |
| T-P1-04 | I | Datos clínicos permanecen en memoria o consola tras cerrar sesión. | Limpiar vistas y datos; respuestas `no-store`. | Doc. | 2 | 2 | Medio (4) |
| T-P1-05 | E | Dependencia comprometida ejecuta código con privilegios de la sesión. | Ninguno específico para dependencias frontend. | Falta | 1 | 3 | Medio (3) |
| T-P1-06 | D | Reintentos duplican altas, citas o notas. | Botón deshabilitado durante la petición; sin idempotencia. | Parcial | 2 | 2 | Medio (4) |

#### P2: FastAPI Backend

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-P2-01 | S | JWT falsificado, de otro tenant/API o tipo incorrecto. | Validación RS256/JWKS, `iss`, `aud`, `tid`, `azp`, tiempos y grupos. | Doc. | 1 | 3 | Medio (3) |
| T-P2-02 | S/D | Fallo o manipulación de JWKS impide autenticar o permite claves no legítimas. | Caché y comportamiento fail-closed documentados parcialmente. | Parcial | 1 | 3 | Medio (3) |
| T-P2-03 | T | Inyección SQL. | Consultas parametrizadas y validación Pydantic. | Doc. | 1 | 3 | Medio (3) |
| T-P2-04 | T | Asignación masiva modifica campos no permitidos. | Solo campos generales permitidos; campos derivados del rol. | Doc. | 2 | 2 | Medio (4) |
| T-P2-05 | T | Escrituras concurrentes modifican notas o citas. | Notas inmutables y revisiones con `expected_revision`; `409` ante conflicto. | Doc. | 1 | 3 | Medio (3) |
| T-P2-06 | R | Operación sin auditoría o registro silencioso. | Auditoría success en la misma transacción; middleware registra rechazos. | Parcial | 2 | 2 | Medio (4) |
| T-P2-07 | R | Auditoría SQL no puede escribirse durante una caída de SQL. | D2 recibe diagnóstico mínimo; sin cola persistente. | Falta | 2 | 2 | Medio (4) |
| T-P2-08 | I/E | IDOR/BOLA permite ver datos de paciente no asignado. | Asignación verificada en cada consulta; 404 genérico. | Doc. | 2 | 3 | Alto (6) |
| T-P2-09 | I | Errores revelan trazas, SQL o datos internos. | Respuestas sin SQL ni notas; `X-Request-ID`. | Doc. | 1 | 2 | Bajo (2) |
| T-P2-10 | I | `/docs` y `/openapi.json` facilitan reconocimiento. | Entorno local; sin bloqueo específico para producción. | Parcial | 2 | 1 | Bajo (2) |
| T-P2-11 | I | CORS permisivo permite lectura desde un sitio malicioso. | Orígenes configurados y Bearer sin cookies. | Doc. | 1 | 2 | Bajo (2) |
| T-P2-12 | D | Solicitudes o cuerpos excesivos agotan el servicio. | 120 solicitudes/IP/min; cuerpo máximo 64 KiB. | Parcial | 2 | 2 | Medio (4) |
| T-P2-13 | D | Limitador en memoria se evade con múltiples procesos o IP. | Se recomienda un solo worker en laboratorio. | Parcial | 2 | 2 | Medio (4) |
| T-P2-14 | D | Bloqueos SQL prolongados generan contención o 503. | Respuesta 503; sin reintentos automáticos. | Parcial | 1 | 2 | Bajo (2) |
| T-P2-15 | E | BFLA permite llamar endpoints de otro rol. | RBAC por grupo en cada ruta; pruebas de matriz pendientes. | Doc. | 2 | 3 | Alto (6) |
| T-P2-16 | E | Varios grupos acumulan permisos. | Permisos sumados; se recomiendan cuentas separadas. | Parcial | 2 | 2 | Medio (4) |
| T-P2-17 | E | Administrador modifica su propio estado. | No se permite modificar el propio estado administrativo. | Doc. | 1 | 2 | Bajo (2) |
| T-P2-18 | E | Colusión administrador-médico obtiene acceso a expedientes. | Admin no lee notas; asignaciones y consultas quedan auditadas. | Parcial | 2 | 3 | Alto (6) |
| T-P2-19 | T/I | F03/F04 HTTP exponen token y datos clínicos a un proceso local o equipo comprometido. | P2 escucha solo en loopback; datos ficticios y laboratorio local. | Falta | 2 | 3 | Alto (6) |

#### P3: Azure CLI

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-P3-01 | S | Compromiso de sesión Azure CLI permite conectar a SQL. | Rol limitado, firewall por IP y autenticación Entra. | Parcial | 2 | 3 | Alto (6) |
| T-P3-02 | S/R | Uso compartido de `backend.dev` impide atribuir acciones. | Identidad individual recomendada. | Parcial | 2 | 2 | Medio (4) |
| T-P3-03 | E | Uso para DDL o permisos excesivos. | Cuenta administrativa separada; no usar `.dev` para DDL. | Doc. | 1 | 3 | Medio (3) |
| T-P3-04 | I | `.env`, tokens o credenciales se suben a Git. | `.gitignore`, pre-commit y norma de no subir secretos. | Parcial | 2 | 2 | Medio (4) |

### 4.3 Almacenes de datos

#### D1: Azure SQL

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-D1-01 | T | El rol SQL modifica o elimina notas, correcciones o auditoría. | Permisos DENY o ausencia de UPDATE/DELETE ordinarios. | Doc. | 1 | 3 | Medio (3) |
| T-D1-02 | T/R | Administrador de SQL altera registros sin pasar por la app. | Sin control externo documentado. | Falta | 1 | 3 | Medio (3) |
| T-D1-03 | I | Exposición pública, fuerza bruta o credenciales filtradas. | Firewall por IP y autenticación Entra-only. | Parcial | 2 | 3 | Alto (6) |
| T-D1-04 | I | Datos expuestos en reposo, copias o exportaciones. | TDE por defecto de Azure SQL. | Parcial | 1 | 3 | Medio (3) |
| T-D1-05 | I | Datos reales crean incumplimiento normativo. | Política de datos ficticios. | Parcial | 1 | 3 | Medio (3) |
| T-D1-06 | D | Pausa o límites de la BD dejan el servicio inoperante. | 503 documentado. | Parcial | 3 | 2 | Alto (6) |
| T-D1-07 | R | Migración mal aplicada pierde datos o cambia permisos sin trazabilidad. | Migraciones documentadas; 007 aditiva y repetible. | Parcial | 1 | 2 | Bajo (2) |

#### D2: Consola/logs locales

| ID | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|:-:|:-:|---|
| T-D2-01 | I | Los logs contienen tokens, query strings, notas o datos personales. | Uvicorn sin access log; eventos sin contenido clínico ni tokens. | Parcial | 2 | 3 | Alto (6) |
| T-D2-02 | T | Entradas controladas por el usuario falsifican líneas de log. | Sin control documentado. | Falta | 2 | 1 | Bajo (2) |
| T-D2-03 | R/D | Cierre del proceso pierde la consola. | Auditoría persistente vive en D1. | Parcial | 3 | 1 | Medio (3) |
| T-D2-04 | T | Cualquiera con acceso al equipo borra o modifica logs locales. | Sin control; entorno de laboratorio. | Falta | 1 | 2 | Bajo (2) |

### 4.4 Flujos de datos

| ID | Flujo | STRIDE | Amenaza | Controles existentes | Estado | P | I | Riesgo |
|---|---|---|---|---|---|:-:|:-:|---|
| T-F01-01 | F01 | T | Manipulación de `state`, `nonce`, `redirect_uri` o `scope`. | PKCE y redirects exactos. | Doc. | 1 | 3 | Medio (3) |
| T-F01-02 | F01 | I | Filtrado del código o token por historial o cabecera Referer. | PKCE invalida el código sin el verificador. | Doc. | 1 | 2 | Bajo (2) |
| T-F01-03 | F01 | S | Otro proceso local escucha en el puerto de redirección. | PKCE y puerto fijo. | Doc. | 1 | 3 | Medio (3) |
| T-F02-01 | F02 | I | Lectura del JWT y sus grupos por quien acceda al navegador o token. | HTTPS con Entra y tokens de corta vida. | Doc. | 2 | 2 | Medio (4) |
| T-F02-02 | F02 | T | Groups overage interpretado como lista completa. | El overage se rechaza. | Doc. | 1 | 2 | Bajo (2) |
| T-F02-03 | F02 | D | Bajas o cambios de grupo no se reflejan hasta expirar el token. | Baja local disponible; sin Graph en vivo. | Parcial | 2 | 2 | Medio (4) |
| T-F03-01 | F03 | I | Intercepción de Bearer y datos clínicos por HTTP local. | P2 solo escucha en loopback; laboratorio con datos ficticios. | Falta | 2 | 3 | Alto (6) |
| T-F03-02 | F03 | T | Replay de una petición capturada. | Expiración del token; sin idempotencia. | Parcial | 1 | 2 | Bajo (2) |
| T-F03-03 | F03 | D | Cuerpos grandes o ráfagas de peticiones. | 64 KiB y 120 solicitudes/IP/min. | Doc. | 2 | 2 | Medio (4) |
| T-F04-01 | F04 | I | Caché de respuestas clínicas en el navegador o intermediarios. | `no-store`; sin proxy intermediario. | Doc. | 1 | 2 | Bajo (2) |
| T-F04-02 | F04 | T | HTML o scripts almacenados en notas ejecutados al renderizar. | El frontend renderiza notas como texto. | Doc. | 2 | 2 | Medio (4) |
| T-F05-01 | F05/F05-R | I | Intercepción o suplantación de SQL Server. | TLS y token Entra; verificar servidor. | Parcial | 1 | 3 | Medio (3) |
| T-F05-02 | F05 | T | Inyección SQL. | Parametrización. | Doc. | 1 | 3 | Medio (3) |
| T-F05-03 | F05 | D | Saturación de conexiones o bloqueos. | 503 y sin reintentos inseguros. | Parcial | 1 | 2 | Bajo (2) |
| T-F06-01 | F06 | T/R | Auditoría falla y no revierte la operación. | Mutación y evento success en la misma transacción. | Doc. | 1 | 2 | Bajo (2) |
| T-F06-02 | F06 | I | Auditoría expone metadatos sensibles al rol Auditor. | Sin contenido clínico; solo Auditor accede. | Parcial | 1 | 2 | Bajo (2) |
| T-F06-03 | F06-C | I | Diagnóstico a consola incluye datos sensibles. | Mensajes mínimos, sin tokens ni notas. | Parcial | 2 | 3 | Alto (6) |
| T-F07-01 | F07 | S/T | JWKS o su URL son manipulados y P2 acepta claves de atacante. | HTTPS, endpoint configurado y clave temporal del tenant. | Parcial | 1 | 3 | Medio (3) |
| T-F07-02 | F07 | D | Entra/red no responde al solicitar JWKS. | Fail-closed 503; caché pendiente de verificar. | Parcial | 1 | 2 | Bajo (2) |

---

## 5. Análisis de límites de confianza

| Límite | Qué cruza | Amenazas principales | Controles clave | Brecha principal |
|---|---|---|---|---|
| **TB1** Navegador ↔ Entra/FastAPI | Credenciales, tokens, peticiones REST y datos clínicos | T-P1-01, T-P2-01, T-P2-08, T-P2-12, T-F03-01 | PKCE, JWKS, RBAC, CORS, loopback | F03/F04 usan HTTP local sin cifrado TLS |
| **TB2** FastAPI ↔ Azure SQL | SQL, resultados y auditoría | T-D1-01, T-D1-03, T-F05-01, T-P3-01 | TLS, autenticación Entra, rol limitado, firewall | Permisos y auditoría externa deben verificarse |
| **TB3** Auth ↔ lógica de negocio | Identidad, rol y estado validados | T-P2-01, T-P2-15, T-P2-16, T-P2-17 | Validación previa y comprobación local activa | Acumulación de grupos y BFLA |

P2 solo escucha en `127.0.0.1`; no existe un tramo a través de proxy en el modelo actual.

---

## 6. Priorización y plan de tratamiento

### 6.1 Riesgos críticos y altos

| ID | Riesgo | Tratamiento recomendado | Prioridad |
|---|---|---|---|
| T-P2-08 | IDOR/BOLA en pacientes y notas | Automatizar pruebas BOLA entre pacientes asignados y no asignados para cada rol. | 1 |
| T-P2-15 | BFLA/funciones por otro rol | Mantener matriz rol × endpoint y probar 403 en todas las combinaciones no permitidas. | 1 |
| T-P2-18 | Colusión administrador-médico | Alertar asignaciones nuevas y evaluar aprobación por segundo actor. | 2 |
| T-U-01/T-IDP-01 | Robo de credenciales y phishing | Confirmar MFA y acceso condicional; capacitar al equipo. | 2 |
| T-U-02 | Acceso tras baja local | Procedimiento obligatorio de baja local y consideración de vida corta del token. | 2 |
| T-P1-01 | Robo de token en el cliente | CSP estricta, sin scripts externos y análisis de dependencias. | 2 |
| T-P3-01 | Compromiso de sesión de desarrollo | Identidades individuales, cifrado de disco y revocación de sesiones. | 2 |
| T-D1-03 | Exposición de SQL | Revisar firewall y retirar reglas/IP innecesarias. | 2 |
| T-D1-06 | Pausa de la base | Aceptar para laboratorio y documentar reanudación. | 3 |
| T-D2-01/T-F06-03 | Fuga en logs | Detectar secretos, revisar patrones y redactar `Authorization`. | 2 |
| T-P2-19/T-F03-01 | HTTP local expuesto | Mantener el laboratorio aislado y datos ficticios; no usar con datos reales ni red pública. | 1 |

### 6.2 Riesgos medios relevantes

| ID | Tratamiento recomendado |
|---|---|
| T-P2-12/T-P2-13 | Mantener un solo worker en laboratorio y considerar un limitador distribuido solo si se implementa un despliegue real. |
| T-P2-07/T-D1-02 | Activar SQL Auditing hacia un destino externo al backend. |
| T-P1-05 | Ejecutar SCA para Dart/Python en CI. |
| T-P1-06 | Evaluar claves de idempotencia para altas y cambios. |
| T-F05-01 | Confirmar `Encrypt=yes` y `TrustServerCertificate=no`. |
| T-D1-05 | Antes de usar datos reales, evaluar requisitos legales con asesoría. |

### 6.3 Riesgos aceptados para el laboratorio

Se aceptan temporalmente, con datos ficticios: logs volátiles de consola, Swagger accesible, pausa de la base gratuita y falta de redundancia.

Se acepta temporalmente el uso de HTTP directo entre P1 y P2 en `localhost` (T-P2-19/T-F03-01), con riesgo residual Alto (6), porque no existe cifrado de ese tramo. No es aceptable si se usa una red compartida, datos reales o un despliegue público.

Ningún riesgo aceptado sigue siendo válido fuera del laboratorio.

---

## 7. Trazabilidad con pruebas de seguridad

| Verificación | Amenazas que cubre | Herramienta o método |
|---|---|---|
| Pruebas unitarias de JWT | T-P2-01, T-P2-02, T-F02-02 | `pytest` |
| Matriz rol × endpoint | T-P2-15, T-P2-16, T-P2-17 | `pytest` con tokens simulados |
| Acceso BOLA entre pacientes | T-P2-08 | `pytest`, DAST manual, pentesting |
| Concurrencia de notas y citas | T-P2-05, T-P2-14 | Pruebas de concurrencia contra Azure |
| Inyección SQL y validación | T-P2-03, T-P2-04, T-F05-02 | SAST, DAST |
| Dependencias vulnerables | T-P1-05 | `pip-audit`, `dart pub outdated` |
| Secretos en el repositorio | T-P3-04, T-D2-01 | `gitleaks` o `trufflehog` |
| CORS, cabeceras y límites | T-P2-11, T-P2-12, T-F04-01 | ZAP y `curl` |
| Logs en busca de secretos/datos | T-D2-01, T-F06-02, T-F06-03 | Revisión manual |
| Firewall y permisos SQL | T-D1-01, T-D1-03, T-P3-03 | Azure Portal y `sys.database_permissions` |
| P2 no accesible fuera de loopback | T-P2-19, T-F03-01 | `ss -ltn`/`netstat`; probar desde otra máquina |
| JWKS y caché | T-F07-01, T-F07-02 | `pytest` con JWKS simulado |
| Redirects y CORS actuales | T-P1-02, T-P2-11, T-F01-01 | Revisar Entra y `CORS_ORIGINS` |
