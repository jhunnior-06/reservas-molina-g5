# Arquitectura de la solución

Sistema de reservas de asientos para las salidas Ayacucho–Lima de Transportes Molina Perú (Huamanga).
Proyecto final del curso IS-382 Gestión de Entornos de Bases de Datos, UNSCH, Grupo 5.
Especialización: **concurrencia, aislamiento, bloqueos y deadlocks**.

## 1. Tipo de arquitectura

Es una arquitectura **web de tres capas** con despliegue **híbrido**:

| Capa | Componente | Responsabilidad |
|---|---|---|
| Presentación | `ReservasMolina.Web` (ASP.NET Core Razor Pages) | Pantallas, inicio de sesión, autorización por perfil y mensajes al usuario |
| Lógica de negocio | `ReservasMolina.Core` | Validaciones, casos de uso, reintento ante el error 1205 y escenarios del laboratorio |
| Acceso a datos | `ReservasMolina.Data` (ADO.NET, `Microsoft.Data.SqlClient`) | Conexión por perfil, `SESSION_CONTEXT`, llamadas a vistas y procedimientos, y traducción de errores |
| Datos | SQL Server: `SistemaReservasMolina` | Integridad, transacciones, bloqueos, seguridad y auditoría |

Las reglas críticas viven en SQL Server: el asiento único, los bloqueos en orden fijo, el "todo o nada" y la auditoría.
Así se cumplen con cualquier cliente, sea la web, SSMS u otra aplicación.

## 2. Diagrama de arquitectura

```mermaid
flowchart LR
    U1[Boletería] --> W
    U2[Cliente web] --> W
    U3[Supervisión] --> W
    subgraph W[Aplicación web ASP.NET Core]
        P[Presentación<br/>Razor Pages] --> N[Lógica de negocio<br/>Core]
        N --> D[Acceso a datos<br/>ADO.NET]
    end
    D -- TDS cifrado, usuario SQL por perfil --> S[(SQL Server<br/>SistemaReservasMolina<br/>cat · venta · aud · seg · lab)]
    S --> A[(Archivos MDF / LDF<br/>y copias de respaldo)]
```

## 3. Diagrama de despliegue

```mermaid
flowchart TB
    subgraph Internet
        N1[Navegador]
    end
    subgraph Vercel[Vercel · Container runtime]
        C[Contenedor Docker<br/>aspnet:10.0<br/>ReservasMolina.Web]
    end
    subgraph Azure[Microsoft Azure]
        SQ[(Azure SQL Database<br/>SistemaReservasMolina)]
    end
    subgraph Lab[Laboratorio local · Windows]
        SSMS[SSMS + scripts de prueba]
        EX[(SQL Server Express<br/>SistemaReservasMolina)]
        BK[(Disco de respaldos<br/>C:\RespaldosIS382)]
        TS[Programador de tareas<br/>expiración y respaldos]
    end
    N1 -- HTTPS 443 --> C
    C -- TCP 1433, Encrypt=True --> SQ
    SSMS --> EX
    TS --> EX
    EX --> BK
```

- **Nube:** la web publicada en Vercel se conecta a Azure SQL Database.
- **Local:** las pruebas de concurrencia en SSMS, el respaldo con restauración y el mantenimiento se hacen en SQL Server Express.
  La misma aplicación también puede ejecutarse en local contra Express.
- Los dos entornos usan los mismos scripts: `database/01…09` en local y `database/azure/instalar_azure.sql` en Azure.

## 4. Flujo de la operación crítica: retener asientos

```mermaid
sequenceDiagram
    actor U as Usuario (boletería o web)
    participant P as Razor Page Salidas/Mapa
    participant S as ReservaService (Core)
    participant R as ReservasRepositorio (Data)
    participant DB as SQL Server
    U->>P: Elige asientos 12 y 13 y pasajeros
    P->>S: CrearAsync(solicitud)
    S->>S: Valida 1–2 asientos distintos y pasajeros
    S->>R: ExpirarVencidasAsync() (conexión app_tareas)
    R->>DB: EXEC venta.usp_ExpirarReserva
    S->>R: CrearAsync() dentro de la política de reintento
    R->>DB: Abre la conexión del perfil + sp_set_session_context 'usuario'
    R->>DB: EXEC venta.usp_CrearReserva
    DB->>DB: BEGIN TRAN · UPDLOCK asiento 12 → UPDLOCK asiento 13
    DB->>DB: Revalida la salida, los pasajeros y la disponibilidad
    DB->>DB: INSERT Reserva + DetalleReserva · el trigger audita
    alt todo correcto
        DB-->>R: COMMIT · @ReservaId, @VenceUtc
        R-->>P: ReservaCreada
        P-->>U: "Reserva registrada, confírmela antes de las HH:mm"
    else asiento ocupado (50001)
        DB-->>R: ROLLBACK · THROW 50001
        R-->>P: AsientoNoDisponibleException
        P-->>U: Mensaje claro y mapa actualizado
    else víctima de deadlock (1205)
        DB-->>R: Error 1205
        R-->>S: DeadlockException → se reintenta (hasta 3 veces)
    end
```

