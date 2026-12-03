/* =====================================================================
   IS-382 Gestión de Entornos de Bases de Datos – Proyecto final, Grupo 5
   Sistema de reservas de asientos – Transportes Molina Perú (Huamanga)

   Script 01: base de datos, esquemas, tablas, restricciones e índices
   Requisito: SQL Server 2016 SP1 o posterior (incluida la edición Express)

   ATENCIÓN: si la base ya existe, este script la elimina y la vuelve a
   crear. Úselo solo en el entorno de laboratorio.
   ===================================================================== */
USE master;
GO

IF DB_ID(N'SistemaReservasMolina') IS NOT NULL
BEGIN
    ALTER DATABASE SistemaReservasMolina SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE SistemaReservasMolina;
END;
GO

CREATE DATABASE SistemaReservasMolina;
GO

-- Modelo de recuperación simple (política de respaldo del piloto) y
-- READ COMMITTED basado en bloqueos para las demostraciones de aislamiento.
ALTER DATABASE SistemaReservasMolina SET RECOVERY SIMPLE;
ALTER DATABASE SistemaReservasMolina SET READ_COMMITTED_SNAPSHOT OFF;
ALTER DATABASE SistemaReservasMolina SET ALLOW_SNAPSHOT_ISOLATION OFF;
GO

USE SistemaReservasMolina;
GO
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
