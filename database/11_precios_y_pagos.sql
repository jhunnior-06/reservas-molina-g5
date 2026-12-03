/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   11. PRECIO DEL PASAJE Y PAGO CON ADELANTO (actualización)

   Para una base que ya está instalada (local o Azure):
   - precio por piso en cada salida (S/ 90 piso 1 y S/ 70 piso 2 de prueba);
   - total y monto pagado en cada reserva, y el estado SEPARADA
     (asiento asegurado con un adelanto del 30 %);
   - tabla venta.Pago con cada pago simulado;
   - cobro del saldo en boletería hasta 2 horas antes de la salida.
   Se puede ejecutar más de una vez sin errores.

   En Azure: conéctese a la base SistemaReservasMolina (no a master) y
   ejecute el script completo (F5).
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Precios por piso en cada salida */
IF COL_LENGTH('venta.Salida', 'PrecioPiso1') IS NULL
    ALTER TABLE venta.Salida ADD PrecioPiso1 decimal(8, 2) NOT NULL
        CONSTRAINT DF_Salida_PrecioPiso1 DEFAULT (90.00)
        CONSTRAINT CK_Salida_PrecioPiso1 CHECK (PrecioPiso1 > 0);
IF COL_LENGTH('venta.Salida', 'PrecioPiso2') IS NULL
    ALTER TABLE venta.Salida ADD PrecioPiso2 decimal(8, 2) NOT NULL
        CONSTRAINT DF_Salida_PrecioPiso2 DEFAULT (70.00)
        CONSTRAINT CK_Salida_PrecioPiso2 CHECK (PrecioPiso2 > 0);
GO

/* 2. Montos de la reserva */
IF COL_LENGTH('venta.Reserva', 'MontoTotal') IS NULL
    ALTER TABLE venta.Reserva ADD MontoTotal decimal(9, 2) NOT NULL
        CONSTRAINT DF_Reserva_MontoTotal DEFAULT (0);
IF COL_LENGTH('venta.Reserva', 'MontoPagado') IS NULL
    ALTER TABLE venta.Reserva ADD MontoPagado decimal(9, 2) NOT NULL
        CONSTRAINT DF_Reserva_MontoPagado DEFAULT (0);
GO

-- Las reservas que ya existían reciben su precio; las confirmadas se dan por pagadas.
UPDATE r
SET MontoTotal = x.Total
FROM venta.Reserva AS r
CROSS APPLY (SELECT SUM(CASE WHEN ab.Piso = 1 THEN s.PrecioPiso1 ELSE s.PrecioPiso2 END) AS Total
             FROM venta.DetalleReserva AS d
             JOIN venta.Salida     AS s  ON s.SalidaId = d.SalidaId
             JOIN cat.AsientoBus   AS ab ON ab.BusId = s.BusId AND ab.NumeroAsiento = d.NumeroAsiento
             WHERE d.ReservaId = r.ReservaId) AS x
WHERE r.MontoTotal = 0 AND x.Total IS NOT NULL;

UPDATE venta.Reserva SET MontoPagado = MontoTotal
WHERE Estado = 'CONFIRMADA' AND MontoPagado = 0;
GO

/* 3. Estado SEPARADA y regla de montos */
IF EXISTS (SELECT 1 FROM sys.check_constraints
           WHERE name = 'CK_Reserva_Estado' AND definition NOT LIKE '%SEPARADA%')
    ALTER TABLE venta.Reserva DROP CONSTRAINT CK_Reserva_Estado;
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Reserva_Estado')
    ALTER TABLE venta.Reserva ADD CONSTRAINT CK_Reserva_Estado
        CHECK (Estado IN ('RETENIDA', 'SEPARADA', 'CONFIRMADA', 'CANCELADA', 'EXPIRADA'));

IF EXISTS (SELECT 1 FROM sys.check_constraints
           WHERE name = 'CK_Reserva_Confirmacion' AND definition NOT LIKE '%SEPARADA%')
    ALTER TABLE venta.Reserva DROP CONSTRAINT CK_Reserva_Confirmacion;
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Reserva_Confirmacion')
    ALTER TABLE venta.Reserva ADD CONSTRAINT CK_Reserva_Confirmacion CHECK (
           (Estado = 'CONFIRMADA' AND ConfirmadaUtc IS NOT NULL)
        OR (Estado IN ('RETENIDA', 'SEPARADA', 'EXPIRADA') AND ConfirmadaUtc IS NULL)
        OR  Estado = 'CANCELADA');

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Reserva_Montos')
    ALTER TABLE venta.Reserva ADD CONSTRAINT CK_Reserva_Montos
        CHECK (MontoTotal >= 0 AND MontoPagado >= 0 AND MontoPagado <= MontoTotal);
