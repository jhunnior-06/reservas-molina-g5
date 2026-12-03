/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 09: usuarios de SQL Server para la aplicación web

   La aplicación no usa una cuenta administradora. Cada perfil se conecta
   con su propio usuario, que solo pertenece a su rol (mínimo privilegio):

     app_auth        -> rol_autenticacion  (inicio de sesión de la web)
     app_boleteria   -> rol_boleteria
     app_web         -> rol_web
     app_supervision -> rol_supervision
     app_laboratorio -> rol_laboratorio    (página Laboratorio de concurrencia)
     app_tareas      -> rol_tareas         (expiración de retenciones)

   - SQL Server local (Express): crea inicios de sesión (LOGIN) + usuarios.
   - Azure SQL Database: crea usuarios contenidos con contraseña.

   ANTES DE EJECUTAR: cambie las contraseñas de abajo. Deben cumplir la
   política de complejidad (mayúsculas, minúsculas, números y símbolos) y
   NO deben subirse a GitHub: guárdelas solo en las variables de entorno.
   Requisito local: autenticación "SQL Server y Windows" habilitada en la
   instancia (Propiedades del servidor > Seguridad) y reinicio del servicio.
   ===================================================================== */
USE SistemaReservasMolina;   -- en Azure SQL, quite esta línea y conéctese a la base
GO
SET NOCOUNT ON;

DECLARE @Usuarios TABLE (Usuario sysname, Rol sysname, Clave nvarchar(128));
INSERT @Usuarios VALUES
    (N'app_auth',        N'rol_autenticacion', N'Cambiar#Auth2026'),
    (N'app_boleteria',   N'rol_boleteria',     N'Cambiar#Boleteria2026'),
    (N'app_web',         N'rol_web',           N'Cambiar#Web2026'),
    (N'app_supervision', N'rol_supervision',   N'Cambiar#Supervision2026'),
    (N'app_laboratorio', N'rol_laboratorio',   N'Cambiar#Laboratorio2026'),
    (N'app_tareas',      N'rol_tareas',        N'Cambiar#Tareas2026');

DECLARE @EsAzure bit = CASE WHEN CAST(SERVERPROPERTY('EngineEdition') AS int) = 5 THEN 1 ELSE 0 END,
        @Usuario sysname, @Rol sysname, @Clave nvarchar(128), @Sql nvarchar(max);

DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Usuario, Rol, Clave FROM @Usuarios;
OPEN c;
FETCH NEXT FROM c INTO @Usuario, @Rol, @Clave;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @EsAzure = 1
    BEGIN
        -- Azure SQL Database: usuario contenido
        IF DATABASE_PRINCIPAL_ID(@Usuario) IS NULL
            SET @Sql = N'CREATE USER ' + QUOTENAME(@Usuario)
                     + N' WITH PASSWORD = N' + QUOTENAME(@Clave, '''') + N';';
        ELSE
            SET @Sql = N'ALTER USER ' + QUOTENAME(@Usuario)
                     + N' WITH PASSWORD = N' + QUOTENAME(@Clave, '''') + N';';
        EXEC (@Sql);
    END
    ELSE
    BEGIN
        -- SQL Server local: inicio de sesión + usuario de base de datos
        IF SUSER_ID(@Usuario) IS NULL
            SET @Sql = N'CREATE LOGIN ' + QUOTENAME(@Usuario)
                     + N' WITH PASSWORD = N' + QUOTENAME(@Clave, '''')
                     + N', DEFAULT_DATABASE = SistemaReservasMolina, CHECK_POLICY = ON;';
        ELSE
            SET @Sql = N'ALTER LOGIN ' + QUOTENAME(@Usuario)
                     + N' WITH PASSWORD = N' + QUOTENAME(@Clave, '''') + N';';
        EXEC (@Sql);

        IF DATABASE_PRINCIPAL_ID(@Usuario) IS NULL
        BEGIN
            SET @Sql = N'CREATE USER ' + QUOTENAME(@Usuario) + N' FOR LOGIN ' + QUOTENAME(@Usuario) + N';';
            EXEC (@Sql);
        END;
    END;

    IF IS_ROLEMEMBER(@Rol, @Usuario) = 0 OR IS_ROLEMEMBER(@Rol, @Usuario) IS NULL
    BEGIN
        SET @Sql = N'ALTER ROLE ' + QUOTENAME(@Rol) + N' ADD MEMBER ' + QUOTENAME(@Usuario) + N';';
        EXEC (@Sql);
    END;

    FETCH NEXT FROM c INTO @Usuario, @Rol, @Clave;
END;
CLOSE c;
DEALLOCATE c;

-- Verificación: cada usuario de la aplicación pertenece solo a su rol
SELECT m.name AS UsuarioAplicacion, r.name AS Rol
FROM sys.database_role_members AS rm
JOIN sys.database_principals   AS r ON r.principal_id = rm.role_principal_id
JOIN sys.database_principals   AS m ON m.principal_id = rm.member_principal_id
WHERE m.name LIKE N'app[_]%'
ORDER BY m.name;
GO

PRINT N'Script 09 completado: usuarios de la aplicación creados.';
GO
