# Diagrama de Flujo de Datos (DFD) y Límites de Confianza

**Proyecto:** Sistema de Expedientes Clínicos  
**Responsable:** Integrante 4 (Seguridad y DevSecOps)  
**Fecha:** 11 de noviembre de 2026  
**Versión:** 1.2 (estado actual del proyecto)  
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
* **P1: Flutter Web App (Frontend, puerto local 3000):** Cliente SPA. Su código se descarga del servidor local pero **se ejecuta en el navegador del usuario**, por lo que se ubica dentro del límite del navegador.
* **P2: FastAPI Application (Backend, `127.0.0.1:8000`):** API REST que recibe peticiones directamente desde P1, valida JWT/grupos de Entra ID, aplica RBAC, valida entradas y ejecuta lógica de negocio. Escucha solo en loopback.
* **P3: Azure CLI (Runtime Session):** Sesión de desarrollo local que autentica la conexión a Azure SQL mediante la identidad del desarrollador (`.dev`).

### C. Almacenes de Datos (Data Stores)
* **D1: Azure SQL Database (`clinica-db`):** Almacén relacional cloud con migración 007 aplicada. Almacena pacientes, citas, notas clínicas, historial de correcciones y logs de auditoría.
* **D2: Logs de Aplicación / Consola FastAPI:** Almacén local temporal de registros de eventos en runtime. Solo recibe diagnósticos mínimos (ver F06-C); no es la fuente de auditoría.

### D. Flujos de Datos
* **F01 (OIDC/PKCE Auth Request/Response):** Intercambio de autenticación entre Flutter Web / Browser y Microsoft Entra ID sobre HTTPS: solicitud de autorización con `code_challenge`, retorno del código de autorización por redirección y canje del código con `code_verifier`.
* **F02 (JWT Access Token):** Retorno de Access Token con firma y claims de grupos hacia el cliente.
* **F03 (API Requests REST / Bearer Token):** Peticiones HTTP desde Flutter Web hacia FastAPI, con cabecera `Authorization: Bearer <token>` y datos de la API. El desarrollo actual usa `http://localhost:8000`; no hay terminación TLS entre el navegador y FastAPI.
* **F04 (API Responses JSON):** Respuestas REST JSON de FastAPI hacia Flutter Web por HTTP. Incluyen datos clínicos según la autorización y las reglas de acceso.
* **F05 (Consultas SQL con TLS / Token Entra):** Consultas SQL parametrizadas cifradas en tránsito entre FastAPI y Azure SQL Database (rol `clinic_backend`).
* **F05-R (Resultados SQL):** Resultados de las consultas de F05, de Azure SQL hacia FastAPI, cifrados con TLS.
* **F06 (Registros de Auditoría):** Escritura de eventos de auditoría en **D1**, confirmada en la misma transacción que la operación auditada.
* **F06-C (Diagnóstico a consola):** Escritura de mensajes mínimos de error o de rechazo no registrable en D1 hacia **D2**. No incluye tokens ni contenido clínico.
* **F07 (JWKS):** Descarga por P2 de las claves públicas de firma de Microsoft Entra ID para validar la firma RS256 de los JWT.

---

## 2. Diagrama de Flujo de Datos (Representación Textual / Mermaid)

```mermaid
graph LR
    subgraph Boundary_User [Entorno de Usuario / Navegador]
        direction TB
        U1[Médico / Recepción / Admin / Auditor]
        P1[P1: Flutter Web App<br/>Port 3000]
    end

    subgraph Boundary_IdP [Servicios de Identidad Cloud]
        ENTRA[Microsoft Entra ID<br/>IdP OIDC / PKCE]
    end

    subgraph Boundary_Local [Entorno Local de Ejecución]
        P2[P2: FastAPI Backend<br/>127.0.0.1:8000]
        AZCLI[P3: Azure CLI Session<br/>Identity .dev]
        D2[(D2: Console / Event Logs)]
    end

    subgraph Boundary_Azure [Servicios Azure Cloud]
        D1[(D1: Azure SQL Database<br/>clinica-db / West US 3)]
    end

    U1 -->|Credenciales + MFA| ENTRA
    U1 -->|Interacción UI| P1
    P1 <-->|"F01: Auth Request + PKCE (HTTPS)"| ENTRA
    ENTRA -->|"F02: Access Token JWT"| P1
    ENTRA <-->|"F07: JWKS (HTTPS)"| P2

    P1 <-->|"F03 / F04: HTTP + Bearer JWT, JSON"| P2

    AZCLI -.->|Autentica servicio| P2
    P2 <-->|"F05 / F05-R: SQL, TLS, Entra Token"| D1
    P2 -->|"F06: Auditoría (misma transacción)"| D1
    P2 -->|"F06-C: Diagnóstico mínimo"| D2

    style Boundary_User stroke:#f9f,stroke-width:2px,stroke-dasharray: 5 5
    style Boundary_IdP stroke:#05c,stroke-width:2px,stroke-dasharray: 5 5
    style Boundary_Local stroke:#ff9,stroke-width:2px,stroke-dasharray: 5 5
    style Boundary_Azure stroke:#0a0,stroke-width:2px,stroke-dasharray: 5 5
```