GO

/* 4. Pagos (simulados: no se guardan datos de tarjetas) */
IF OBJECT_ID('venta.Pago') IS NULL
BEGIN
    CREATE TABLE venta.Pago (
        PagoId         bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Pago PRIMARY KEY,
        ReservaId      bigint        NOT NULL CONSTRAINT FK_Pago_Reserva REFERENCES venta.Reserva (ReservaId),
        Tipo           varchar(10)   NOT NULL CONSTRAINT CK_Pago_Tipo  CHECK (Tipo  IN ('TOTAL', 'ADELANTO', 'SALDO')),
        Monto          decimal(9, 2) NOT NULL CONSTRAINT CK_Pago_Monto CHECK (Monto > 0),
        Canal          varchar(12)   NOT NULL CONSTRAINT CK_Pago_Canal CHECK (Canal IN ('BOLETERIA', 'WEB')),
        RegistradoPor  sysname       NOT NULL,
        FechaUtc       datetime2(3)  NOT NULL CONSTRAINT DF_Pago_Fecha DEFAULT (SYSUTCDATETIME())
    );
    CREATE NONCLUSTERED INDEX IX_Pago_Reserva ON venta.Pago (ReservaId);
END;
GO

/* 5. Parámetros */
IF NOT EXISTS (SELECT 1 FROM cat.Parametro WHERE Clave = 'PORCENTAJE_ADELANTO')
    INSERT cat.Parametro (Clave, ValorEntero, Descripcion)
    VALUES ('PORCENTAJE_ADELANTO', 30, N'Porcentaje del total que se paga al separar un asiento con adelanto.');
IF NOT EXISTS (SELECT 1 FROM cat.Parametro WHERE Clave = 'HORAS_LIMITE_SALDO')
    INSERT cat.Parametro (Clave, ValorEntero, Descripcion)
    VALUES ('HORAS_LIMITE_SALDO', 2, N'Horas antes de la salida hasta las que se puede pagar el saldo en boletería.');
GO

/* 6. Vistas, procedimientos y trigger (iguales a los del script 02) */
/* =====================================================================
   VISTAS
   ===================================================================== */

-- Mapa de asientos de cada salida con su estado vigente
CREATE OR ALTER VIEW venta.v_DisponibilidadSalida
AS
SELECT  s.SalidaId,
        s.RutaId,
        o.Ciudad + N' – ' + de.Ciudad                                AS Ruta,
        s.SaleUtc,
        s.Estado                                                     AS EstadoSalida,
        a.NumeroAsiento,
        ab.Piso,
        ab.Tipo,
        CASE WHEN ab.Piso = 1 THEN s.PrecioPiso1 ELSE s.PrecioPiso2 END AS Precio,
        CASE WHEN d.DetalleId IS NULL     THEN 'LIBRE'
             WHEN r.Estado = 'CONFIRMADA' THEN 'CONFIRMADO'
             WHEN r.Estado = 'SEPARADA'   THEN 'SEPARADO'
             ELSE 'RETENIDO' END                                   AS EstadoAsiento,
        CASE WHEN r.Estado = 'RETENIDA' THEN r.VenceUtc END        AS VenceUtc
FROM venta.AsientoSalida AS a
JOIN venta.Salida        AS s  ON s.SalidaId = a.SalidaId
JOIN cat.AsientoBus      AS ab ON ab.BusId = s.BusId
                              AND ab.NumeroAsiento = a.NumeroAsiento
JOIN cat.Ruta            AS ru ON ru.RutaId = s.RutaId
JOIN cat.Terminal        AS o  ON o.TerminalId  = ru.OrigenId
JOIN cat.Terminal        AS de ON de.TerminalId = ru.DestinoId
LEFT JOIN venta.DetalleReserva AS d ON d.SalidaId = a.SalidaId
                                   AND d.NumeroAsiento = a.NumeroAsiento
                                   AND d.LiberadaUtc IS NULL
LEFT JOIN venta.Reserva  AS r  ON r.ReservaId = d.ReservaId;
GO

