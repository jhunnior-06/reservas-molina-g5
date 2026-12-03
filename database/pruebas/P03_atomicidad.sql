/* =====================================================================
   P-03 Atomicidad (una sola ventana)
   Se piden los asientos 12 y 13 cuando el 12 ya está ocupado.
   Resultado esperado: la reserva conjunta se rechaza completa y el 13
   sigue libre; no aumenta el número de cabeceras ni de detalles.
   Requisito previo: ejecutar P-04 (el asiento 12 queda ocupado).
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @P1 int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-23'),
        @P2 int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-24'),
        @R bigint, @V datetime2(3),
        @CabecerasAntes int, @DetallesAntes int;

SELECT @CabecerasAntes = COUNT(*) FROM venta.Reserva        WHERE SalidaId = @S;
SELECT @DetallesAntes  = COUNT(*) FROM venta.DetalleReserva WHERE SalidaId = @S;

SELECT 'Antes' AS Momento, NumeroAsiento, EstadoAsiento
FROM venta.v_DisponibilidadSalida
WHERE SalidaId = @S AND NumeroAsiento IN (12, 13);

BEGIN TRY
    EXEC venta.usp_CrearReserva
         @SalidaId = @S, @SolicitanteId = @P1,
         @Asiento1 = 13, @Pasajero1 = @P1,
         @Asiento2 = 12, @Pasajero2 = @P2,
         @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;
    SELECT 'Reserva creada (no esperado)' AS Resultado, @R AS ReservaId;
END TRY
BEGIN CATCH
    SELECT 'Reserva conjunta rechazada' AS Resultado,
           ERROR_NUMBER() AS Error, ERROR_MESSAGE() AS Mensaje;
END CATCH;

SELECT 'Después' AS Momento, NumeroAsiento, EstadoAsiento
FROM venta.v_DisponibilidadSalida
WHERE SalidaId = @S AND NumeroAsiento IN (12, 13);

SELECT  @CabecerasAntes AS CabecerasAntes,
        (SELECT COUNT(*) FROM venta.Reserva WHERE SalidaId = @S) AS CabecerasDespues,
        @DetallesAntes  AS DetallesAntes,
        (SELECT COUNT(*) FROM venta.DetalleReserva WHERE SalidaId = @S) AS DetallesDespues;
GO
