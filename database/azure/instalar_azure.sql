/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   INSTALACIÓN EN AZURE SQL DATABASE (un solo script, generado)

   Generado con azure/generar_instalar_azure.py a partir de los scripts
   01, 02, 03, 04 y 09, sin la creación de la base, sin USE y sin el
   modelo de recuperación (Azure SQL no los admite).

   Pasos:
   1. Cree en Azure la base SistemaReservasMolina (Azure SQL Database).
   2. Conéctese a ESA base con SSMS o Azure Data Studio (no a master).
   3. Cambie las contraseñas de la sección 09 (al final del script).
   4. Ejecute el script completo (F5).

   Nota: Azure SQL tiene READ_COMMITTED_SNAPSHOT activado por defecto.
   Por eso las lecturas de demostración usan READCOMMITTEDLOCK, y la regla
   del asiento único se garantiza con UPDLOCK y el índice único filtrado,
   que funcionan igual con o sin RCSI.
   ===================================================================== */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Si la base ya está instalada, no se vuelve a ejecutar nada (evita errores y datos repetidos).
IF OBJECT_ID(N'cat.Parametro') IS NOT NULL
BEGIN
    PRINT N'La base ya está instalada. Para actualizarla use los scripts de actualización (por ejemplo, 10_registro_clientes.sql).';
    SET NOEXEC ON;
END;
GO

/* #####################################################################
   01_crear_base.sql (desde la creación de esquemas)
   ##################################################################### */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE SCHEMA cat   AUTHORIZATION dbo;   -- catálogos
GO
CREATE SCHEMA venta AUTHORIZATION dbo;   -- salidas y reservas
GO
CREATE SCHEMA aud   AUTHORIZATION dbo;   -- auditoría
GO
CREATE SCHEMA seg   AUTHORIZATION dbo;   -- usuarios de la aplicación web
GO
CREATE SCHEMA lab   AUTHORIZATION dbo;   -- laboratorio de concurrencia (demostraciones)
GO

/* ---------------------------------------------------------------------
   Catálogos
   --------------------------------------------------------------------- */
CREATE TABLE cat.Parametro (
    Clave        varchar(40)   NOT NULL CONSTRAINT PK_Parametro PRIMARY KEY,
    ValorEntero  int           NOT NULL CONSTRAINT CK_Parametro_Valor CHECK (ValorEntero > 0),
    Descripcion  nvarchar(200) NULL
);

CREATE TABLE cat.Terminal (
    TerminalId  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Terminal PRIMARY KEY,
    Nombre      nvarchar(100) NOT NULL,
    Ciudad      nvarchar(60)  NOT NULL,
    Direccion   nvarchar(160) NOT NULL
);

CREATE TABLE cat.Ruta (
    RutaId     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Ruta PRIMARY KEY,
    OrigenId   int NOT NULL CONSTRAINT FK_Ruta_Origen  REFERENCES cat.Terminal (TerminalId),
    DestinoId  int NOT NULL CONSTRAINT FK_Ruta_Destino REFERENCES cat.Terminal (TerminalId),
    Activa     bit NOT NULL CONSTRAINT DF_Ruta_Activa DEFAULT (1),
    CONSTRAINT CK_Ruta_OrigenDistintoDestino CHECK (OrigenId <> DestinoId),
    CONSTRAINT UQ_Ruta_OrigenDestino UNIQUE (OrigenId, DestinoId)
);

CREATE TABLE cat.Bus (
    BusId     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Bus PRIMARY KEY,
    Codigo    nvarchar(20) NOT NULL CONSTRAINT UQ_Bus_Codigo UNIQUE,
    Servicio  varchar(12)  NOT NULL CONSTRAINT CK_Bus_Servicio CHECK (Servicio IN ('ECONOMICO', 'VIP', 'SUITE')),
    Activo    bit NOT NULL CONSTRAINT DF_Bus_Activo DEFAULT (1)
);

