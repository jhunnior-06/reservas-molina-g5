/* =====================================================================
   P-07 Mitigación – SESIÓN B, ORDEN FIJO (12 → 13, igual que A)
   Ejecutar pocos segundos después de iniciar la sesión A.
   Resultado esperado: B espera a que A libere el asiento 12 (espera
   lineal, visible en diagnostico_bloqueos.sql) y termina SIN error 1205.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;
SET DEADLOCK_PRIORITY LOW;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @x smallint;

SELECT @@SPID AS SPID_SesionB, SYSUTCDATETIME() AS InicioUtc;

BEGIN TRY
    BEGIN TRANSACTION;

    SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
    WHERE SalidaId = @S AND NumeroAsiento = 12;   -- espera a que A termine
    PRINT N'B: obtuve el asiento 12.';

    SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
    WHERE SalidaId = @S AND NumeroAsiento = 13;
    PRINT N'B: obtuve el asiento 13.';

    ROLLBACK TRANSACTION;
    SELECT 'B terminó sin error 1205' AS Resultado, SYSUTCDATETIME() AS FinUtc;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SELECT 'Error inesperado' AS Resultado,
           ERROR_NUMBER() AS Error, ERROR_MESSAGE() AS Mensaje, SYSUTCDATETIME() AS FinUtc;
END CATCH;
GO