## 5. Seguridad de la arquitectura

| Aspecto | Cómo se resuelve |
|---|---|
| Autenticación | Inicio de sesión propio contra `seg.UsuarioApp`. Las claves se guardan con PBKDF2-SHA512 (100 000 iteraciones y sal) y la cuenta se bloquea 15 minutos tras 5 intentos fallidos. Se usa una cookie `HttpOnly` y `SameSite=Lax`. |
| Autorización | Hay políticas por perfil en la web (Venta, Boletería, Supervisión) **y** roles en SQL Server. Aunque la web fallara, la base rechaza lo que el perfil no puede hacer. |
| Mínimo privilegio | Cada perfil se conecta con su propio usuario de SQL (`app_boleteria`, `app_web`, `app_supervision`, más `app_auth`, `app_laboratorio` y `app_tareas`), que solo tiene permisos sobre vistas y procedimientos, nunca sobre tablas. |
| Identidad del usuario final | La aplicación envía el usuario con `sp_set_session_context` en modo de solo lectura. Los procedimientos lo usan para "solo tus reservas" y para la auditoría. |
| Protección de credenciales | Las cadenas de conexión están en variables de entorno (Vercel) o en *user-secrets* (local), nunca en el repositorio. La conexión va cifrada (`Encrypt=True`). |
| Protección de la sesión | Las claves de Data Protection se guardan en `seg.ClaveProteccion`, para que todas las instancias del contenedor puedan descifrar las cookies. |
| Formularios | Tokens antifalsificación (antiforgery), comandos siempre parametrizados y cabeceras `X-Content-Type-Options`, `X-Frame-Options` y `Referrer-Policy`. |

## 6. Justificación, limitaciones y riesgos

**Por qué esta arquitectura:**
- **Tres capas:** cada parte se puede explicar, probar y cambiar por separado, y la lógica crítica no depende de la interfaz.
- **Lógica en SQL Server:** la regla del asiento único debe cumplirse aunque existan varios canales. Solo la base puede garantizarla de forma atómica.
- **ADO.NET en lugar de un ORM:** la especialización exige controlar a mano los bloqueos (`UPDLOCK`) y los niveles de aislamiento.
- **Web en contenedor:** el mismo `Dockerfile` funciona en Vercel, Azure App Service o un servidor propio.

**Limitaciones:**
- Vercel no tiene un entorno propio para .NET; se usa su ejecución de contenedores con Docker.
- En la nube no hay una tarea cada minuto en el plan gratuito, así que la expiración se ejecuta antes de mostrar el mapa y antes de reservar.
- Azure SQL no permite `BACKUP TO DISK`. Allí los respaldos son automáticos, y la política RPO/RTO del informe se demuestra en el entorno local.
- Azure SQL activa `READ_COMMITTED_SNAPSHOT` por defecto. Las demostraciones de bloqueo usan `READCOMMITTEDLOCK` para que el comportamiento sea el mismo que en Express.

**Riesgos y mitigación:**

| Riesgo | Mitigación |
|---|---|
| El firewall de Azure SQL debe aceptar conexiones de Vercel, que usa IP dinámicas | Contraseñas robustas, conexión cifrada, usuarios con permisos mínimos y regla de firewall solo durante la demostración |
| Latencia entre Vercel y Azure | Transacciones cortas y consultas sobre vistas indexadas |
| Pérdida de sesiones al escalar a varias instancias | Claves de Data Protection compartidas en la base |
| Contraseñas de demostración publicadas en el repositorio | Cambiarlas antes de publicar con `dotnet run -- hash` y el script 09 |