-- Resumen de ocupación por salida (perfil de supervisión; sin datos de pasajeros)
CREATE OR ALTER VIEW venta.v_OcupacionSalida
AS
SELECT  v.SalidaId,
        v.Ruta,
        v.SaleUtc,
        CAST(SWITCHOFFSET(CAST(v.SaleUtc AS datetimeoffset(3)), '-05:00') AS datetime2(0))
                                                                              AS SaleHoraLima,
        COUNT(*)                                                              AS TotalAsientos,
        SUM(CASE WHEN v.EstadoAsiento = 'LIBRE'      THEN 1 ELSE 0 END)       AS Libres,
        SUM(CASE WHEN v.EstadoAsiento = 'RETENIDO'   THEN 1 ELSE 0 END)       AS Retenidos,
        SUM(CASE WHEN v.EstadoAsiento = 'SEPARADO'   THEN 1 ELSE 0 END)       AS Separados,
        SUM(CASE WHEN v.EstadoAsiento = 'CONFIRMADO' THEN 1 ELSE 0 END)       AS Confirmados,
        CAST(100.0 * SUM(CASE WHEN v.EstadoAsiento = 'CONFIRMADO' THEN 1 ELSE 0 END)
             / COUNT(*) AS decimal(5, 2))                                     AS PorcentajeOcupacion
FROM venta.v_DisponibilidadSalida AS v
GROUP BY v.SalidaId, v.Ruta, v.SaleUtc;
GO

/* =====================================================================
   PROCEDIMIENTOS
   ===================================================================== */

-- Crea una salida y genera sus cupos a partir del croquis del bus
CREATE OR ALTER PROCEDURE venta.usp_ProgramarSalida
    @RutaId   int,
    @BusId    int,
    @SaleUtc  datetime2(3),
    @SalidaId int = NULL OUTPUT,
    @PrecioPiso1 decimal(8, 2) = 90.00,   -- precios de prueba en soles
    @PrecioPiso2 decimal(8, 2) = 70.00
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM cat.Ruta WHERE RutaId = @RutaId AND Activa = 1)
        THROW 50010, N'La ruta no existe o no está activa.', 1;
    IF NOT EXISTS (SELECT 1 FROM cat.Bus WHERE BusId = @BusId AND Activo = 1)
        THROW 50011, N'El bus no existe o no está activo.', 1;
    IF NOT EXISTS (SELECT 1 FROM cat.AsientoBus WHERE BusId = @BusId)
        THROW 50012, N'El bus no tiene croquis de asientos.', 1;
    IF @SaleUtc <= SYSUTCDATETIME()
        THROW 50013, N'La salida debe programarse con fecha futura.', 1;
    IF ISNULL(@PrecioPiso1, 0) <= 0 OR ISNULL(@PrecioPiso2, 0) <= 0
        THROW 50014, N'Los precios del pasaje deben ser mayores que cero.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT venta.Salida (RutaId, BusId, SaleUtc, PrecioPiso1, PrecioPiso2)
        VALUES (@RutaId, @BusId, @SaleUtc, @PrecioPiso1, @PrecioPiso2);

        SET @SalidaId = CAST(SCOPE_IDENTITY() AS int);

        -- alta de cupos por conjuntos
        INSERT venta.AsientoSalida (SalidaId, NumeroAsiento)
        SELECT @SalidaId, ab.NumeroAsiento
        FROM cat.AsientoBus AS ab
        WHERE ab.BusId = @BusId;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Retiene uno o dos asientos de la misma salida (todo o nada)
