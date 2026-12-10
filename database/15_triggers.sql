/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   15. TRIGGERS DE PROTECCIÓN Y TRAZABILIDAD (actualización)

   Se suman al trigger venta.tr_Reserva_Auditar (script 02):
   - aud.tr_EventoReserva_Proteger: el historial de auditoría no se puede
     modificar ni borrar (INSTEAD OF UPDATE, DELETE).
   - venta.tr_Pago_Proteger: un pago registrado no se modifica ni se
     borra; un error se corrige con otro movimiento (INSTEAD OF UPDATE, DELETE).
   - cat.tr_Pasajero_Auditar: registra en aud.CambioPasajero quién cambió
     los datos de un pasajero, cuándo, y el valor anterior y el nuevo
     (AFTER UPDATE, procesamiento por conjuntos).
   Ningún procedimiento de la aplicación modifica ni borra pagos o eventos,
   por eso estos triggers no cambian el funcionamiento de la página.
   Requiere los scripts 12 y 13. Se puede ejecutar más de una vez.

   En Azure: conéctese a la base SistemaReservasMolina (no a master) y
   ejecute el script completo (F5).
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Tabla de cambios de datos de pasajeros */
IF OBJECT_ID('aud.CambioPasajero', 'U') IS NULL
    CREATE TABLE aud.CambioPasajero (
        CambioId        bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_CambioPasajero PRIMARY KEY,
        PasajeroId      int           NOT NULL CONSTRAINT FK_CambioPasajero_Pasajero
                                      REFERENCES cat.Pasajero (PasajeroId),
        Campo           varchar(20)   NOT NULL,
        ValorAnterior   nvarchar(120) NULL,
        ValorNuevo      nvarchar(120) NULL,
        Actor           sysname       NOT NULL,
        FechaUtc        datetime2(3)  NOT NULL CONSTRAINT DF_CambioPasajero_Fecha DEFAULT (SYSUTCDATETIME())
    );
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_CambioPasajero_Pasajero'
               AND object_id = OBJECT_ID('aud.CambioPasajero'))
    CREATE INDEX IX_CambioPasajero_Pasajero ON aud.CambioPasajero (PasajeroId, FechaUtc);
GO

/* 2. El historial de auditoría no se modifica ni se borra */
CREATE OR ALTER TRIGGER aud.tr_EventoReserva_Proteger
ON aud.EventoReserva
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;   -- la sentencia no afectó filas

    THROW 50080, N'El historial de auditoría no se puede modificar ni borrar.', 1;
END;
GO

/* 3. Los pagos registrados no se modifican ni se borran */
CREATE OR ALTER TRIGGER venta.tr_Pago_Proteger
ON venta.Pago
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    THROW 50081, N'Un pago registrado no se puede modificar ni borrar; registre un movimiento de corrección.', 1;
END;
GO

/* 4. Trazabilidad de los datos personales del pasajero (por conjuntos) */
CREATE OR ALTER TRIGGER cat.tr_Pasajero_Auditar
ON cat.Pasajero
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    DECLARE @Actor sysname = LEFT(COALESCE(CONVERT(nvarchar(64), SESSION_CONTEXT(N'usuario')) + N' (' + USER_NAME() + N')',
                                           USER_NAME()), 128);

    -- Una fila por cada campo que cambió (CROSS APPLY sobre los pares anterior/nuevo).
    INSERT aud.CambioPasajero (PasajeroId, Campo, ValorAnterior, ValorNuevo, Actor)
    SELECT i.PasajeroId, c.Campo, c.Anterior, c.Nuevo, @Actor
    FROM inserted AS i
    JOIN deleted  AS d ON d.PasajeroId = i.PasajeroId
    CROSS APPLY (VALUES
        ('Codigo',          CONVERT(nvarchar(120), d.CodigoDemo),      CONVERT(nvarchar(120), i.CodigoDemo)),
        ('Nombres',         CONVERT(nvarchar(120), d.Nombre),          CONVERT(nvarchar(120), i.Nombre)),
        ('Apellidos',       CONVERT(nvarchar(120), d.Apellidos),       CONVERT(nvarchar(120), i.Apellidos)),
        ('TipoDocumento',   CONVERT(nvarchar(120), d.TipoDocumento),   CONVERT(nvarchar(120), i.TipoDocumento)),
        ('NumeroDocumento', CONVERT(nvarchar(120), d.NumeroDocumento), CONVERT(nvarchar(120), i.NumeroDocumento)),
        ('Telefono',        CONVERT(nvarchar(120), d.Telefono),        CONVERT(nvarchar(120), i.Telefono)),
        ('Edad',            CONVERT(nvarchar(120), d.Edad),            CONVERT(nvarchar(120), i.Edad)),
        ('Activo',          CONVERT(nvarchar(120), d.Activo),          CONVERT(nvarchar(120), i.Activo))
    ) AS c (Campo, Anterior, Nuevo)
    WHERE EXISTS (SELECT c.Anterior EXCEPT SELECT c.Nuevo);   -- distinto, considerando NULL
END;
GO

/* 5. Supervisión puede consultar los cambios */
IF DATABASE_PRINCIPAL_ID('rol_supervision') IS NOT NULL
    GRANT SELECT ON aud.CambioPasajero TO rol_supervision;
GO

PRINT N'Triggers de protección y trazabilidad instalados.';
GO