-- Croquis (plantilla) de asientos de cada vehículo
CREATE TABLE cat.AsientoBus (
    BusId          int      NOT NULL CONSTRAINT FK_AsientoBus_Bus REFERENCES cat.Bus (BusId),
    NumeroAsiento  smallint NOT NULL CONSTRAINT CK_AsientoBus_Numero CHECK (NumeroAsiento > 0),
    Piso           tinyint  NOT NULL CONSTRAINT CK_AsientoBus_Piso CHECK (Piso IN (1, 2)),
    Tipo           varchar(12) NOT NULL CONSTRAINT CK_AsientoBus_Tipo CHECK (Tipo IN ('SEMICAMA', 'CAMA', 'CAMA180')),
    CONSTRAINT PK_AsientoBus PRIMARY KEY (BusId, NumeroAsiento)
);

CREATE TABLE cat.Pasajero (
    PasajeroId  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Pasajero PRIMARY KEY,
    CodigoDemo  nvarchar(20)  NOT NULL CONSTRAINT UQ_Pasajero_Codigo UNIQUE,
    Nombre      nvarchar(100) NOT NULL,
    Activo      bit NOT NULL CONSTRAINT DF_Pasajero_Activo DEFAULT (1)
);

/* ---------------------------------------------------------------------
   Venta
   --------------------------------------------------------------------- */
CREATE TABLE venta.Salida (
    SalidaId  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Salida PRIMARY KEY,
    RutaId    int NOT NULL CONSTRAINT FK_Salida_Ruta REFERENCES cat.Ruta (RutaId),
    BusId     int NOT NULL CONSTRAINT FK_Salida_Bus  REFERENCES cat.Bus (BusId),
    SaleUtc   datetime2(3) NOT NULL,
    Estado    varchar(12)  NOT NULL CONSTRAINT DF_Salida_Estado DEFAULT ('ABIERTA')
              CONSTRAINT CK_Salida_Estado CHECK (Estado IN ('ABIERTA', 'CERRADA', 'CANCELADA')),
    -- precio del pasaje en soles según el piso del asiento
    PrecioPiso1  decimal(8, 2) NOT NULL CONSTRAINT DF_Salida_PrecioPiso1 DEFAULT (90.00)
                 CONSTRAINT CK_Salida_PrecioPiso1 CHECK (PrecioPiso1 > 0),
    PrecioPiso2  decimal(8, 2) NOT NULL CONSTRAINT DF_Salida_PrecioPiso2 DEFAULT (70.00)
                 CONSTRAINT CK_Salida_PrecioPiso2 CHECK (PrecioPiso2 > 0),
    CONSTRAINT UQ_Salida_BusHora UNIQUE (BusId, SaleUtc)
);

-- Inventario de cupos: una fila estable por asiento y salida (sobre ella se toman los bloqueos)
CREATE TABLE venta.AsientoSalida (
    SalidaId       int      NOT NULL CONSTRAINT FK_AsientoSalida_Salida REFERENCES venta.Salida (SalidaId),
    NumeroAsiento  smallint NOT NULL CONSTRAINT CK_AsientoSalida_Numero CHECK (NumeroAsiento > 0),
    CONSTRAINT PK_AsientoSalida PRIMARY KEY (SalidaId, NumeroAsiento)
);

