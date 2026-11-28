# 001 · Plan técnico

## Base de datos (SQL Server / Azure SQL)

- Esquemas `cat`, `venta`, `aud`, `seg`, `lab`.
- Inventario de cupos: una fila por asiento y salida; sobre ella se toman los bloqueos.
- **R1:** índice único filtrado `UX_DetalleReserva_CupoActivo (SalidaId, NumeroAsiento) WHERE LiberadaUtc IS NULL`
  más `UPDLOCK` en `venta.usp_CrearReserva`, tomando los asientos en orden ascendente (evita deadlocks).
- **R3:** `venta.usp_ExpirarReserva`, llamado antes de mostrar el mapa y antes de reservar (expiración perezosa);
  en local también por el Programador de tareas (SQL Express no tiene SQL Agent).
- **R4:** un rol por perfil y un usuario técnico por rol (`app_web`, `app_boleteria`, …); acceso solo por procedimientos.
- **R5:** trigger de auditoría; el usuario real llega por `SESSION_CONTEXT(N'usuario')`.

## Lógica (ReservasMolina.Core)

- `ReservaService` valida (máximo 2 asientos) y aplica `PoliticaReintento` ante el error 1205.
- Errores de SQL traducidos a excepciones de negocio (`ErroresSql`).

## Web (ReservasMolina.Web)

- Razor Pages en tres capas; autenticación por cookie con políticas Venta, Boletería y Supervisión.
- Claves con PBKDF2-SHA512 y bloqueo tras 5 intentos fallidos.

## Despliegue

Contenedor en Vercel (plan Hobby) y base en Azure SQL (Chile Central, nivel Básico).
