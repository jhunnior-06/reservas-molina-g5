/* =====================================================================
   P-04 Exclusividad – SESIÓN B (canal web)
   Ejecutar mientras la sesión A espera. B intenta el mismo asiento 12:
   queda en espera por el bloqueo UPDLOCK de A y, cuando A confirma,
   encuentra el asiento ocupado y recibe el conflicto controlado 50001.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @P int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-22'),
        @R bigint, @V datetime2(3),
        @Resultado nvarchar(400);

EXECUTE AS USER = N'u_web';

BEGIN TRY
    EXEC venta.usp_CrearReserva
         @SalidaId = @S, @SolicitanteId = @P,
         @Asiento1 = 12, @Pasajero1 = @P,
         @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;
    SET @Resultado = N'B obtuvo el asiento (no esperado)';
END TRY
BEGIN CATCH
    SET @Resultado = CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE());
END CATCH;

REVERT;

SELECT @@SPID AS SPID_SesionB, @Resultado AS Resultado;

-- Evidencia: debe existir un único detalle activo para el asiento 12
SELECT COUNT(*) AS DetallesActivosAsiento12
FROM venta.DetalleReserva
WHERE SalidaId = @S AND NumeroAsiento = 12 AND LiberadaUtc IS NULL;
GO
