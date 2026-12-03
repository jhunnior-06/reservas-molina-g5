/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   12. DATOS DEL PASAJERO, BOLETO DE VIAJE Y ASIENTOS (actualización)

   Para una base que ya está instalada (local o Azure):
   - cat.Pasajero: apellidos, tipo y número de documento (DNI, carné de
     extranjería o pasaporte), teléfono y fecha de nacimiento (el script 13
     la reemplaza por la edad). Los pasajeros que ya existían quedan con
     esos datos vacíos.
   - venta.usp_GestionarPasajero: registra esos datos, genera el código
     P-n si no se indica y busca por código o por número de documento.
   - venta.usp_ObtenerBoleto: datos del boleto de una reserva (cabecera y
     asientos). Boletería ve cualquier reserva; el cliente web solo las
     suyas y sin el nombre de los pasajeros.
   - venta.usp_ListarAsientosPasajeros: en qué salida y asiento está cada
     pasajero (reservas vigentes de salidas que todavía no parten).
   Se puede ejecutar más de una vez sin errores.

   En Azure: conéctese a la base SistemaReservasMolina (no a master) y
   ejecute el script completo (F5).
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Nuevos datos del pasajero (columnas opcionales para no afectar a los existentes) */
IF COL_LENGTH('cat.Pasajero', 'Apellidos') IS NULL
    ALTER TABLE cat.Pasajero ADD Apellidos nvarchar(100) NULL;
IF COL_LENGTH('cat.Pasajero', 'TipoDocumento') IS NULL
    ALTER TABLE cat.Pasajero ADD TipoDocumento varchar(3) NULL;
IF COL_LENGTH('cat.Pasajero', 'NumeroDocumento') IS NULL
    ALTER TABLE cat.Pasajero ADD NumeroDocumento varchar(12) NULL;
IF COL_LENGTH('cat.Pasajero', 'Telefono') IS NULL
    ALTER TABLE cat.Pasajero ADD Telefono varchar(16) NULL;
IF COL_LENGTH('cat.Pasajero', 'FechaNacimiento') IS NULL
    ALTER TABLE cat.Pasajero ADD FechaNacimiento date NULL;
GO

IF OBJECT_ID('cat.CK_Pasajero_TipoDocumento', 'C') IS NULL
    ALTER TABLE cat.Pasajero ADD CONSTRAINT CK_Pasajero_TipoDocumento
        CHECK (TipoDocumento IN ('DNI', 'CE', 'PAS'));
-- tipo y número van juntos: los dos vacíos o los dos con valor
IF OBJECT_ID('cat.CK_Pasajero_Documento', 'C') IS NULL
    ALTER TABLE cat.Pasajero ADD CONSTRAINT CK_Pasajero_Documento
        CHECK ((TipoDocumento IS NULL AND NumeroDocumento IS NULL)
            OR (TipoDocumento IS NOT NULL AND NumeroDocumento IS NOT NULL));
-- el DNI peruano tiene exactamente 8 dígitos
IF OBJECT_ID('cat.CK_Pasajero_Dni', 'C') IS NULL
    ALTER TABLE cat.Pasajero ADD CONSTRAINT CK_Pasajero_Dni
        CHECK (TipoDocumento <> 'DNI' OR (LEN(NumeroDocumento) = 8 AND NumeroDocumento NOT LIKE '%[^0-9]%'));
IF OBJECT_ID('cat.CK_Pasajero_FechaNacimiento', 'C') IS NULL
    ALTER TABLE cat.Pasajero ADD CONSTRAINT CK_Pasajero_FechaNacimiento
        CHECK (FechaNacimiento >= '19000101' AND FechaNacimiento <= CAST(GETDATE() AS date));
GO

-- un documento no se puede repetir (los pasajeros sin documento no cuentan)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_Pasajero_Documento' AND object_id = OBJECT_ID('cat.Pasajero'))
    CREATE UNIQUE INDEX UX_Pasajero_Documento ON cat.Pasajero (TipoDocumento, NumeroDocumento)
        WHERE NumeroDocumento IS NOT NULL;
GO

/* 2. Alta, edición y búsqueda de pasajeros con los nuevos datos */
CREATE OR ALTER PROCEDURE venta.usp_GestionarPasajero
    @Accion           varchar(10),               -- 'ALTA' | 'EDITAR' | 'DESACTIVAR' | 'CONSULTAR'
    @PasajeroId       int           = NULL OUTPUT,
    @CodigoDemo       nvarchar(20)  = NULL,      -- en CONSULTAR: código P-n o número de documento
    @Nombre           nvarchar(100) = NULL,      -- nombres
    @Apellidos        nvarchar(100) = NULL,
    @TipoDocumento    varchar(3)    = NULL,
    @NumeroDocumento  varchar(12)   = NULL,
    @Telefono         varchar(16)   = NULL,
    @FechaNacimiento  date          = NULL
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

        INSERT cat.Pasajero (CodigoDemo, Nombre, Apellidos, TipoDocumento, NumeroDocumento, Telefono, FechaNacimiento)
        VALUES (@CodigoDemo, @Nombre, @Apellidos, @TipoDocumento, @NumeroDocumento, @Telefono, @FechaNacimiento);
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
            FechaNacimiento = @FechaNacimiento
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
               Telefono, FechaNacimiento, Activo
        FROM cat.Pasajero
        WHERE (@PasajeroId IS NULL OR PasajeroId = @PasajeroId)
          AND (@CodigoDemo IS NULL OR CodigoDemo = @CodigoDemo OR NumeroDocumento = @CodigoDemo)
        ORDER BY PasajeroId DESC;
    END
    ELSE
        THROW 50042, N'Acción no válida. Use ALTA, EDITAR, DESACTIVAR o CONSULTAR.', 1;
