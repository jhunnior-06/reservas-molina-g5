/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   14. "MIS DATOS" Y "CREAR CUENTA" CON LOS MISMOS DATOS QUE BOLETERÍA
       (actualización)

   El cliente web registra lo mismo que Boletería pide de un pasajero:
   apellidos, nombres, tipo y número de documento (DNI, carné de
   extranjería o pasaporte), teléfono y edad, además de su correo.
   - seg.UsuarioApp: agrega Apellidos, Nombres y Edad. El nombre completo
     anterior pasa a Nombres y la fecha de nacimiento se convierte en
     edad y se elimina. El tipo PASAPORTE pasa a PAS, como en Boletería.
   - seg.usp_RegistrarCliente, seg.usp_ObtenerMisDatos y
     seg.usp_ActualizarMisDatos usan los nuevos datos.
   Se puede ejecutar más de una vez sin errores.

   En Azure: conéctese a la base SistemaReservasMolina (no a master) y
   ejecute el script completo (F5).
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Nuevas columnas */
IF COL_LENGTH('seg.UsuarioApp', 'Apellidos') IS NULL
    ALTER TABLE seg.UsuarioApp ADD Apellidos nvarchar(100) NULL;
IF COL_LENGTH('seg.UsuarioApp', 'Nombres') IS NULL
    ALTER TABLE seg.UsuarioApp ADD Nombres nvarchar(100) NULL;
IF COL_LENGTH('seg.UsuarioApp', 'Edad') IS NULL
    ALTER TABLE seg.UsuarioApp ADD Edad tinyint NULL;
GO

IF OBJECT_ID('seg.CK_UsuarioApp_Edad', 'C') IS NULL
    ALTER TABLE seg.UsuarioApp ADD CONSTRAINT CK_UsuarioApp_Edad CHECK (Edad BETWEEN 0 AND 120);
GO

/* 2. Pasar los datos que ya existían */
UPDATE seg.UsuarioApp
SET Nombres = NombreCompleto
WHERE Nombres IS NULL AND NombreCompleto IS NOT NULL;
GO

IF COL_LENGTH('seg.UsuarioApp', 'FechaNacimiento') IS NOT NULL
BEGIN
    EXEC (N'UPDATE seg.UsuarioApp
            SET Edad = DATEDIFF(YEAR, FechaNacimiento, GETDATE())
                     - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, FechaNacimiento, GETDATE()), FechaNacimiento) > CAST(GETDATE() AS date)
                            THEN 1 ELSE 0 END
            WHERE FechaNacimiento IS NOT NULL AND Edad IS NULL;');
    ALTER TABLE seg.UsuarioApp DROP COLUMN FechaNacimiento;
END;
GO

-- Mismos tipos de documento que Boletería: DNI, CE y PAS
IF EXISTS (SELECT 1 FROM sys.check_constraints
           WHERE name = 'CK_UsuarioApp_TipoDoc' AND definition LIKE '%PASAPORTE%')
    ALTER TABLE seg.UsuarioApp DROP CONSTRAINT CK_UsuarioApp_TipoDoc;
GO
UPDATE seg.UsuarioApp SET TipoDocumento = 'PAS' WHERE TipoDocumento = 'PASAPORTE';
GO
IF OBJECT_ID('seg.CK_UsuarioApp_TipoDoc', 'C') IS NULL
    ALTER TABLE seg.UsuarioApp ADD CONSTRAINT CK_UsuarioApp_TipoDoc
        CHECK (TipoDocumento IN ('DNI', 'CE', 'PAS'));
GO

