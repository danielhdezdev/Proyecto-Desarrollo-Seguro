# Diagrama de Flujo de Datos (DFD) y Límites de Confianza

**Proyecto:** Sistema de Expedientes Clínicos  
**Responsable:** Integrante 4 (Seguridad y DevSecOps)  
**Fecha:** 11 de Noviembre de 2026  
**Estado del Backend:** FastAPI + Microsoft Entra ID (OIDC/PKCE) + Azure SQL (`clinica-db`)

---

## 1. Inventario de Componentes del DFD

### A. Entidades Externas (Actores)
1. **Médico (`Clinica-Medicos`):** Usuario que gestiona citas, expedientes y notas clínicas de sus pacientes asignados.
2. **Recepción (`Clinica-Recepcion`):** Usuario que gestiona datos de contacto de pacientes y la agenda de citas.
3. **Administrador de App (`Clinica-AdminApp`):** Usuario que gestiona asignaciones médico-paciente y el estado local de cuentas.
4. **Auditor (`Clinica-Auditores`):** Usuario que consulta logs de eventos y metadatos de auditoría.
5. **Microsoft Entra ID (IdP):** Proveedor de identidad cloud externo que valida credenciales, aplica MFA y emite tokens JWT (OIDC/PKCE).

### B. Procesos
* **P1: Flutter Web App (Frontend - Local Port 3000):** Cliente SPA que ejecuta la lógica de presentación, captura entradas de usuario e inicia el flujo PKCE.
* **P2: FastAPI Application (Backend - Local Port 8000):** API REST que recibe peticiones, valida JWT/grupos de Entra ID, aplica RBAC, valida entradas y ejecuta lógica de negocio.
* **P3: Azure CLI (Runtime Session):** Sesión de desarrollo local que autentica la conexión a Azure SQL mediante la identidad del desarrollador (`.dev`).

### C. Almacenes de Datos (Data Stores)
* **D1: Azure SQL Database (`clinica-db`):** Almacén relacional cloud con migración 007 aplicada. Almacena pacientes, citas, notas clínicas, historial de correcciones y logs de auditoría.
* **D2: Logs de Aplicación / Consola FastAPI:** Almacén local temporal de registros de eventos en runtime.

### D. Flujos de Datos
* **F01 (OIDC/PKCE Auth Request/Response):** Intercambio de autenticación entre Flutter Web / Browser y Microsoft Entra ID.
* F02 (JWT Access Token):** Retorno de Access Token con firma y claims de grupos hacia el cliente.
* **F03 (API Requests REST / Bearer Token):** Peticiones HTTPS con cabecera `Authorization: Bearer <token>` desde Flutter Web a FastAPI.
* **F04 (API Responses JSON):** Respuestas REST formateadas desde FastAPI a Flutter Web.
* F05 (Consultas SQL con TLS / Token Entra):** Consultas SQL parametrizadas cifradas en tránsito entre FastAPI y Azure SQL Database (`clinic_backend` role).
* **F06 (Registros de Auditoría/Eventos):** Escritura de eventos de seguridad y errores en `D1` y `D2`.

---

## 2. Diagrama de Flujo de Datos (Representación Textual / Mermaid)

```mermaid
graph TD
    %% Entidades Externas
    subgraph Boundary_User [Entorno de Usuario / Navegador]
        U1[Médico / Recepción / Admin / Auditor]
    end

    subgraph Boundary_IdP [Servicios de Identidad Cloud]
        ENTRA[Microsoft Entra ID<br/>IdP OIDC / PKCE]
    end

    %% Entorno Local
    subgraph Boundary_Local [Entorno Local de Ejecución]
        P1[P1: Flutter Web App<br/>Port 3000]
        P2[P2: FastAPI Backend<br/>Port 8000]
        AZCLI[P3: Azure CLI Session<br/>Identity .dev]
    end

    %% Cloud Storage
    subgraph Boundary_Azure [Servicios Azure Cloud]
        D1[(D1: Azure SQL Database<br/>clinica-db / West US 3)]
    end

    %% Flujos
    U1 -->|Credenciales + MFA| ENTRA
    ENTRA -->|F02: Access Token JWT| P1
    U1 -->|Interacción UI| P1
    P1 -->|F03: API REST HTTP + Bearer JWT| P2
    P2 -->|F04: Respuestas JSON / Errores| P1
    
    AZCLI -.->|Autentica servicio| P2
    P2 -->|F05: SQL / TLS / Entra Token| D1
    D1 -->|Resultados SQL| P2
    P2 -->|F06: Events & Logs| D2[(D2: Console / Event Logs)]

    %% Límites de Confianza
    style Boundary_User stroke:#f9f,stroke-width:2px,stroke-dasharray: 5 5
    style Boundary_IdP stroke:#05c,stroke-width:2px,stroke-dasharray: 5 5
    style Boundary_Local stroke:#ff9,stroke-width:2px,stroke-dasharray: 5 5
    style Boundary_Azure stroke:#0a0,stroke-width:2px,stroke-dasharray: 5 5
```

