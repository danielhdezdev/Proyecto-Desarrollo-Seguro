# Diagrama de Flujo de Datos (DFD) y Límites de Confianza

**Proyecto:** Sistema de Expedientes Clínicos  
**Responsable:** Integrante 4 (Seguridad y DevSecOps)  
**Fecha:** 11 de Noviembre de 2026  
**Versión:** 1.1 (ver sección 5, registro de cambios)  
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
* **P1: Flutter Web App (Frontend, puerto local 3000):** Cliente SPA. Su código se descarga del servidor local pero **se ejecuta en el navegador del usuario**, por lo que se ubica dentro del límite del navegador. Ejecuta la lógica de presentación, captura entradas de usuario e inicia el flujo PKCE.
* **P2: FastAPI Application (Backend, `127.0.0.1:8000`):** API REST que recibe peticiones, valida JWT/grupos de Entra ID, aplica RBAC, valida entradas y ejecuta lógica de negocio. Escucha **solo en loopback**; no es accesible directamente desde la red.
* **P3: Azure CLI (Runtime Session):** Sesión de desarrollo local que autentica la conexión a Azure SQL mediante la identidad del desarrollador (`.dev`).
* **P4: Proxy TLS (puerto local 8443):** Termina TLS entre el navegador y P2 y reenvía las peticiones a P2 por loopback. Implementación recomendada: proxy inverso local (por ejemplo Caddy o nginx) con certificado de una CA local de desarrollo (mkcert) o autofirmado. Alternativa: túnel ngrok (ver sección 4).

### C. Almacenes de Datos (Data Stores)
* **D1: Azure SQL Database (`clinica-db`):** Almacén relacional cloud con migración 007 aplicada. Almacena pacientes, citas, notas clínicas, historial de correcciones y logs de auditoría.
* **D2: Logs de Aplicación / Consola FastAPI:** Almacén local temporal de registros de eventos en runtime. Solo recibe diagnósticos mínimos (ver F06-C); no es la fuente de auditoría.

### D. Flujos de Datos
* **F01 (OIDC/PKCE Auth Request/Response):** Intercambio de autenticación entre Flutter Web / Browser y Microsoft Entra ID sobre HTTPS: solicitud de autorización con `code_challenge`, retorno del código de autorización por redirección, y canje del código con `code_verifier`.
* **F02 (JWT Access Token):** Retorno de Access Token con firma y claims de grupos hacia el cliente.
* **F03 (API Requests REST / Bearer Token):** Peticiones **HTTPS (TLS)** con cabecera `Authorization: Bearer <token>` desde Flutter Web hacia P4.
* **F03-P (Reenvío P4 → P2):** Misma petición reenviada por HTTP sobre loopback (`127.0.0.1`), sin salir del equipo.
* **F04 (API Responses JSON):** Respuestas REST formateadas desde P4 hacia Flutter Web sobre **HTTPS (TLS)**.
* **F04-P (Respuesta P2 → P4):** Respuesta de FastAPI hacia el proxy por loopback.
* **F05 (Consultas SQL con TLS / Token Entra):** Consultas SQL parametrizadas cifradas en tránsito entre FastAPI y Azure SQL Database (`clinic_backend` role).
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
        P4[P4: Proxy TLS<br/>Port 8443]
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

    P1 <-->|"F03 / F04: HTTPS + Bearer JWT, JSON"| P4
    P4 <-->|"F03-P / F04-P: HTTP loopback"| P2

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

1. **Límite TB1 (Navegador ↔ IdP / Proxy TLS):** Delimita el entorno no controlado del cliente (Flutter Web en navegador) con los endpoints de autenticación de Entra ID y con el punto de entrada HTTPS del backend (P4). Todo dato proveniente de TB1 es no confiable. El cruce de TB1 hacia el backend siempre ocurre sobre TLS (F03, F04).
2. **Límite TB2 (Aplicación Local FastAPI ↔ Azure SQL Cloud):** Delimita la ejecución local del backend con la base de datos alojada en la nube de Azure (conexión SQL/TLS sobre Internet).
3. **Límite TB3 (Módulo Auth FastAPI ↔ Lógica de Negocio):** Límite interno donde se valida la firma, vigencia y `roles/groups` del JWT antes de autorizar el acceso a la lógica de expedientes y la base de datos.

