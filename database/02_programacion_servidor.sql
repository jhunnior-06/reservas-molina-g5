/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 02: vistas, función, procedimientos almacenados y trigger

   Regla de bloqueo usada en TODAS las operaciones que tocan asientos:
     1) bloquear las filas de venta.AsientoSalida con UPDLOCK,
        siempre en orden ascendente de NumeroAsiento;
     2) recién después leer o modificar la cabecera de la reserva.
   Ese orden fijo es el que evita la espera circular (deadlock).

   Identidad del usuario final:
     - En SSMS y en las pruebas, es el usuario de base de datos (USER_NAME()).
     - En la aplicación web, cada perfil se conecta con su propio usuario de
       SQL Server y la aplicación informa quién es la persona con
       sp_set_session_context N'usuario' (solo lectura). Los procedimientos
       usan COALESCE(SESSION_CONTEXT(N'usuario'), USER_NAME()).
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- obligatorio: hay un índice filtrado en DetalleReserva
GO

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

-- Códigos de pasajeros activos (para elegir pasajero en el canal web, sin nombres)
CREATE OR ALTER VIEW venta.v_PasajerosActivos
AS
SELECT PasajeroId, CodigoDemo
FROM cat.Pasajero
WHERE Activo = 1;
GO

-- Cambios auditados (perfil de supervisión; sin nombres de pasajeros)
CREATE OR ALTER VIEW aud.v_EventosReserva
AS
SELECT  e.EventoId,
        e.ReservaId,
        r.SalidaId,
        r.Canal,
        e.Actor,
        e.FechaUtc,
        e.Accion,
        e.EstadoAnterior,
        e.EstadoNuevo
FROM aud.EventoReserva AS e
JOIN venta.Reserva     AS r ON r.ReservaId = e.ReservaId;
GO

/* =====================================================================
   FUNCIÓN DE TABLA EN LÍNEA
   ===================================================================== */
CREATE OR ALTER FUNCTION venta.fn_TiempoRestante
(
    @ReservaId bigint,
    @AhoraUtc  datetime2(3)
)
RETURNS TABLE
AS
RETURN
    SELECT  r.ReservaId,
            r.Estado,
            r.VenceUtc,
            CASE WHEN r.Estado = 'RETENIDA' AND r.VenceUtc > @AhoraUtc
                 THEN DATEDIFF(SECOND, @AhoraUtc, r.VenceUtc)
                 ELSE 0 END AS SegundosRestantes
    FROM venta.Reserva AS r
    WHERE r.ReservaId = @ReservaId;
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

-- Cancela una retención y libera sus cupos (el historial se conserva)
CREATE OR ALTER PROCEDURE venta.usp_CancelarReserva
    @ReservaId bigint
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @SalidaId int, @Menor smallint, @Mayor smallint, @x smallint,
            @Estado varchar(12), @Dueno sysname, @Ahora datetime2(3),
            @Usuario sysname = COALESCE(CONVERT(sysname, SESSION_CONTEXT(N'usuario')), USER_NAME());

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

        SELECT @Estado = Estado, @Dueno = CreadaPor
        FROM venta.Reserva WITH (UPDLOCK, ROWLOCK)
        WHERE ReservaId = @ReservaId;

        IF @Dueno <> @Usuario
           AND ISNULL(IS_ROLEMEMBER('rol_boleteria'), 0) = 0
           AND ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 0
            THROW 50031, N'La reserva pertenece a otro usuario.', 1;

        IF @Estado <> 'RETENIDA'
            THROW 50032, N'Solo se puede cancelar una reserva retenida.', 1;

        SET @Ahora = SYSUTCDATETIME();

        UPDATE venta.Reserva SET Estado = 'CANCELADA' WHERE ReservaId = @ReservaId;

        UPDATE venta.DetalleReserva
        SET LiberadaUtc = @Ahora
        WHERE ReservaId = @ReservaId AND LiberadaUtc IS NULL;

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