CREATE TABLE venta.Reserva (
    ReservaId      bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Reserva PRIMARY KEY,
    SalidaId       int NOT NULL CONSTRAINT FK_Reserva_Salida REFERENCES venta.Salida (SalidaId),
    SolicitanteId  int NOT NULL CONSTRAINT FK_Reserva_Solicitante REFERENCES cat.Pasajero (PasajeroId),
    Canal          varchar(12) NOT NULL CONSTRAINT CK_Reserva_Canal  CHECK (Canal  IN ('BOLETERIA', 'WEB')),
    -- SEPARADA = asiento asegurado con un adelanto; el saldo se paga en boletería
    Estado         varchar(12) NOT NULL CONSTRAINT CK_Reserva_Estado
                   CHECK (Estado IN ('RETENIDA', 'SEPARADA', 'CONFIRMADA', 'CANCELADA', 'EXPIRADA')),
    CreadaPor      sysname      NOT NULL,
    CreadaUtc      datetime2(3) NOT NULL CONSTRAINT DF_Reserva_CreadaUtc DEFAULT (SYSUTCDATETIME()),
    -- RETENIDA: fin de la retención. SEPARADA: hora límite para pagar el saldo.
    VenceUtc       datetime2(3) NOT NULL,
    ConfirmadaUtc  datetime2(3) NULL,
    MontoTotal     decimal(9, 2) NOT NULL CONSTRAINT DF_Reserva_MontoTotal  DEFAULT (0),
    MontoPagado    decimal(9, 2) NOT NULL CONSTRAINT DF_Reserva_MontoPagado DEFAULT (0),
    CONSTRAINT CK_Reserva_Vencimiento  CHECK (VenceUtc > CreadaUtc),
    CONSTRAINT CK_Reserva_Confirmacion CHECK (
           (Estado = 'CONFIRMADA' AND ConfirmadaUtc IS NOT NULL)
        OR (Estado IN ('RETENIDA', 'SEPARADA', 'EXPIRADA') AND ConfirmadaUtc IS NULL)
        OR  Estado = 'CANCELADA'),
    CONSTRAINT CK_Reserva_Montos CHECK (MontoTotal >= 0 AND MontoPagado >= 0 AND MontoPagado <= MontoTotal),
    -- permite que el detalle referencie la pareja (reserva, salida)
    CONSTRAINT UQ_Reserva_ReservaSalida UNIQUE (ReservaId, SalidaId)
);

CREATE TABLE venta.DetalleReserva (
    DetalleId      bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_DetalleReserva PRIMARY KEY,
    ReservaId      bigint   NOT NULL,
    SalidaId       int      NOT NULL,
    NumeroAsiento  smallint NOT NULL,
    PasajeroId     int      NOT NULL CONSTRAINT FK_Detalle_Pasajero REFERENCES cat.Pasajero (PasajeroId),
    LiberadaUtc    datetime2(3) NULL,     -- NULL = ocupación vigente
    -- todos los detalles pertenecen a la salida de su cabecera
    CONSTRAINT FK_Detalle_Reserva FOREIGN KEY (ReservaId, SalidaId)
        REFERENCES venta.Reserva (ReservaId, SalidaId),
    -- el asiento debe existir en el inventario de esa salida
    CONSTRAINT FK_Detalle_AsientoSalida FOREIGN KEY (SalidaId, NumeroAsiento)
        REFERENCES venta.AsientoSalida (SalidaId, NumeroAsiento),
    CONSTRAINT UQ_Detalle_ReservaAsiento UNIQUE (ReservaId, NumeroAsiento)
);

-- Pagos de cada reserva (simulados: no se guardan datos de tarjetas)
CREATE TABLE venta.Pago (
    PagoId         bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Pago PRIMARY KEY,
    ReservaId      bigint        NOT NULL CONSTRAINT FK_Pago_Reserva REFERENCES venta.Reserva (ReservaId),
    Tipo           varchar(10)   NOT NULL CONSTRAINT CK_Pago_Tipo  CHECK (Tipo  IN ('TOTAL', 'ADELANTO', 'SALDO')),
    Monto          decimal(9, 2) NOT NULL CONSTRAINT CK_Pago_Monto CHECK (Monto > 0),
    Canal          varchar(12)   NOT NULL CONSTRAINT CK_Pago_Canal CHECK (Canal IN ('BOLETERIA', 'WEB')),
    RegistradoPor  sysname       NOT NULL,
    FechaUtc       datetime2(3)  NOT NULL CONSTRAINT DF_Pago_Fecha DEFAULT (SYSUTCDATETIME())
);

/* ---------------------------------------------------------------------
   Auditoría
   --------------------------------------------------------------------- */
