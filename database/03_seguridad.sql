/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 03: roles, permisos de mínimo privilegio y usuarios de laboratorio

   Los perfiles solo reciben permisos sobre vistas y procedimientos, nunca
   sobre las tablas. Por encadenamiento de propiedad (todo pertenece a dbo),
   los procedimientos pueden leer y escribir las tablas por ellos.
   ===================================================================== */
USE SistemaReservasMolina;
GO

/* ---------------------------------------------------------------------
   Roles
   --------------------------------------------------------------------- */
IF DATABASE_PRINCIPAL_ID(N'rol_boleteria')   IS NULL CREATE ROLE rol_boleteria   AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'rol_web')         IS NULL CREATE ROLE rol_web         AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'rol_supervision') IS NULL CREATE ROLE rol_supervision AUTHORIZATION dbo;
-- Roles técnicos que usa la aplicación web
IF DATABASE_PRINCIPAL_ID(N'rol_autenticacion') IS NULL CREATE ROLE rol_autenticacion AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'rol_laboratorio')   IS NULL CREATE ROLE rol_laboratorio   AUTHORIZATION dbo;
IF DATABASE_PRINCIPAL_ID(N'rol_tareas')        IS NULL CREATE ROLE rol_tareas        AUTHORIZATION dbo;
GO

/* ---------------------------------------------------------------------
   Permisos
   --------------------------------------------------------------------- */
-- Boletería: consulta cupos, gestiona pasajeros ficticios y tramita reservas
GRANT SELECT  ON venta.v_DisponibilidadSalida TO rol_boleteria;
GRANT SELECT  ON venta.fn_TiempoRestante      TO rol_boleteria;
GRANT EXECUTE ON venta.usp_CrearReserva       TO rol_boleteria;
GRANT EXECUTE ON venta.usp_ConfirmarReserva   TO rol_boleteria;
GRANT EXECUTE ON venta.usp_PagarSaldo         TO rol_boleteria;   -- solo boletería cobra saldos
GRANT EXECUTE ON venta.usp_CancelarReserva    TO rol_boleteria;
GRANT EXECUTE ON venta.usp_ConsultarReserva   TO rol_boleteria;
GRANT EXECUTE ON venta.usp_GestionarPasajero  TO rol_boleteria;
GRANT EXECUTE ON venta.usp_ListarReservas     TO rol_boleteria;
GRANT SELECT  ON venta.v_PasajerosActivos     TO rol_boleteria;

-- Canal web simulado: consulta cupos y gestiona solo sus propias retenciones
GRANT SELECT  ON venta.v_DisponibilidadSalida TO rol_web;
GRANT SELECT  ON venta.fn_TiempoRestante      TO rol_web;
GRANT EXECUTE ON venta.usp_CrearReserva       TO rol_web;
GRANT EXECUTE ON venta.usp_ConfirmarReserva   TO rol_web;
GRANT EXECUTE ON venta.usp_CancelarReserva    TO rol_web;
GRANT EXECUTE ON venta.usp_ConsultarReserva   TO rol_web;
GRANT EXECUTE ON venta.usp_ListarReservas     TO rol_web;
GRANT SELECT  ON venta.v_PasajerosActivos     TO rol_web;   -- solo códigos, sin nombres

-- Supervisión: ocupación y auditoría, sin nombres de pasajeros ni escritura
GRANT SELECT  ON venta.v_DisponibilidadSalida TO rol_supervision;
GRANT SELECT  ON venta.v_OcupacionSalida      TO rol_supervision;
GRANT SELECT  ON aud.v_EventosReserva         TO rol_supervision;

-- Aplicación web: lectura de credenciales (solo hash) y registro de accesos
GRANT EXECUTE ON seg.usp_ObtenerCredencial    TO rol_autenticacion;
GRANT EXECUTE ON seg.usp_RegistrarAcceso      TO rol_autenticacion;
GRANT EXECUTE ON seg.usp_RegistrarCliente     TO rol_autenticacion;
GRANT EXECUTE ON seg.usp_ObtenerMisDatos      TO rol_web;
GRANT EXECUTE ON seg.usp_ActualizarMisDatos   TO rol_web;
GRANT EXECUTE ON seg.usp_ListarClavesProteccion TO rol_autenticacion;
GRANT EXECUTE ON seg.usp_GuardarClaveProteccion TO rol_autenticacion;

