/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   13. EDAD DEL PASAJERO EN LUGAR DE LA FECHA DE NACIMIENTO (actualización)

   Boletería registra solo la edad del pasajero (0 a 120 años).
   - Agrega cat.Pasajero.Edad y la calcula para los pasajeros que ya
     tenían fecha de nacimiento.
   - Elimina la columna FechaNacimiento y su restricción.
   - venta.usp_GestionarPasajero recibe y devuelve la edad.
   Requiere haber ejecutado antes 12_boletos_y_asientos.sql.
   Se puede ejecutar más de una vez sin errores.

   En Azure: conéctese a la base SistemaReservasMolina (no a master) y
   ejecute el script completo (F5).
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Nueva columna Edad */
IF COL_LENGTH('cat.Pasajero', 'Edad') IS NULL
    ALTER TABLE cat.Pasajero ADD Edad tinyint NULL;
GO

IF OBJECT_ID('cat.CK_Pasajero_Edad', 'C') IS NULL
    ALTER TABLE cat.Pasajero ADD CONSTRAINT CK_Pasajero_Edad CHECK (Edad BETWEEN 0 AND 120);
GO

/* 2. Pasar los datos que ya existían y quitar la fecha de nacimiento */
IF COL_LENGTH('cat.Pasajero', 'FechaNacimiento') IS NOT NULL
BEGIN
    EXEC (N'UPDATE cat.Pasajero
            SET Edad = DATEDIFF(YEAR, FechaNacimiento, GETDATE())
                     - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, FechaNacimiento, GETDATE()), FechaNacimiento) > CAST(GETDATE() AS date)
                            THEN 1 ELSE 0 END
            WHERE FechaNacimiento IS NOT NULL AND Edad IS NULL;');

    IF OBJECT_ID('cat.CK_Pasajero_FechaNacimiento', 'C') IS NOT NULL
        ALTER TABLE cat.Pasajero DROP CONSTRAINT CK_Pasajero_FechaNacimiento;

    ALTER TABLE cat.Pasajero DROP COLUMN FechaNacimiento;
END;
GO

/* 3. Alta, edición y búsqueda con la edad */
CREATE OR ALTER PROCEDURE venta.usp_GestionarPasajero
    @Accion           varchar(10),               -- 'ALTA' | 'EDITAR' | 'DESACTIVAR' | 'CONSULTAR'
    @PasajeroId       int           = NULL OUTPUT,
    @CodigoDemo       nvarchar(20)  = NULL,      -- en CONSULTAR: código P-n o número de documento
    @Nombre           nvarchar(100) = NULL,      -- nombres
    @Apellidos        nvarchar(100) = NULL,
    @TipoDocumento    varchar(3)    = NULL,
    @NumeroDocumento  varchar(12)   = NULL,
    @Telefono         varchar(16)   = NULL,
    @Edad             tinyint       = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Accion = 'ALTA'
    BEGIN
        IF @Nombre IS NULL
            THROW 50040, N'Para dar de alta se requiere el nombre.', 1;

        BEGIN TRANSACTION;

        IF @NumeroDocumento IS NOT NULL
           AND EXISTS (SELECT 1 FROM cat.Pasajero WITH (UPDLOCK, HOLDLOCK)
                       WHERE TipoDocumento = @TipoDocumento AND NumeroDocumento = @NumeroDocumento)
            THROW 50071, N'Ya existe un pasajero con ese documento. Búsquelo por su número de documento.', 1;

        IF @CodigoDemo IS NULL
            -- siguiente código P-n; el bloqueo evita que dos boleterías generen el mismo código
            SELECT @CodigoDemo = N'P-' + CONVERT(nvarchar(18),
                       ISNULL(MAX(TRY_CONVERT(bigint, SUBSTRING(CodigoDemo, 3, 18))), 0) + 1)
            FROM cat.Pasajero WITH (UPDLOCK, HOLDLOCK)
            WHERE CodigoDemo LIKE N'P-%';

        INSERT cat.Pasajero (CodigoDemo, Nombre, Apellidos, TipoDocumento, NumeroDocumento, Telefono, Edad)
        VALUES (@CodigoDemo, @Nombre, @Apellidos, @TipoDocumento, @NumeroDocumento, @Telefono, @Edad);
        SET @PasajeroId = CAST(SCOPE_IDENTITY() AS int);

        COMMIT TRANSACTION;
    END
    ELSE IF @Accion = 'EDITAR'
    BEGIN
        UPDATE cat.Pasajero
        SET CodigoDemo      = ISNULL(@CodigoDemo, CodigoDemo),
            Nombre          = ISNULL(@Nombre, Nombre),
            Apellidos       = @Apellidos,
            TipoDocumento   = @TipoDocumento,
            NumeroDocumento = @NumeroDocumento,
            Telefono        = @Telefono,
            Edad            = @Edad
        WHERE PasajeroId = @PasajeroId;

        IF @@ROWCOUNT = 0
            THROW 50041, N'El pasajero no existe.', 1;
    END
    ELSE IF @Accion = 'DESACTIVAR'
    BEGIN
        -- desactivación lógica: las reservas y su historial se conservan
        UPDATE cat.Pasajero SET Activo = 0 WHERE PasajeroId = @PasajeroId;

        IF @@ROWCOUNT = 0
            THROW 50041, N'El pasajero no existe.', 1;
    END
    ELSE IF @Accion = 'CONSULTAR'
    BEGIN
        SELECT PasajeroId, CodigoDemo, Nombre, Apellidos, TipoDocumento, NumeroDocumento,
               Telefono, Edad, Activo
        FROM cat.Pasajero
        WHERE (@PasajeroId IS NULL OR PasajeroId = @PasajeroId)
          AND (@CodigoDemo IS NULL OR CodigoDemo = @CodigoDemo OR NumeroDocumento = @CodigoDemo)
        ORDER BY PasajeroId DESC;
    END
    ELSE
        THROW 50042, N'Acción no válida. Use ALTA, EDITAR, DESACTIVAR o CONSULTAR.', 1;
END;
GO

PRINT N'Edad del pasajero instalada (la fecha de nacimiento se eliminó).';
GO