CREATE OR ALTER PROCEDURE venta.usp_CrearReserva
    @SalidaId       int,
    @SolicitanteId  int,
    @Asiento1       smallint,
    @Pasajero1      int,
    @Asiento2       smallint     = NULL,
    @Pasajero2      int          = NULL,
    @ReservaId      bigint       = NULL OUTPUT,
    @VenceUtc       datetime2(3) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    -- 1. Validar la solicitud
    IF @Asiento1 IS NULL OR @Pasajero1 IS NULL
        THROW 50020, N'Debe indicar al menos un asiento y su pasajero.', 1;
    IF @Asiento2 IS NOT NULL AND (@Pasajero2 IS NULL OR @Asiento2 = @Asiento1)
        THROW 50020, N'Para dos asientos se requieren dos números distintos y un pasajero por asiento.', 1;
    IF @Asiento2 IS NULL AND @Pasajero2 IS NOT NULL
        THROW 50021, N'Se indicó un segundo pasajero sin un segundo asiento.', 1;

    DECLARE @Primero    smallint = CASE WHEN @Asiento2 IS NULL OR @Asiento1 < @Asiento2
                                        THEN @Asiento1 ELSE @Asiento2 END,
            @Segundo    smallint = CASE WHEN @Asiento2 IS NULL THEN NULL
                                        WHEN @Asiento1 < @Asiento2 THEN @Asiento2
                                        ELSE @Asiento1 END,
            -- el canal se deduce de la identidad efectiva, no lo envía el cliente
            @Canal      varchar(12) = CASE WHEN ISNULL(IS_ROLEMEMBER('rol_web'), 0) = 1
                                            AND ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 0
                                           THEN 'WEB' ELSE 'BOLETERIA' END,
            @Minutos    int = ISNULL((SELECT ValorEntero FROM cat.Parametro
                                      WHERE Clave = 'MINUTOS_RETENCION'), 10),
            @Usuario    sysname = COALESCE(CONVERT(sysname, SESSION_CONTEXT(N'usuario')), USER_NAME()),
            @Ahora      datetime2(3),
            @Total      decimal(9, 2),
            @Encontrado smallint;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 2. Bloquear los cupos en orden fijo (menor número primero).
        --    UPDLOCK se mantiene hasta el COMMIT o el ROLLBACK.
        SET @Encontrado = NULL;
        SELECT @Encontrado = NumeroAsiento
        FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
        WHERE SalidaId = @SalidaId AND NumeroAsiento = @Primero;

        IF @Encontrado IS NULL
            THROW 50022, N'El asiento solicitado no existe en esta salida.', 1;

        IF @Segundo IS NOT NULL
        BEGIN
            SET @Encontrado = NULL;
            SELECT @Encontrado = NumeroAsiento
            FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
            WHERE SalidaId = @SalidaId AND NumeroAsiento = @Segundo;

            IF @Encontrado IS NULL
                THROW 50022, N'El asiento solicitado no existe en esta salida.', 1;
        END;

        -- 3. Validar con la hora del servidor, ya con los cupos bloqueados
        SET @Ahora = SYSUTCDATETIME();

        IF NOT EXISTS (SELECT 1 FROM venta.Salida
                       WHERE SalidaId = @SalidaId AND Estado = 'ABIERTA' AND SaleUtc > @Ahora)
            THROW 50023, N'La salida no admite reservas.', 1;

        IF EXISTS (SELECT 1
                   FROM (VALUES (@SolicitanteId), (@Pasajero1), (@Pasajero2)) AS p (Id)
                   WHERE p.Id IS NOT NULL
                     AND NOT EXISTS (SELECT 1 FROM cat.Pasajero AS x
                                     WHERE x.PasajeroId = p.Id AND x.Activo = 1))
            THROW 50024, N'Uno de los pasajeros no existe o está inactivo.', 1;

        IF EXISTS (SELECT 1 FROM venta.DetalleReserva
                   WHERE SalidaId = @SalidaId
                     AND NumeroAsiento IN (@Primero, @Segundo)
                     AND LiberadaUtc IS NULL)
            THROW 50001, N'Conflicto: al menos uno de los asientos ya no está disponible.', 1;

        -- 4. Precio: suma de los asientos según su piso (se fija al retener)
        SELECT @Total = SUM(CASE WHEN ab.Piso = 1 THEN s.PrecioPiso1 ELSE s.PrecioPiso2 END)
        FROM venta.Salida AS s
        JOIN cat.AsientoBus AS ab ON ab.BusId = s.BusId
        WHERE s.SalidaId = @SalidaId AND ab.NumeroAsiento IN (@Primero, @Segundo);

        -- 5. Registrar cabecera y detalles (el trigger audita la creación)
        SET @VenceUtc = DATEADD(MINUTE, @Minutos, @Ahora);

        INSERT venta.Reserva (SalidaId, SolicitanteId, Canal, Estado, CreadaPor, CreadaUtc, VenceUtc, MontoTotal)
        VALUES (@SalidaId, @SolicitanteId, @Canal, 'RETENIDA', @Usuario, @Ahora, @VenceUtc, @Total);

        SET @ReservaId = CAST(SCOPE_IDENTITY() AS bigint);

        INSERT venta.DetalleReserva (ReservaId, SalidaId, NumeroAsiento, PasajeroId)
        SELECT @ReservaId, @SalidaId, v.Numero, v.Pasajero
        FROM (VALUES (@Asiento1, @Pasajero1), (@Asiento2, @Pasajero2)) AS v (Numero, Pasajero)
        WHERE v.Numero IS NOT NULL;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        -- si la restricción de unicidad detectó la colisión, se responde igual que en la validación
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50001, N'Conflicto: al menos uno de los asientos ya no está disponible.', 1;

        THROW;
    END CATCH;