-- Aplicación web: página "Laboratorio de concurrencia" (solo el esquema lab)
GRANT EXECUTE ON SCHEMA::lab                  TO rol_laboratorio;
GRANT SELECT  ON venta.v_DisponibilidadSalida TO rol_laboratorio;

-- Aplicación web: expiración de retenciones vencidas
GRANT EXECUTE ON venta.usp_ExpirarReserva     TO rol_tareas;
GO

/* ---------------------------------------------------------------------
   Usuarios de laboratorio (sin inicio de sesión).
   Se usan con EXECUTE AS USER para probar cada perfil (prueba P-05).
   --------------------------------------------------------------------- */
IF DATABASE_PRINCIPAL_ID(N'u_boleteria') IS NULL CREATE USER u_boleteria WITHOUT LOGIN;
IF DATABASE_PRINCIPAL_ID(N'u_web')       IS NULL CREATE USER u_web       WITHOUT LOGIN;
IF DATABASE_PRINCIPAL_ID(N'u_web2')      IS NULL CREATE USER u_web2      WITHOUT LOGIN;
IF DATABASE_PRINCIPAL_ID(N'u_supervisor') IS NULL CREATE USER u_supervisor WITHOUT LOGIN;
GO
ALTER ROLE rol_boleteria   ADD MEMBER u_boleteria;
ALTER ROLE rol_web         ADD MEMBER u_web;
ALTER ROLE rol_web         ADD MEMBER u_web2;
ALTER ROLE rol_supervision ADD MEMBER u_supervisor;
GO

/* ---------------------------------------------------------------------
   Autenticación integrada de Windows (para la aplicación).
   Reemplace MI-PC por el nombre del equipo o del dominio y quite los
   comentarios. Cada cuenta de Windows recibe el rol de su función.
   --------------------------------------------------------------------- */
/*
USE master;
CREATE LOGIN [MI-PC\Boleteria]   FROM WINDOWS;
CREATE LOGIN [MI-PC\WebDemo]     FROM WINDOWS;
CREATE LOGIN [MI-PC\Supervision] FROM WINDOWS;
GO
USE SistemaReservasMolina;
CREATE USER [MI-PC\Boleteria]   FOR LOGIN [MI-PC\Boleteria];
CREATE USER [MI-PC\WebDemo]     FOR LOGIN [MI-PC\WebDemo];
CREATE USER [MI-PC\Supervision] FOR LOGIN [MI-PC\Supervision];
ALTER ROLE rol_boleteria   ADD MEMBER [MI-PC\Boleteria];
ALTER ROLE rol_web         ADD MEMBER [MI-PC\WebDemo];
ALTER ROLE rol_supervision ADD MEMBER [MI-PC\Supervision];
GO
*/

-- Resumen de permisos efectivos por rol
SELECT  pr.name                              AS Rol,
        pe.permission_name                   AS Permiso,
        CASE pe.class WHEN 3 THEN N'SCHEMA::' + SCHEMA_NAME(pe.major_id)
             ELSE OBJECT_SCHEMA_NAME(pe.major_id) + N'.' + OBJECT_NAME(pe.major_id) END AS Objeto
FROM sys.database_permissions AS pe
JOIN sys.database_principals  AS pr ON pr.principal_id = pe.grantee_principal_id
WHERE pr.name IN (N'rol_boleteria', N'rol_web', N'rol_supervision',
                  N'rol_autenticacion', N'rol_laboratorio', N'rol_tareas')
  AND pe.class IN (1, 3)
ORDER BY Rol, Objeto;
GO

PRINT N'Script 03 completado: roles, permisos y usuarios de laboratorio creados.';
GO