/* 3. Crear cuenta: apellidos y nombres por separado */
CREATE OR ALTER PROCEDURE seg.usp_RegistrarCliente
    @Usuario    nvarchar(50),
    @Apellidos  nvarchar(100),
    @Nombres    nvarchar(100),
    @Correo     nvarchar(120),
    @ClaveHash  varchar(200)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Usuario IS NULL OR LEN(@Usuario) NOT BETWEEN 4 AND 30 OR @Usuario LIKE '%[^a-z0-9._]%'
        THROW 50041, N'El usuario debe tener entre 4 y 30 caracteres: letras minúsculas, números, punto o guion bajo.', 1;
    IF LEN(ISNULL(@Apellidos, '')) < 2 OR LEN(ISNULL(@Nombres, '')) < 2
        THROW 50046, N'Escriba sus apellidos y sus nombres.', 1;
    IF @ClaveHash NOT LIKE 'PBKDF2-SHA512$%'
        THROW 50042, N'La contraseña no tiene un formato válido.', 1;

    BEGIN TRY
        INSERT seg.UsuarioApp (Usuario, ClaveHash, Perfil, Apellidos, Nombres, NombreCompleto, Correo)
        VALUES (@Usuario, @ClaveHash, 'WEB', @Apellidos, @Nombres, @Nombres + N' ' + @Apellidos, @Correo);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            IF EXISTS (SELECT 1 FROM seg.UsuarioApp WHERE Usuario = @Usuario)
                THROW 50043, N'Ese nombre de usuario ya está en uso. Elija otro.', 1;
            THROW 50044, N'Ya existe una cuenta con ese correo.', 1;
        END;
        THROW;
    END CATCH;
END;
GO

/* 4. "Mis datos": cada cliente ve y edita SOLO su propia cuenta (usuario del SESSION_CONTEXT) */
CREATE OR ALTER PROCEDURE seg.usp_ObtenerMisDatos
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Usuario nvarchar(50) = CONVERT(nvarchar(50), SESSION_CONTEXT(N'usuario'));

    SELECT Usuario, Apellidos, Nombres, Correo, TipoDocumento, NumeroDocumento, Telefono, Edad
    FROM seg.UsuarioApp
    WHERE Usuario = @Usuario AND Perfil = 'WEB';
END;
GO

CREATE OR ALTER PROCEDURE seg.usp_ActualizarMisDatos
    @Apellidos       nvarchar(100),
    @Nombres         nvarchar(100),
    @Correo          nvarchar(120),
    @TipoDocumento   varchar(10),
    @NumeroDocumento varchar(12),
    @Telefono        varchar(16)  = NULL,
    @Edad            tinyint
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Usuario nvarchar(50) = CONVERT(nvarchar(50), SESSION_CONTEXT(N'usuario'));

    IF LEN(ISNULL(@Apellidos, '')) < 2 OR LEN(ISNULL(@Nombres, '')) < 2
        THROW 50046, N'Escriba sus apellidos y sus nombres.', 1;
    IF @TipoDocumento IS NULL OR @NumeroDocumento IS NULL
        THROW 50048, N'Indique el tipo y el número de documento.', 1;
    IF @TipoDocumento = 'DNI' AND (LEN(@NumeroDocumento) <> 8 OR @NumeroDocumento LIKE '%[^0-9]%')
        THROW 50047, N'El DNI debe tener 8 dígitos.', 1;
    IF @Telefono LIKE '%[^0-9+]%'
        THROW 50049, N'El teléfono solo debe tener números.', 1;
    IF @Edad IS NULL OR @Edad > 120
        THROW 50050, N'La edad debe estar entre 0 y 120 años.', 1;

    BEGIN TRY
        UPDATE seg.UsuarioApp
        SET Apellidos = @Apellidos, Nombres = @Nombres, NombreCompleto = @Nombres + N' ' + @Apellidos,
            Correo = @Correo, TipoDocumento = @TipoDocumento, NumeroDocumento = @NumeroDocumento,
            Telefono = @Telefono, Edad = @Edad
        WHERE Usuario = @Usuario AND Perfil = 'WEB';

        IF @@ROWCOUNT = 0
            THROW 50045, N'Solo las cuentas de cliente pueden editar sus datos.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50044, N'Ya existe una cuenta con ese correo.', 1;
        THROW;
    END CATCH;
END;
GO

/* 5. Permisos (los mismos de antes) */
GRANT EXECUTE ON seg.usp_RegistrarCliente   TO rol_autenticacion;
GRANT EXECUTE ON seg.usp_ObtenerMisDatos    TO rol_web;
GRANT EXECUTE ON seg.usp_ActualizarMisDatos TO rol_web;
GO

PRINT N'"Mis datos" y "Crear cuenta" actualizados con los mismos datos que Boletería.';
GO