END;
GO

-- Paga una retención vigente (pago simulado):
--   @Modalidad = 'TOTAL'    -> se paga todo y la reserva queda CONFIRMADA.
--   @Modalidad = 'ADELANTO' -> se paga un porcentaje y la reserva queda SEPARADA; el saldo
--                              se paga en boletería hasta unas horas antes de la salida.
CREATE OR ALTER PROCEDURE venta.usp_ConfirmarReserva
    @ReservaId bigint,
    @Modalidad varchar(10) = 'TOTAL'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @SalidaId int, @Menor smallint, @Mayor smallint, @x smallint,
            @Estado varchar(12), @Vence datetime2(3), @Dueno sysname, @Ahora datetime2(3),
            @Total decimal(9, 2), @Monto decimal(9, 2), @Limite datetime2(3),
            @Porcentaje int = ISNULL((SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'PORCENTAJE_ADELANTO'), 30),
            @Horas      int = ISNULL((SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'HORAS_LIMITE_SALDO'), 2),
            @Canal      varchar(12) = CASE WHEN ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 1
                                           THEN 'BOLETERIA' ELSE 'WEB' END,
            @Usuario sysname = COALESCE(CONVERT(sysname, SESSION_CONTEXT(N'usuario')), USER_NAME());

    IF @Modalidad NOT IN ('TOTAL', 'ADELANTO')
        THROW 50033, N'Forma de pago no válida. Use TOTAL o ADELANTO.', 1;

    SELECT @SalidaId = SalidaId FROM venta.Reserva WHERE ReservaId = @ReservaId;
    IF @SalidaId IS NULL
        THROW 50030, N'La reserva no existe.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- mismo orden de cupos que la creación
        SELECT @Menor = MIN(NumeroAsiento), @Mayor = MAX(NumeroAsiento)
        FROM venta.DetalleReserva
        WHERE ReservaId = @ReservaId AND LiberadaUtc IS NULL;

        IF @Menor IS NOT NULL
            SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
            WHERE SalidaId = @SalidaId AND NumeroAsiento = @Menor;
        IF @Mayor IS NOT NULL AND @Mayor <> @Menor
            SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
            WHERE SalidaId = @SalidaId AND NumeroAsiento = @Mayor;

        SELECT @Estado = r.Estado, @Vence = r.VenceUtc, @Dueno = r.CreadaPor, @Total = r.MontoTotal,
               @Limite = DATEADD(HOUR, -@Horas, s.SaleUtc)
        FROM venta.Reserva AS r WITH (UPDLOCK, ROWLOCK)
        JOIN venta.Salida  AS s ON s.SalidaId = r.SalidaId
        WHERE r.ReservaId = @ReservaId;

        IF @Dueno <> @Usuario
           AND ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 0
           AND ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 0
            THROW 50031, N'La reserva pertenece a otro usuario.', 1;

        SET @Ahora = SYSUTCDATETIME();
        IF @Estado <> 'RETENIDA' OR @Vence <= @Ahora
            THROW 50003, N'La retención no está vigente; no se puede confirmar.', 1;

        IF @Modalidad = 'TOTAL'
        BEGIN
            UPDATE venta.Reserva
            SET Estado = 'CONFIRMADA', ConfirmadaUtc = @Ahora, MontoPagado = MontoTotal
            WHERE ReservaId = @ReservaId;

            IF @Total > 0
                INSERT venta.Pago (ReservaId, Tipo, Monto, Canal, RegistradoPor, FechaUtc)
                VALUES (@ReservaId, 'TOTAL', @Total, @Canal, @Usuario, @Ahora);
        END
        ELSE
        BEGIN
            IF @Limite <= @Ahora
                THROW 50034, N'Falta muy poco para la salida: solo se acepta el pago total.', 1;

            SET @Monto = ROUND(@Total * @Porcentaje / 100.0, 2);
            IF @Monto <= 0
                THROW 50035, N'La reserva no tiene un precio registrado; use el pago total.', 1;

            UPDATE venta.Reserva
            SET Estado = 'SEPARADA', MontoPagado = @Monto, VenceUtc = @Limite
            WHERE ReservaId = @ReservaId;

            INSERT venta.Pago (ReservaId, Tipo, Monto, Canal, RegistradoPor, FechaUtc)
            VALUES (@ReservaId, 'ADELANTO', @Monto, @Canal, @Usuario, @Ahora);
        END;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Cobra en boletería el saldo de una reserva separada y la confirma
