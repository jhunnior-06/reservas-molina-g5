/* =====================================================================
   P-07 Deadlock (Escenario 2) – SESIÓN A
   A bloquea el asiento 12 y, 10 segundos después, pide el 13.

   Ensayo 1 (orden inverso): ejecute este script y, antes de 10 s, ejecute
                             P07_deadlock_sesion_B_orden_inverso.sql
   Ensayo 2 (orden fijo):    ejecute este script y, antes de 10 s, ejecute
                             P07_deadlock_sesion_B_orden_fijo.sql
   Al final se hace ROLLBACK: el ensayo no deja reservas.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @x smallint;

SELECT @@SPID AS SPID_SesionA, SYSUTCDATETIME() AS InicioUtc;

BEGIN TRY
    BEGIN TRANSACTION;

    SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
    WHERE SalidaId = @S AND NumeroAsiento = 12;
    PRINT N'A: tengo el asiento 12. Espero 10 s antes de pedir el 13...';

    WAITFOR DELAY '00:00:10';

    SELECT @x = NumeroAsiento FROM venta.AsientoSalida WITH (UPDLOCK, ROWLOCK)
    WHERE SalidaId = @S AND NumeroAsiento = 13;
    PRINT N'A: obtuve el asiento 13.';

    ROLLBACK TRANSACTION;
    SELECT 'A terminó sin error' AS Resultado, SYSUTCDATETIME() AS FinUtc;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SELECT 'A fue elegida como víctima' AS Resultado,
           ERROR_NUMBER() AS Error, ERROR_MESSAGE() AS Mensaje, SYSUTCDATETIME() AS FinUtc;
END CATCH;
GO