---

## 3. Límites de Confianza (Trust Boundaries)

1. **Límite TB1 (Navegador ↔ Servicios externos):** Delimita el navegador Flutter Web de Microsoft Entra ID y de la API FastAPI. La autenticación y la descarga de JWKS usan HTTPS con Entra. En el entorno local actual, las peticiones del navegador a FastAPI usan HTTP en `localhost`; no hay proxy TLS ni certificados HTTPS para ese tramo.
2. **Límite TB2 (Aplicación Local FastAPI ↔ Azure SQL Cloud):** Delimita la ejecución local del backend con la base de datos alojada en la nube de Azure (conexión SQL/TLS sobre Internet).
3. **Límite TB3 (Módulo Auth FastAPI ↔ Lógica de Negocio):** Límite interno donde se valida la firma, vigencia y `roles/groups` del JWT antes de autorizar el acceso a la lógica de expedientes.

P2 escucha solo en `127.0.0.1`, por lo que el servicio no está destinado a recibir conexiones directas desde la red local. El uso de loopback no cifra el tráfico HTTP; un proceso con acceso al equipo puede tener otras oportunidades de observarlo o interferir con él.

---

## 4. Decisiones de Diseño

### 4.1 Comunicación entre navegador y backend
* **Estado actual:** Flutter Web se comunica directamente con FastAPI mediante HTTP en el entorno local (`localhost`). No se ha implementado un proxy inverso, terminación TLS ni certificados HTTPS para este flujo.
* **Riesgo conocido:** HTTP no cifra el token Bearer ni los datos enviados en las peticiones/respuestas. El uso de loopback limita el acceso desde otros equipos, pero no protege frente a procesos locales con acceso al equipo. El sistema es para laboratorio y datos ficticios; no debe exponerse a una red ni utilizarse con datos reales.
* **CORS:** Los orígenes permitidos deben corresponder al frontend local y mantenerse restringidos a los orígenes configurados.

### 4.2 Destino de F06 (auditoría)
* **Decisión:** F06 escribe en **D1**; D2 queda como respaldo de diagnóstico (F06-C).
* **Justificación de seguridad:**
  1. `GET /audit/events` (rol Auditor) lee los eventos desde SQL.
  2. Se confirman en la misma transacción que la mutación, de modo que no puede existir una operación sin su evento.
  3. El rol SQL del backend no puede editar ni borrar eventos; los logs de consola son volátiles y modificables por cualquiera con acceso al equipo.
* **Para la primera iteración:** D2 se mantiene porque la propia API necesita un mensaje mínimo cuando SQL no está disponible y no se puede guardar un rechazo.

### 4.3 Configuración de P2
* P2 debe escuchar solo en `127.0.0.1`, tal como indica el comando de arranque del README.
* No se deben confiar cabeceras reenviadas como `X-Forwarded-For` para identificar clientes: no hay un proxy de confianza delante de P2 en el estado actual. El limitador local usa la dirección que observa directamente la aplicación.

---

## 5. Registro de Cambios

| Versión | Cambio |
|---|---|
| 1.0 → 1.1 | Se incluyeron los flujos F01/F02, se aclaró la ubicación de P1, se corrigió el destino de F06, se identificó F05-R y se agregó F07 (JWKS). La versión 1.1 también describía un proxy TLS futuro. |
| 1.1 → 1.2 | Se ajustó el DFD al estado actual: se eliminó P4, los flujos F03/F04 ahora representan HTTP directo entre P1 y P2, y se retiraron los tramos y decisiones que dependían del proxy TLS. Se conserva explícitamente que no hay terminación TLS entre navegador y backend. |

---