CREATE TABLE aud.EventoReserva (
    EventoId        bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_EventoReserva PRIMARY KEY,
    ReservaId       bigint       NOT NULL CONSTRAINT FK_Evento_Reserva REFERENCES venta.Reserva (ReservaId),
    Actor           sysname      NOT NULL,
    FechaUtc        datetime2(3) NOT NULL,
    Accion          varchar(16)  NOT NULL,
    EstadoAnterior  varchar(12)  NULL,    -- NULL en el evento de creación
    EstadoNuevo     varchar(12)  NOT NULL
);

/* ---------------------------------------------------------------------
   Usuarios de la aplicación web (las claves se guardan como hash PBKDF2)
   --------------------------------------------------------------------- */
CREATE TABLE seg.UsuarioApp (
    UsuarioId          int IDENTITY(1,1) NOT NULL CONSTRAINT PK_UsuarioApp PRIMARY KEY,
    Usuario            nvarchar(50)  NOT NULL CONSTRAINT UQ_UsuarioApp_Usuario UNIQUE,
    ClaveHash          varchar(200)  NOT NULL,
    Perfil             varchar(12)   NOT NULL CONSTRAINT CK_UsuarioApp_Perfil
                       CHECK (Perfil IN ('BOLETERIA', 'WEB', 'SUPERVISION')),
    Activo             bit           NOT NULL CONSTRAINT DF_UsuarioApp_Activo DEFAULT (1),
    IntentosFallidos   tinyint       NOT NULL CONSTRAINT DF_UsuarioApp_Intentos DEFAULT (0),
    BloqueadoHastaUtc  datetime2(3)  NULL,
    UltimoAccesoUtc    datetime2(3)  NULL,
    NombreCompleto     nvarchar(100) NULL,           -- datos de las cuentas creadas desde la web
    Correo             nvarchar(120) NULL,
    TipoDocumento      varchar(10)   NULL CONSTRAINT CK_UsuarioApp_TipoDoc
                       CHECK (TipoDocumento IN ('DNI', 'CE', 'PASAPORTE')),
    NumeroDocumento    varchar(12)   NULL,
    Telefono           varchar(15)   NULL,
    FechaNacimiento    date          NULL,
    CreadoUtc          datetime2(3)  NOT NULL CONSTRAINT DF_UsuarioApp_Creado DEFAULT (SYSUTCDATETIME())
);
-- Un correo solo puede pertenecer a una cuenta (las cuentas de personal no tienen correo).
CREATE UNIQUE INDEX UX_UsuarioApp_Correo ON seg.UsuarioApp (Correo) WHERE Correo IS NOT NULL;

-- Claves de ASP.NET Core Data Protection (cifran las cookies de sesión).
-- Se guardan en la base para que todas las instancias de la web compartan
-- las mismas claves (en Vercel puede haber varias instancias a la vez).
CREATE TABLE seg.ClaveProteccion (
    ClaveId        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ClaveProteccion PRIMARY KEY,
    NombreAmigable nvarchar(100) NOT NULL,
    Xml            nvarchar(max) NOT NULL,
    CreadaUtc      datetime2(3)  NOT NULL CONSTRAINT DF_ClaveProteccion_Creada DEFAULT (SYSUTCDATETIME())
);
GO

/* ---------------------------------------------------------------------
   Índices
   --------------------------------------------------------------------- */
-- Regla central: una sola ocupación activa por cupo (salida + asiento)
CREATE UNIQUE NONCLUSTERED INDEX UX_DetalleReserva_CupoActivo
    ON venta.DetalleReserva (SalidaId, NumeroAsiento)
    WHERE LiberadaUtc IS NULL;

-- Búsqueda de salidas por ruta y fecha
CREATE NONCLUSTERED INDEX IX_Salida_Ruta_Sale
    ON venta.Salida (RutaId, SaleUtc) INCLUDE (BusId, Estado);

-- Proceso de expiración de retenciones
CREATE NONCLUSTERED INDEX IX_Reserva_Estado_Vence
    ON venta.Reserva (Estado, VenceUtc);

-- Consulta de trazabilidad por reserva
CREATE NONCLUSTERED INDEX IX_EventoReserva_Reserva_Fecha
    ON aud.EventoReserva (ReservaId, FechaUtc);

