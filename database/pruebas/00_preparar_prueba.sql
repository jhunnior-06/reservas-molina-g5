/* =====================================================================
   Pruebas – Paso previo a cada ensayo
   Libera todos los asientos de la salida de prueba (bus B-03) y registra
   la disponibilidad inicial. Ejecutar como administrador (dbo).
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId);

BEGIN TRANSACTION;
    UPDATE venta.Reserva
    SET Estado = 'CANCELADA'
    WHERE SalidaId = @S AND Estado IN ('RETENIDA', 'CONFIRMADA');

    UPDATE venta.DetalleReserva
    SET LiberadaUtc = SYSUTCDATETIME()
    WHERE SalidaId = @S AND LiberadaUtc IS NULL;
COMMIT TRANSACTION;

UPDATE cat.Parametro SET ValorEntero = 10 WHERE Clave = 'MINUTOS_RETENCION';

-- Disponibilidad inicial (evidencia de cada ensayo)
SELECT @S AS SalidaDePrueba, SYSUTCDATETIME() AS FechaUtc, @@VERSION AS VersionSqlServer;
SELECT NumeroAsiento, EstadoAsiento
FROM venta.v_DisponibilidadSalida
WHERE SalidaId = @S AND NumeroAsiento IN (12, 13)
ORDER BY NumeroAsiento;

SELECT name AS BaseDeDatos, is_read_committed_snapshot_on AS RCSI_Activo
FROM sys.databases WHERE name = DB_NAME();
GO