El tramo P4 → P2 (F03-P, F04-P) ocurre dentro de `Boundary_Local` y no cruza un límite, siempre que P2 escuche solo en `127.0.0.1`. Si P2 se expusiera a otra interfaz, ese tramo pasaría a ser un cruce de TB1 sin cifrar.

---

## 4. Decisiones de Diseño

### 4.1 Cifrado en tránsito entre navegador y backend (P4)
* **Decisión:** el tráfico F03/F04 debe viajar cifrado con TLS aun en el entorno de laboratorio. Los tokens Bearer y los datos clínicos no deben circular en claro.
* **Opción recomendada:** proxy inverso local (P4) con certificado emitido por una CA local de desarrollo (mkcert) o autofirmado. Los datos permanecen en el equipo y no se añade ningún tercero. Con certificado autofirmado, hay que instalarlo como confiable en el navegador; no se debe habituar al equipo a aceptar advertencias de certificado.
* **Opción alternativa (ngrok):** el túnel termina TLS en la infraestructura de ngrok, que es un tercero, y expone la API a Internet. Aparece un cuarto límite de confianza (TB4: equipo local ↔ servicio ngrok). Solo es aceptable con datos ficticios y con restricciones de acceso configuradas en el túnel.
* **Consecuencias de configuración:** el origen de Flutter y la API cambian a `https`, por lo que hay que actualizar `CORS_ORIGINS`, las redirecciones registradas en Entra (SPA y `/docs/oauth2-redirect`) y las URL de `docs/FRONTEND_API.md` y del README. Este documento solo define el diseño; esos cambios no están aplicados.

### 4.2 Destino de F06 (auditoría)
* **Decisión:** F06 escribe en **D1**; D2 queda como respaldo de diagnóstico (F06-C).
* **Justificación de seguridad:**
  1. `GET /audit/events` (rol Auditor) lee los eventos desde SQL.
  2. Se confirman en la misma transacción que la mutación, de modo que no puede existir una operación sin su evento.
  3. El rol SQL del backend no puede editar ni borrar eventos; los logs de consola son volátiles y modificables por cualquiera con acceso al equipo.
* **Para la primera iteración:** D2 se mantiene porque la propia API necesita un mensaje mínimo cuando SQL no está disponible y no se puede guardar un rechazo.

### 4.3 Configuración de P2 detrás del proxy
* P2 debe escuchar solo en `127.0.0.1` (ya contemplado en el comando de arranque del README).
* Si P2 usa la IP del cliente (limitador de solicitudes o auditoría), debe leerla de las cabeceras reenviadas por P4 y aceptarlas únicamente desde el proxy. De lo contrario, todas las solicitudes aparecerán con la IP `127.0.0.1`.

---

## 5. Registro de Cambios (v1.0 → v1.1)

| Inconsistencia detectada | Corrección |
|---|---|
| F01 estaba en el inventario pero no en el diagrama. | Se dibujan los tres pasos de F01 y F02 en el diagrama. |
| F03 aparecía como HTTP en el diagrama y HTTPS en el inventario. | Se añade P4 (Proxy TLS). F03 y F04 son HTTPS; el tramo a P2 es F03-P / F04-P por loopback. |
| F06 se describía hacia D1 y D2, pero el diagrama solo mostraba D2. | F06 hacia D1 (auditoría) y F06-C hacia D2 (diagnóstico). Ver 4.2. |
| D2 estaba fuera de todo límite de confianza. | D2 se ubica en `Boundary_Local`. |
| El flujo de resultados SQL no tenía identificador. | Se nombra **F05-R**. |
| P1 se ubicaba en el entorno local, aunque se ejecuta en el navegador. | P1 pasa a `Boundary_User`. |
| Formato de negritas perdido en F02 y F05. | Corregido. |
| Faltaba la descarga de claves de firma que P2 necesita para validar JWT. | Se agrega **F07 (JWKS)**. |