-- Pagos de una reserva
CREATE NONCLUSTERED INDEX IX_Pago_Reserva
    ON venta.Pago (ReservaId);

-- Apoyo a la clave foránea hacia Pasajero
CREATE NONCLUSTERED INDEX IX_DetalleReserva_Pasajero
    ON venta.DetalleReserva (PasajeroId);
GO

/* ---------------------------------------------------------------------
   Parámetros configurables
   --------------------------------------------------------------------- */
INSERT cat.Parametro (Clave, ValorEntero, Descripcion)
VALUES ('MINUTOS_RETENCION',   10, N'Minutos que dura una retención antes de vencer (valor de prueba).'),
       ('PORCENTAJE_ADELANTO', 30, N'Porcentaje del total que se paga al separar un asiento con adelanto.'),
       ('HORAS_LIMITE_SALDO',   2, N'Horas antes de la salida hasta las que se puede pagar el saldo en boletería.');
GO

PRINT N'Script 01 completado: base SistemaReservasMolina creada.';
GO

/* #####################################################################
   02_programacion_servidor.sql
   ##################################################################### */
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

/* #####################################################################
   03_seguridad.sql
   ##################################################################### */
/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 03: roles, permisos de mínimo privilegio y usuarios de laboratorio

   Los perfiles solo reciben permisos sobre vistas y procedimientos, nunca
   sobre las tablas. Por encadenamiento de propiedad (todo pertenece a dbo),
   los procedimientos pueden leer y escribir las tablas por ellos.
   ===================================================================== */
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
CREATE LOGIN [MI-PC\Boleteria]   FROM WINDOWS;
CREATE LOGIN [MI-PC\WebDemo]     FROM WINDOWS;
CREATE LOGIN [MI-PC\Supervision] FROM WINDOWS;
GO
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

/* #####################################################################
   04_datos_demo.sql
   ##################################################################### */
/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 04: datos de demostración (todos ficticios, salvo las agencias
   públicas de la empresa en Huamanga)
   ===================================================================== */
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Terminales
INSERT cat.Terminal (Nombre, Ciudad, Direccion) VALUES
    (N'Oficina Huamanga',     N'Ayacucho', N'Av. Universitaria 160, Huamanga'),
    (N'Terminal Wari',        N'Ayacucho', N'Av. Los Artesanos N.° 1, Huamanga'),
    (N'Terminal Lima (demo)', N'Lima',     N'Dirección de prueba');

-- Rutas: Ayacucho–Lima (caso de estudio) y Lima–Ayacucho (para pruebas de rendimiento)
DECLARE @Wari int = (SELECT TerminalId FROM cat.Terminal WHERE Nombre = N'Terminal Wari'),
        @Lima int = (SELECT TerminalId FROM cat.Terminal WHERE Nombre = N'Terminal Lima (demo)');

INSERT cat.Ruta (OrigenId, DestinoId) VALUES (@Wari, @Lima), (@Lima, @Wari);

-- Buses y su croquis: 40 asientos; piso 1 = asientos 1 a 10 (cama 180), piso 2 = 11 a 40 (cama)
INSERT cat.Bus (Codigo, Servicio) VALUES (N'B-03', 'VIP'), (N'B-07', 'VIP');

INSERT cat.AsientoBus (BusId, NumeroAsiento, Piso, Tipo)
SELECT  b.BusId,
        n.Numero,
        CASE WHEN n.Numero <= 10 THEN 1 ELSE 2 END,
        CASE WHEN n.Numero <= 10 THEN 'CAMA180' ELSE 'CAMA' END
FROM cat.Bus AS b
CROSS JOIN (SELECT TOP (40) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS smallint) AS Numero
            FROM sys.all_objects) AS n;

-- Pasajeros de prueba (los tres primeros son los del ejemplo de normalización)
INSERT cat.Pasajero (CodigoDemo, Nombre) VALUES
    (N'P-20', N'Ana Rojas'),
    (N'P-21', N'Luis Soto'),
    (N'P-22', N'María León'),
    (N'P-23', N'Pasajero Demo 23'),
    (N'P-24', N'Pasajero Demo 24'),
    (N'P-25', N'Pasajero Demo 25');