-- Alta, edición, desactivación lógica y consulta de pasajeros de prueba (boletería)
CREATE OR ALTER PROCEDURE venta.usp_GestionarPasajero
    @Accion      varchar(10),               -- 'ALTA' | 'EDITAR' | 'DESACTIVAR' | 'CONSULTAR'
    @PasajeroId  int           = NULL OUTPUT,
    @CodigoDemo  nvarchar(20)  = NULL,
    @Nombre      nvarchar(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Accion = 'ALTA'
    BEGIN
        IF @CodigoDemo IS NULL OR @Nombre IS NULL
            THROW 50040, N'Para dar de alta se requieren el código y el nombre.', 1;

        INSERT cat.Pasajero (CodigoDemo, Nombre) VALUES (@CodigoDemo, @Nombre);
        SET @PasajeroId = CAST(SCOPE_IDENTITY() AS int);
    END
    ELSE IF @Accion = 'EDITAR'
    BEGIN
        UPDATE cat.Pasajero
        SET CodigoDemo = ISNULL(@CodigoDemo, CodigoDemo),
            Nombre     = ISNULL(@Nombre, Nombre)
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
        SELECT PasajeroId, CodigoDemo, Nombre, Activo
        FROM cat.Pasajero
        WHERE (@PasajeroId IS NULL OR PasajeroId = @PasajeroId)
          AND (@CodigoDemo IS NULL OR CodigoDemo = @CodigoDemo)
        ORDER BY CodigoDemo;
    END
    ELSE
        THROW 50042, N'Acción no válida. Use ALTA, EDITAR, DESACTIVAR o CONSULTAR.', 1;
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
   SEGURIDAD DE LA APLICACIÓN WEB (esquema seg)
   La aplicación verifica la clave con PBKDF2; la base nunca recibe la
   clave en texto plano. Tras 5 intentos fallidos la cuenta se bloquea
   15 minutos.
   ===================================================================== */
CREATE OR ALTER PROCEDURE seg.usp_ObtenerCredencial
    @Usuario nvarchar(50)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT Usuario, ClaveHash, Perfil, Activo, BloqueadoHastaUtc
    FROM seg.UsuarioApp
    WHERE Usuario = @Usuario;
END;
GO

CREATE OR ALTER PROCEDURE seg.usp_RegistrarAcceso
    @Usuario nvarchar(50),
    @Exitoso bit
AS
BEGIN
    SET NOCOUNT ON;

    IF @Exitoso = 1
        UPDATE seg.UsuarioApp
        SET IntentosFallidos = 0, BloqueadoHastaUtc = NULL, UltimoAccesoUtc = SYSUTCDATETIME()
        WHERE Usuario = @Usuario;
    ELSE
        UPDATE seg.UsuarioApp
        SET IntentosFallidos  = CASE WHEN IntentosFallidos >= 4 THEN 0 ELSE IntentosFallidos + 1 END,
            BloqueadoHastaUtc = CASE WHEN IntentosFallidos >= 4
                                     THEN DATEADD(MINUTE, 15, SYSUTCDATETIME())
                                     ELSE BloqueadoHastaUtc END
        WHERE Usuario = @Usuario;
END;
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

CREATE OR ALTER PROCEDURE seg.usp_ListarClavesProteccion
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Xml FROM seg.ClaveProteccion ORDER BY ClaveId;
END;
GO

CREATE OR ALTER PROCEDURE seg.usp_GuardarClaveProteccion
    @NombreAmigable nvarchar(100),
    @Xml            nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    INSERT seg.ClaveProteccion (NombreAmigable, Xml) VALUES (@NombreAmigable, @Xml);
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

-- Escenarios 1 y 3: reserva un asiento con el procedimiento real.
--   @EsperaMs = 0  -> llamada normal (la transacción la maneja usp_CrearReserva).
--   @EsperaMs > 0  -> se envuelve en una transacción que queda abierta @EsperaMs
--                     milisegundos; @Confirmar = 0 termina con ROLLBACK.
CREATE OR ALTER PROCEDURE lab.usp_ReservarConEspera
    @Asiento   smallint,
    @EsperaMs  int = 0,
    @Confirmar bit = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT OFF;   -- se controla el error para devolverlo como resultado

    DECLARE @S int = (SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'SALIDA_LABORATORIO'),
            @P int = (SELECT TOP (1) PasajeroId FROM cat.Pasajero WHERE Activo = 1 ORDER BY PasajeroId),
            @R bigint, @V datetime2(3),
            @Inicio datetime2(3) = SYSUTCDATETIME(),
            @Espera datetime = DATEADD(MILLISECOND, @EsperaMs, 0),
            @Resultado nvarchar(60), @Error int = NULL, @Mensaje nvarchar(400) = NULL;

    IF @EsperaMs <= 0
    BEGIN
        BEGIN TRY
            EXEC venta.usp_CrearReserva
                 @SalidaId = @S, @SolicitanteId = @P, @Asiento1 = @Asiento, @Pasajero1 = @P,
                 @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;
            SET @Resultado = N'Reserva registrada';
        END TRY
        BEGIN CATCH
            SELECT @Error = ERROR_NUMBER(), @Mensaje = ERROR_MESSAGE(), @Resultado = N'Rechazada';
        END CATCH;
    END
    ELSE
    BEGIN
        BEGIN TRY
            BEGIN TRANSACTION;

            EXEC venta.usp_CrearReserva
                 @SalidaId = @S, @SolicitanteId = @P, @Asiento1 = @Asiento, @Pasajero1 = @P,
                 @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;

            WAITFOR DELAY @Espera;   -- el asiento queda bloqueado mientras tanto

            IF @Confirmar = 1
            BEGIN
                COMMIT TRANSACTION;
                SET @Resultado = N'Reserva registrada';
            END
            ELSE
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Resultado = N'Reserva revertida (ROLLBACK)';
            END;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            SELECT @Error = ERROR_NUMBER(), @Mensaje = ERROR_MESSAGE(), @Resultado = N'Rechazada';
        END CATCH;
    END;

    SELECT @@SPID AS Spid, @Resultado AS Resultado, @R AS ReservaId, @Error AS Error, @Mensaje AS Mensaje,
           @Inicio AS InicioUtc, SYSUTCDATETIME() AS FinUtc;
END;
GO

-- Escenario 1: lee el asiento con el nivel indicado y mide cuánto esperó.
CREATE OR ALTER PROCEDURE lab.usp_LeerAsiento
    @Asiento smallint,
    @Nivel   varchar(20)    -- 'READ UNCOMMITTED' | 'READ COMMITTED'
AS
BEGIN
    SET NOCOUNT ON;
    SET LOCK_TIMEOUT 20000;

    DECLARE @S int = (SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'SALIDA_LABORATORIO'),
            @Inicio datetime2(3) = SYSUTCDATETIME(),
            @ReservaId bigint = NULL, @Error int = NULL, @Mensaje nvarchar(400) = NULL;

    BEGIN TRY
        IF @Nivel = 'READ UNCOMMITTED'
        BEGIN
            SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
            SELECT @ReservaId = ReservaId FROM venta.DetalleReserva
            WHERE SalidaId = @S AND NumeroAsiento = @Asiento AND LiberadaUtc IS NULL;
        END
        ELSE
        BEGIN
            SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
            -- READCOMMITTEDLOCK: lectura con bloqueos aunque la base use RCSI (Azure SQL)
            SELECT @ReservaId = ReservaId FROM venta.DetalleReserva WITH (READCOMMITTEDLOCK)
            WHERE SalidaId = @S AND NumeroAsiento = @Asiento AND LiberadaUtc IS NULL;
        END;
    END TRY
    BEGIN CATCH
        SELECT @Error = ERROR_NUMBER(), @Mensaje = ERROR_MESSAGE();
    END CATCH;

    SELECT @@SPID AS Spid, @Nivel AS Nivel,
           CASE WHEN @ReservaId IS NULL THEN N'Asiento libre' ELSE N'Asiento retenido' END AS Resultado,
           @ReservaId AS ReservaId, @Error AS Error, @Mensaje AS Mensaje,
           @Inicio AS InicioUtc, SYSUTCDATETIME() AS FinUtc;
END;
GO

-- Escenario 2: bloquea dos asientos en el orden recibido, con una pausa entre ambos.
-- No modifica datos: siempre termina con ROLLBACK.
CREATE OR ALTER PROCEDURE lab.usp_BloquearEnOrden
    @Primero        smallint,
    @Segundo        smallint,
    @EsperaMs       int = 3000,
    @PrioridadBaja  bit = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT OFF;
    SET LOCK_TIMEOUT 20000;
    IF @PrioridadBaja = 1 SET DEADLOCK_PRIORITY LOW;

    DECLARE @S int = (SELECT ValorEntero FROM cat.Parametro WHERE Clave = 'SALIDA_LABORATORIO'),
            @x smallint,
            @Inicio datetime2(3) = SYSUTCDATETIME(),
            @Espera datetime = DATEADD(MILLISECOND, @EsperaMs, 0),
            @Resultado nvarchar(60), @Error int = NULL, @Mensaje nvarchar(400) = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
        WHERE SalidaId = @S AND NumeroAsiento = @Primero;

        WAITFOR DELAY @Espera;

        SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
        WHERE SalidaId = @S AND NumeroAsiento = @Segundo;

        ROLLBACK TRANSACTION;
        SET @Resultado = N'Obtuvo ambos asientos';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @Error = ERROR_NUMBER(), @Mensaje = ERROR_MESSAGE(),
               @Resultado = CASE WHEN ERROR_NUMBER() = 1205 THEN N'Elegida como víctima del deadlock'
                                 ELSE N'Error' END;
    END CATCH;

    SELECT @@SPID AS Spid, CONCAT(@Primero, N' → ', @Segundo) AS Orden, @Resultado AS Resultado,
           @Error AS Error, @Mensaje AS Mensaje, @Inicio AS InicioUtc, SYSUTCDATETIME() AS FinUtc;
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

PRINT N'Script 02 completado: vistas, función, procedimientos y trigger creados.';
GO