END;
GO

/* 3. Boleto de una reserva: dos conjuntos de resultados (cabecera y asientos) */
CREATE OR ALTER PROCEDURE venta.usp_ObtenerBoleto
    @ReservaId bigint
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Usuario sysname = COALESCE(CONVERT(sysname, SESSION_CONTEXT(N'usuario')), USER_NAME()),
            @VeTodo  bit = CASE WHEN ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 1
                                  OR ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    -- Misma regla que usp_ListarReservas: el cliente web solo ve sus propias reservas.
    IF NOT EXISTS (SELECT 1 FROM venta.Reserva
                   WHERE ReservaId = @ReservaId
                     AND (@VeTodo = 1 OR CreadaPor = @Usuario))
        THROW 50070, N'La reserva no existe o no le pertenece.', 1;

    SELECT r.ReservaId,
           o.Ciudad  AS Origen,
           de.Ciudad AS Destino,
           s.SaleUtc,
           b.Codigo  AS Bus,
           b.Servicio,
           r.Canal,
           r.Estado,
           r.CreadaPor,
           r.CreadaUtc,
           r.VenceUtc,
           r.ConfirmadaUtc,
           r.MontoTotal,
           r.MontoPagado,
           r.MontoTotal - r.MontoPagado AS Saldo
    FROM venta.Reserva AS r
    JOIN venta.Salida  AS s  ON s.SalidaId = r.SalidaId
    JOIN cat.Bus       AS b  ON b.BusId = s.BusId
    JOIN cat.Ruta      AS ru ON ru.RutaId = s.RutaId
    JOIN cat.Terminal  AS o  ON o.TerminalId  = ru.OrigenId
    JOIN cat.Terminal  AS de ON de.TerminalId = ru.DestinoId
    WHERE r.ReservaId = @ReservaId;

    SELECT d.NumeroAsiento,
           ab.Piso,
           ab.Tipo,
           p.CodigoDemo AS CodigoPasajero,
           -- la web no ve nombres ni documentos de los pasajeros
           CASE WHEN @VeTodo = 1 THEN ISNULL(p.Apellidos + N', ', N'') + p.Nombre END AS NombrePasajero,
           CASE WHEN @VeTodo = 1 AND p.NumeroDocumento IS NOT NULL
                THEN p.TipoDocumento + ' ' + p.NumeroDocumento END AS DocumentoPasajero,
           CASE WHEN ab.Piso = 1 THEN s.PrecioPiso1 ELSE s.PrecioPiso2 END AS Precio
    FROM venta.DetalleReserva AS d
    JOIN venta.Salida   AS s  ON s.SalidaId = d.SalidaId
    JOIN cat.AsientoBus AS ab ON ab.BusId = s.BusId AND ab.NumeroAsiento = d.NumeroAsiento
    JOIN cat.Pasajero   AS p  ON p.PasajeroId = d.PasajeroId
    WHERE d.ReservaId = @ReservaId
    ORDER BY d.NumeroAsiento;
END;
GO

/* 4. Asientos vigentes de cada pasajero (solo boletería) */
CREATE OR ALTER PROCEDURE venta.usp_ListarAsientosPasajeros
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Ahora datetime2(3) = SYSUTCDATETIME();

    SELECT d.PasajeroId,
           r.ReservaId,
           o.Ciudad + N' – ' + de.Ciudad AS Ruta,
           s.SaleUtc,
           d.NumeroAsiento,
           ab.Piso,
           r.Estado
    FROM venta.DetalleReserva AS d
    JOIN venta.Reserva  AS r  ON r.ReservaId = d.ReservaId
    JOIN venta.Salida   AS s  ON s.SalidaId = d.SalidaId
    JOIN cat.AsientoBus AS ab ON ab.BusId = s.BusId AND ab.NumeroAsiento = d.NumeroAsiento
    JOIN cat.Ruta       AS ru ON ru.RutaId = s.RutaId
    JOIN cat.Terminal   AS o  ON o.TerminalId  = ru.OrigenId
    JOIN cat.Terminal   AS de ON de.TerminalId = ru.DestinoId
    WHERE d.LiberadaUtc IS NULL
      AND s.SaleUtc > @Ahora
      AND (r.Estado IN ('SEPARADA', 'CONFIRMADA')
           OR (r.Estado = 'RETENIDA' AND r.VenceUtc > @Ahora))
    ORDER BY s.SaleUtc, d.NumeroAsiento;
END;
GO

/* 5. Permisos (usp_GestionarPasajero ya era solo de boletería) */
GRANT EXECUTE ON venta.usp_ObtenerBoleto           TO rol_boleteria;
GRANT EXECUTE ON venta.usp_ObtenerBoleto           TO rol_web;
GRANT EXECUTE ON venta.usp_ListarAsientosPasajeros TO rol_boleteria;
GO

PRINT N'Datos del pasajero, boleto de viaje y asientos instalados.';
GO