CREATE OR ALTER PROCEDURE venta.usp_PagarSaldo
    @ReservaId bigint,
    @Saldo     decimal(9, 2) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @SalidaId int, @Menor smallint, @Mayor smallint, @x smallint,
            @Estado varchar(12), @Vence datetime2(3), @Ahora datetime2(3),
            @Usuario sysname = COALESCE(CONVERT(sysname, SESSION_CONTEXT(N'usuario')), USER_NAME());

    IF ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 0 AND ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 0
        THROW 50036, N'El saldo solo se cobra en boletería.', 1;

    SELECT @SalidaId = SalidaId FROM venta.Reserva WHERE ReservaId = @ReservaId;
    IF @SalidaId IS NULL
        THROW 50030, N'La reserva no existe.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @Menor = MIN(NumeroAsiento), @Mayor = MAX(NumeroAsiento)
        FROM venta.DetalleReserva
        WHERE ReservaId = @ReservaId AND LiberadaUtc IS NULL;

        IF @Menor IS NOT NULL
            SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
            WHERE SalidaId = @SalidaId AND NumeroAsiento = @Menor;
        IF @Mayor IS NOT NULL AND @Mayor <> @Menor
            SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
            WHERE SalidaId = @SalidaId AND NumeroAsiento = @Mayor;

        SELECT @Estado = Estado, @Vence = VenceUtc, @Saldo = MontoTotal - MontoPagado
        FROM venta.Reserva WITH (UPDLOCK, ROWLOCK)
        WHERE ReservaId = @ReservaId;

        SET @Ahora = SYSUTCDATETIME();
        IF @Estado <> 'SEPARADA' OR @Vence <= @Ahora
            THROW 50037, N'La reserva no está separada o ya pasó la hora límite para pagar el saldo.', 1;

        UPDATE venta.Reserva
        SET Estado = 'CONFIRMADA', ConfirmadaUtc = @Ahora, MontoPagado = MontoTotal
        WHERE ReservaId = @ReservaId;

        IF @Saldo > 0
            INSERT venta.Pago (ReservaId, Tipo, Monto, Canal, RegistradoPor, FechaUtc)
            VALUES (@ReservaId, 'SALDO', @Saldo, 'BOLETERIA', @Usuario, @Ahora);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Expira las retenciones vencidas y las separaciones cuyo saldo no se pagó a
-- tiempo (el adelanto no se devuelve). En local lo ejecuta cada minuto el
-- Programador de tareas de Windows (SQL Server Express no incluye el Agente);
-- en la nube lo llama la aplicación antes de mostrar el mapa y de reservar.
-- Cada reserva se procesa en su propia transacción breve.
CREATE OR ALTER PROCEDURE venta.usp_ExpirarReserva
    @Expiradas int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ReservaId bigint, @UltimoId bigint = 0, @SalidaId int,
            @Menor smallint, @Mayor smallint, @x smallint, @Ahora datetime2(3);

    SET @Expiradas = 0;

    WHILE 1 = 1
    BEGIN
        SET @ReservaId = NULL;

        SELECT TOP (1) @ReservaId = ReservaId, @SalidaId = SalidaId
        FROM venta.Reserva
        WHERE Estado IN ('RETENIDA', 'SEPARADA')
          AND VenceUtc <= SYSUTCDATETIME()
          AND ReservaId > @UltimoId
        ORDER BY ReservaId;

        IF @ReservaId IS NULL BREAK;
        SET @UltimoId = @ReservaId;

        BEGIN TRY
            BEGIN TRANSACTION;

            SELECT @Menor = MIN(NumeroAsiento), @Mayor = MAX(NumeroAsiento)
            FROM venta.DetalleReserva
            WHERE ReservaId = @ReservaId AND LiberadaUtc IS NULL;

            IF @Menor IS NOT NULL
                SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
                WHERE SalidaId = @SalidaId AND NumeroAsiento = @Menor;
            IF @Mayor IS NOT NULL AND @Mayor <> @Menor
                SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
                WHERE SalidaId = @SalidaId AND NumeroAsiento = @Mayor;

            SET @Ahora = SYSUTCDATETIME();

            -- se vuelve a validar el estado: pudo confirmarse o pagarse mientras tanto
            UPDATE venta.Reserva
            SET Estado = 'EXPIRADA'
            WHERE ReservaId = @ReservaId AND Estado IN ('RETENIDA', 'SEPARADA') AND VenceUtc <= @Ahora;

            IF @@ROWCOUNT = 1
            BEGIN
                UPDATE venta.DetalleReserva
                SET LiberadaUtc = @Ahora
                WHERE ReservaId = @ReservaId AND LiberadaUtc IS NULL;

                SET @Expiradas += 1;
            END;

            COMMIT TRANSACTION;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            THROW;   -- la tarea se vuelve a ejecutar al minuto siguiente
        END CATCH;
    END;
