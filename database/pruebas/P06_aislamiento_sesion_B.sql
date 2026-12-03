/* =====================================================================
   P-06 Aislamiento (Escenario 1) – SESIÓN B
   Ejecute cada paso por separado (seleccione el bloque y pulse F5).
   ===================================================================== */
USE SistemaReservasMolina;
GO

/* ---- Paso 1: lectura con READ UNCOMMITTED (lectura sucia) ---- */
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId);

SELECT  @@SPID AS SPID_SesionB, 'READ UNCOMMITTED' AS Nivel,
        d.DetalleId, d.ReservaId, d.NumeroAsiento, d.LiberadaUtc
FROM venta.DetalleReserva AS d
WHERE d.SalidaId = @S AND d.NumeroAsiento = 12 AND d.LiberadaUtc IS NULL;
-- Resultado esperado: aparece la fila provisional que A todavía no confirmó.
GO

/* ---- Paso 2: lectura con READ COMMITTED basado en bloqueos ----
   Esta consulta QUEDARÁ EN ESPERA mientras A tenga la transacción abierta.
   Registre la espera con diagnostico_bloqueos.sql y luego haga ROLLBACK en A. */
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId);

SELECT  @@SPID AS SPID_SesionB, 'READ COMMITTED (bloqueos)' AS Nivel,
        d.DetalleId, d.ReservaId, d.NumeroAsiento, d.LiberadaUtc
FROM venta.DetalleReserva AS d WITH (READCOMMITTEDLOCK)
WHERE d.SalidaId = @S AND d.NumeroAsiento = 12 AND d.LiberadaUtc IS NULL;
-- Resultado esperado tras el ROLLBACK de A: ninguna fila (el asiento sigue libre).

SELECT NumeroAsiento, EstadoAsiento
FROM venta.v_DisponibilidadSalida
WHERE SalidaId = @S AND NumeroAsiento = 12;
GO