---

## 3. Límites de Confianza (Trust Boundaries)

1. **Límite TB1 (Navegador ↔ IdP / Backend):** Delimita el entorno no controlado del cliente (Flutter Web en navegador) con los endpoints de autenticación de Entra ID y los endpoints de FastAPI. Todo dato proveniente de TB1 es no confiable.
2. **Límite TB2 (Aplicación Local FastAPI ↔ Azure SQL Cloud):** Delimita la ejecución local del backend con la base de datos alojada en la nube de Azure (conexión SQL/TLS sobre Internet).
3. **Límite TB3 (Módulo Auth FastAPI ↔ Lógica de Negocio):** Límite interno donde se valida la firma, vigencia y `roles/groups` del JWT antes de autorizar el acceso a la lógica de expedientes y la base de datos.

---

## 4. Matriz Inicial de Amenazas por Componente (STRIDE)

| ID | Componente / Flujo | Categoría STRIDE | Descripción de la Amenaza | Control de Seguridad Implementado / Requerido |
|---|---|---|---|---|
| **T1** | P1 (Flutter Web) / F03 | **Spoofing** | Suplantación de identidad mediante fuga o reutilización de Access Token JWT. | Validación de firma, emisor, audiencia y expiración del JWT en P2 (`GET /auth/me`). Uso de PKCE en OAuth. |
| **T2** | P2 (FastAPI) / F05 | **Tampering** | Inyección SQL (SQLi) modificando consultas hacia la base de datos de pacientes. | Uso estricto de SQL parametrizado (ORM/Query Builder) y principio de menor privilegio con el rol `clinic_backend`. |
| **T3** | P2 (FastAPI) | **Elevation of Privilege** | Un usuario con rol `Clinica-Recepcion` intenta consultar notas médicas modificando endpoints en API. | Validación de grupo Entra + comprobación de asignación estricta médico-paciente en cada función del backend (RBAC local + token). |
| **T4** | D1 (Azure SQL) | **Information Disclosure** | Acceso directo no autorizado a Azure SQL debido a la regla de firewall activa `0.0.0.0/0` (Temporal-desarrollo). | Autenticación Entra-only obligatoria en SQL. *Acción pendiente DevSecOps:* Exigir restricción por IP antes del despliegue final. |
| **T5** | F06 / D2 (Logs) | **Information Disclosure** | Exposición involuntaria de datos clínicos (PHI), tokens JWT o secretos dentro de los logs del backend. | Sanitización activa en FastAPI. `AUDIT_FAILURE_EVENTS_ENABLED` activo sin registrar contenido de notas ni tokens. |
| **T6** | P2 (FastAPI) | **Denial of Service** | Sobrecarga de peticiones HTTP a la API REST. | Rate limiting configurado a nivel de FastAPI (`RATE_LIMIT_PER_MINUTE=120`). |

---

## 5. Próximos Pasos para DevSecOps (Integrante 4)

1. **SAST & SCA:** Configurar workflows en GitHub Actions para ejecutar `bandit -r backend/` y `pip-audit -r backend/requirements.txt`.
2. **DAST Autenticado:** Configurar OWASP ZAP capturando el token JWT de la cuenta `fabricio.medico` para evaluar los endpoints `/patients` y `/notes`.
3. **Pentesting Manual:** Probar vulnerabilidad de IDOR intentando acceder al paciente asignado a otro médico (ej. cambiando el UUID de Ana al paciente de otro doctor).
4. **Verificación de Regla de Firewall SQL:** Coordinar con Dany para eliminar la regla `0.0.0.0/0` al concluir la fase de desarrollo.