END;
GO

-- Devuelve una reserva solo a su propietario o a boletería
CREATE OR ALTER PROCEDURE venta.usp_ConsultarReserva
    @ReservaId bigint
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Dueno sysname,
            @Usuario sysname = COALESCE(CONVERT(sysname, SESSION_CONTEXT(N'usuario')), USER_NAME());

    SELECT @Dueno = CreadaPor FROM venta.Reserva WHERE ReservaId = @ReservaId;

    IF @Dueno IS NULL
        THROW 50030, N'La reserva no existe.', 1;

    IF @Dueno <> @Usuario
       AND ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 0
       AND ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 0
        THROW 50031, N'La reserva pertenece a otro usuario.', 1;

    SELECT  r.ReservaId, r.SalidaId, r.Canal, r.Estado,
            r.CreadaUtc, r.VenceUtc, r.ConfirmadaUtc, t.SegundosRestantes,
            r.MontoTotal, r.MontoPagado, r.MontoTotal - r.MontoPagado AS Saldo
    FROM venta.Reserva AS r
    CROSS APPLY venta.fn_TiempoRestante(r.ReservaId, SYSUTCDATETIME()) AS t
    WHERE r.ReservaId = @ReservaId;

    SELECT  d.NumeroAsiento, p.CodigoDemo, p.Nombre, d.LiberadaUtc
    FROM venta.DetalleReserva AS d
    JOIN cat.Pasajero         AS p ON p.PasajeroId = d.PasajeroId
    WHERE d.ReservaId = @ReservaId
    ORDER BY d.NumeroAsiento;

    SELECT  PagoId, Tipo, Monto, Canal, RegistradoPor, FechaUtc
    FROM venta.Pago
    WHERE ReservaId = @ReservaId
    ORDER BY PagoId;
END;
GO

-- Lista las reservas del usuario actual (boletería ve todas). Máximo 200, más recientes primero.
CREATE OR ALTER PROCEDURE venta.usp_ListarReservas
    @SalidaId int = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Usuario sysname = COALESCE(CONVERT(sysname, SESSION_CONTEXT(N'usuario')), USER_NAME()),
            @VeTodo  bit = CASE WHEN ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 1
                                  OR ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END,
            @Ahora   datetime2(3) = SYSUTCDATETIME(),
            @Horas   int = ISNULL((SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'HORAS_LIMITE_SALDO'), 2),
            @Porcentaje int = ISNULL((SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'PORCENTAJE_ADELANTO'), 30);

    SELECT TOP (200)
            r.ReservaId,
            r.SalidaId,
            o.Ciudad + N' – ' + de.Ciudad AS Ruta,
            s.SaleUtc,
            r.Canal,
            r.Estado,
            r.CreadaPor,
            r.CreadaUtc,
            r.VenceUtc,
            r.ConfirmadaUtc,
            CASE WHEN r.Estado = 'RETENIDA' AND r.VenceUtc > @Ahora
                 THEN DATEDIFF(SECOND, @Ahora, r.VenceUtc) ELSE 0 END AS SegundosRestantes,
            CONCAT(d.Menor, CASE WHEN d.Mayor <> d.Menor THEN CONCAT(N', ', d.Mayor) END) AS Asientos,
            r.MontoTotal,
            r.MontoPagado,
            r.MontoTotal - r.MontoPagado AS Saldo,
            CAST(ROUND(r.MontoTotal * @Porcentaje / 100.0, 2) AS decimal(9, 2)) AS MontoAdelanto,
            -- ¿se puede todavía separar con adelanto? (no si la salida está muy cerca)
            CAST(CASE WHEN DATEADD(HOUR, -@Horas, s.SaleUtc) > @Ahora THEN 1 ELSE 0 END AS bit) AS AdmiteAdelanto
    FROM venta.Reserva AS r
    JOIN venta.Salida  AS s  ON s.SalidaId = r.SalidaId
    JOIN cat.Ruta      AS ru ON ru.RutaId = s.RutaId
    JOIN cat.Terminal  AS o  ON o.TerminalId  = ru.OrigenId
    JOIN cat.Terminal  AS de ON de.TerminalId = ru.DestinoId
    CROSS APPLY (SELECT MIN(x.NumeroAsiento) AS Menor, MAX(x.NumeroAsiento) AS Mayor
                 FROM venta.DetalleReserva AS x WHERE x.ReservaId = r.ReservaId) AS d
    WHERE (@VeTodo = 1 OR r.CreadaPor = @Usuario)
      AND (@SalidaId IS NULL OR r.SalidaId = @SalidaId)
    ORDER BY r.ReservaId DESC;
