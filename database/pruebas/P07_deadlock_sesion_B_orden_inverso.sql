/* =====================================================================
   P-07 Deadlock (Escenario 2) – SESIÓN B, ORDEN INVERSO (13 → 12)
   Ejecutar pocos segundos después de iniciar la sesión A.
   Resultado esperado: espera circular; SQL Server elige a B como víctima
   y devuelve el error 1205. A termina normalmente.

   DEADLOCK_PRIORITY LOW hace que la víctima sea siempre B, para que el
   ensayo sea reproducible.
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
    WHERE SalidaId = @S AND NumeroAsiento = 13;
    PRINT N'B: tengo el asiento 13. Pido el 12...';

    WAITFOR DELAY '00:00:02';

    SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
    WHERE SalidaId = @S AND NumeroAsiento = 12;   -- espera a A -> ciclo
    PRINT N'B: obtuve el asiento 12.';

    ROLLBACK TRANSACTION;
    SELECT 'B terminó sin error' AS Resultado, SYSUTCDATETIME() AS FinUtc;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    -- Evidencia: error 1205. La aplicación reintentaría la operación completa.
    SELECT 'B fue elegida como víctima' AS Resultado,
           ERROR_NUMBER() AS Error, ERROR_MESSAGE() AS Mensaje, SYSUTCDATETIME() AS FinUtc;
END CATCH;
GO
-- Después, abra la sección 3 de diagnostico_bloqueos.sql para ver el gráfico del deadlock.