GO

-- Salida de prueba: Ayacucho–Lima con el bus B-03, dentro de 7 días a las 21:00 de Lima (02:00 UTC del día siguiente)
DECLARE @RutaId int = (SELECT r.RutaId FROM cat.Ruta r
                       JOIN cat.Terminal o ON o.TerminalId = r.OrigenId
                       WHERE o.Nombre = N'Terminal Wari'),
        @Bus03  int = (SELECT BusId FROM cat.Bus WHERE Codigo = N'B-03'),
        @Bus07  int = (SELECT BusId FROM cat.Bus WHERE Codigo = N'B-07'),
        @Sale   datetime2(3) = DATEADD(HOUR, 26, CAST(DATEADD(DAY, 7, CAST(SYSUTCDATETIME() AS date)) AS datetime2(3))),
        @SalidaDemo int, @OtraSalida int;

-- Precios de prueba en soles: piso 1 (cama 180) S/ 90 y piso 2 (cama) S/ 70
EXEC venta.usp_ProgramarSalida @RutaId = @RutaId, @BusId = @Bus03, @SaleUtc = @Sale, @SalidaId = @SalidaDemo OUTPUT,
     @PrecioPiso1 = 90.00, @PrecioPiso2 = 70.00;

-- Segunda salida a la misma hora con otro bus: el asiento 12 de esta salida es un cupo distinto
EXEC venta.usp_ProgramarSalida @RutaId = @RutaId, @BusId = @Bus07, @SaleUtc = @Sale, @SalidaId = @OtraSalida OUTPUT,
     @PrecioPiso1 = 90.00, @PrecioPiso2 = 70.00;

-- La salida del bus B-07 se reserva para la página "Laboratorio de concurrencia"
INSERT cat.Parametro (Clave, ValorEntero, Descripcion)
VALUES ('SALIDA_LABORATORIO', @OtraSalida, N'Salida que usa el laboratorio de concurrencia de la aplicación web.');

SELECT @SalidaDemo AS SalidaDePrueba_B03, @OtraSalida AS SalidaLaboratorio_B07, @Sale AS SaleUtc;

SELECT * FROM venta.v_OcupacionSalida ORDER BY SalidaId;
GO

/* Usuarios de demostración de la aplicación web.
   Clave de todos: Molina#2026  (hash PBKDF2-SHA512, 100 000 iteraciones).
   Solo para instalaciones locales: en una base publicada, cambie estas claves.
   Para cambiar una clave, genere el hash con:
       dotnet run --project src/ReservasMolina.Web -- hash "NuevaClave"
   y actualice la columna ClaveHash. */
INSERT seg.UsuarioApp (Usuario, ClaveHash, Perfil) VALUES
    (N'boleteria1', 'PBKDF2-SHA512$100000$6pxtSbWr2uLJU5ajtmQVIg==$XcRPkBkkARlvK+yuwGwyq3FeFynoA91d69jZKCv0QQ8=', 'BOLETERIA'),
    (N'cliente1', 'PBKDF2-SHA512$100000$6YJ5utG/hTGxAm2yzi1w9A==$eAn0rfkfGBZp6wVRy1OAhkINFLuj/g2MW2TgsJtRuEI=', 'WEB'),
    (N'cliente2', 'PBKDF2-SHA512$100000$B0ZM/2Vy+yVQf6xT9xS8iA==$J2hsZVXXnDGvQnNqyD/kyn85+LdWAFpvkaiBkGxR5KM=', 'WEB'),
    (N'supervisor1', 'PBKDF2-SHA512$100000$HTPp9+2QU0d12VhI9DOq4A==$2C7M/KPMCbggyHjWeofVXu+MyEt8KAqxxjwiWtwSU1Y=', 'SUPERVISION');
GO

PRINT N'Script 04 completado: datos de demostración cargados.';
GO

/* #####################################################################
   09_usuarios_aplicacion.sql
   ##################################################################### */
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

SET NOEXEC OFF;
GO