END;
GO

/* =====================================================================
   LABORATORIO DE CONCURRENCIA (esquema lab)
   Procedimientos que usa la página "Laboratorio" de la aplicación para
   reproducir en vivo los escenarios de la especialización. Trabajan
   sobre una salida reservada para el laboratorio (parámetro
   SALIDA_LABORATORIO) y no afectan a la salida de las pruebas en SSMS.
   Cada procedimiento devuelve una fila con el resultado, incluso si
   ocurre un error, para que la aplicación lo muestre.
   ===================================================================== */

-- Libera los asientos de la salida de laboratorio
CREATE OR ALTER PROCEDURE lab.usp_Reiniciar
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @S int = (SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'SALIDA_LABORATORIO'),
            @Ahora datetime2(3) = SYSUTCDATETIME();

    BEGIN TRANSACTION;
        UPDATE venta.Reserva SET Estado = 'CANCELADA'
        WHERE SalidaId = @S AND Estado IN ('RETENIDA', 'SEPARADA', 'CONFIRMADA');

        UPDATE venta.DetalleReserva SET LiberadaUtc = @Ahora
        WHERE SalidaId = @S AND LiberadaUtc IS NULL;
    COMMIT TRANSACTION;

    SELECT @S AS SalidaLaboratorio, @Ahora AS ReiniciadoUtc;
END;
GO

/* =====================================================================
   TRIGGER DE AUDITORÍA
   Procesa inserted y deleted por conjuntos. Forma parte de la misma
   transacción, por lo que un ROLLBACK también revierte el evento.
   ===================================================================== */
CREATE OR ALTER TRIGGER venta.tr_Reserva_Auditar
ON venta.Reserva
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    INSERT aud.EventoReserva (ReservaId, Actor, FechaUtc, Accion, EstadoAnterior, EstadoNuevo)
    SELECT  i.ReservaId,
            -- en la web: "usuario de la página (usuario de BD)"; en SSMS: usuario de BD
            LEFT(COALESCE(CONVERT(nvarchar(64), SESSION_CONTEXT(N'usuario')) + N' (' + USER_NAME() + N')',
                          USER_NAME()), 128),
            SYSUTCDATETIME(),
            CASE WHEN d.ReservaId IS NULL     THEN 'CREAR'
                 WHEN i.Estado = 'SEPARADA'   THEN 'SEPARAR'
                 WHEN i.Estado = 'CONFIRMADA' AND d.Estado = 'SEPARADA' THEN 'PAGAR_SALDO'
                 WHEN i.Estado = 'CONFIRMADA' THEN 'CONFIRMAR'
                 WHEN i.Estado = 'CANCELADA'  THEN 'CANCELAR'
                 WHEN i.Estado = 'EXPIRADA'   THEN 'EXPIRAR'
                 ELSE 'ACTUALIZAR' END,
            d.Estado,
            i.Estado
    FROM inserted AS i
    LEFT JOIN deleted AS d ON d.ReservaId = i.ReservaId
    WHERE d.ReservaId IS NULL          -- creación
       OR d.Estado <> i.Estado;        -- cambio de estado
END;
GO

/* 7. Permisos */
GRANT EXECUTE ON venta.usp_PagarSaldo TO rol_boleteria;
GO

PRINT N'Precios del pasaje y pago con adelanto instalados.';
GO
