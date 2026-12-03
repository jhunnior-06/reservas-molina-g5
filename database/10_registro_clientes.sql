/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   10. CUENTAS DE CLIENTE Y "MIS DATOS" (actualización)

   Para una base que ya está instalada (local o Azure). Agrega a
   seg.UsuarioApp los datos del cliente (nombre, correo, documento,
   teléfono, fecha de nacimiento y fecha de creación), crea los
   procedimientos para crear la cuenta y editar "Mis datos", y da los
   permisos a los roles. Se puede ejecutar más de una vez sin errores.

   En Azure: conéctese a la base SistemaReservasMolina (no a master) y
   ejecute el script completo (F5).
   ===================================================================== */
SET NOCOUNT ON;
GO

IF COL_LENGTH('seg.UsuarioApp', 'NombreCompleto') IS NULL
    ALTER TABLE seg.UsuarioApp ADD NombreCompleto nvarchar(100) NULL;
IF COL_LENGTH('seg.UsuarioApp', 'Correo') IS NULL
    ALTER TABLE seg.UsuarioApp ADD Correo nvarchar(120) NULL;
IF COL_LENGTH('seg.UsuarioApp', 'TipoDocumento') IS NULL
    ALTER TABLE seg.UsuarioApp ADD TipoDocumento varchar(10) NULL
        CONSTRAINT CK_UsuarioApp_TipoDoc CHECK (TipoDocumento IN ('DNI', 'CE', 'PASAPORTE'));
IF COL_LENGTH('seg.UsuarioApp', 'NumeroDocumento') IS NULL
    ALTER TABLE seg.UsuarioApp ADD NumeroDocumento varchar(12) NULL;
IF COL_LENGTH('seg.UsuarioApp', 'Telefono') IS NULL
    ALTER TABLE seg.UsuarioApp ADD Telefono varchar(15) NULL;
IF COL_LENGTH('seg.UsuarioApp', 'FechaNacimiento') IS NULL
    ALTER TABLE seg.UsuarioApp ADD FechaNacimiento date NULL;
IF COL_LENGTH('seg.UsuarioApp', 'CreadoUtc') IS NULL
    ALTER TABLE seg.UsuarioApp ADD CreadoUtc datetime2(3) NOT NULL
        CONSTRAINT DF_UsuarioApp_Creado DEFAULT (SYSUTCDATETIME());
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_UsuarioApp_Correo'
                                       AND object_id = OBJECT_ID('seg.UsuarioApp'))
    CREATE UNIQUE INDEX UX_UsuarioApp_Correo ON seg.UsuarioApp (Correo) WHERE Correo IS NOT NULL;
GO

/* Crea una cuenta de cliente web desde la página "Crear cuenta".
   La clave llega ya convertida en hash PBKDF2; el perfil siempre es WEB,
   así nadie puede crearse una cuenta de boletería o supervisión. */
CREATE OR ALTER PROCEDURE seg.usp_RegistrarCliente
    @Usuario        nvarchar(50),
    @NombreCompleto nvarchar(100),
    @Correo         nvarchar(120),
    @ClaveHash      varchar(200)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Usuario IS NULL OR LEN(@Usuario) NOT BETWEEN 4 AND 30 OR @Usuario LIKE '%[^a-z0-9._]%'
        THROW 50041, N'El usuario debe tener entre 4 y 30 caracteres: letras minúsculas, números, punto o guion bajo.', 1;
    IF @ClaveHash NOT LIKE 'PBKDF2-SHA512$%'
        THROW 50042, N'La contraseña no tiene un formato válido.', 1;

    BEGIN TRY
        INSERT seg.UsuarioApp (Usuario, ClaveHash, Perfil, NombreCompleto, Correo)
        VALUES (@Usuario, @ClaveHash, 'WEB', @NombreCompleto, @Correo);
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

GRANT EXECUTE ON seg.usp_RegistrarCliente TO rol_autenticacion;
GO

/* "Mis datos": cada cliente ve y edita SOLO su propia cuenta. El usuario no
   se recibe como parámetro: se toma del SESSION_CONTEXT que fija la web,
   así un cliente no puede leer ni cambiar los datos de otro. */
CREATE OR ALTER PROCEDURE seg.usp_ObtenerMisDatos
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Usuario nvarchar(50) = CONVERT(nvarchar(50), SESSION_CONTEXT(N'usuario'));

    SELECT Usuario, NombreCompleto, Correo, TipoDocumento, NumeroDocumento, Telefono, FechaNacimiento
    FROM seg.UsuarioApp
    WHERE Usuario = @Usuario AND Perfil = 'WEB';
END;
GO

CREATE OR ALTER PROCEDURE seg.usp_ActualizarMisDatos
    @NombreCompleto  nvarchar(100),
    @Correo          nvarchar(120),
    @TipoDocumento   varchar(10)  = NULL,
    @NumeroDocumento varchar(12)  = NULL,
    @Telefono        varchar(15)  = NULL,
    @FechaNacimiento date         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Usuario nvarchar(50) = CONVERT(nvarchar(50), SESSION_CONTEXT(N'usuario'));

    IF LEN(ISNULL(@NombreCompleto, '')) < 3
        THROW 50046, N'Escriba su nombre completo.', 1;
    IF (@TipoDocumento IS NULL AND @NumeroDocumento IS NOT NULL)
       OR (@TipoDocumento IS NOT NULL AND @NumeroDocumento IS NULL)
        THROW 50048, N'Indique el tipo y el número de documento juntos.', 1;
    IF @TipoDocumento = 'DNI' AND (LEN(@NumeroDocumento) <> 8 OR @NumeroDocumento LIKE '%[^0-9]%')
        THROW 50047, N'El DNI debe tener 8 dígitos.', 1;
    IF @Telefono LIKE '%[^0-9]%'
        THROW 50049, N'El teléfono solo debe tener números.', 1;
    IF @FechaNacimiento IS NOT NULL
       AND (@FechaNacimiento > CAST(SYSUTCDATETIME() AS date) OR @FechaNacimiento < '1900-01-01')
        THROW 50050, N'La fecha de nacimiento no es válida.', 1;

    BEGIN TRY
        UPDATE seg.UsuarioApp
        SET NombreCompleto = @NombreCompleto, Correo = @Correo,
            TipoDocumento = @TipoDocumento, NumeroDocumento = @NumeroDocumento,
            Telefono = @Telefono, FechaNacimiento = @FechaNacimiento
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

GRANT EXECUTE ON seg.usp_ObtenerMisDatos    TO rol_web;
GRANT EXECUTE ON seg.usp_ActualizarMisDatos TO rol_web;
GO

PRINT N'Creación de cuentas y "Mis datos" instalados.';
