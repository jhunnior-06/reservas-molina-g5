/* =====================================================================
   P-02 Expiración (una sola ventana, dura poco más de 1 minuto)
   Se reduce la retención a 1 minuto, se retiene el asiento 20, se espera
   a que venza y se comprueba que:
     a) la confirmación se rechaza (error 50003);
     b) el proceso de expiración libera el cupo.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @P int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-25'),
        @R bigint, @V datetime2(3), @Expiradas int;

UPDATE cat.Parametro SET ValorEntero = 1 WHERE Clave = 'MINUTOS_RETENCION';

EXEC venta.usp_CrearReserva
     @SalidaId = @S, @SolicitanteId = @P,
     @Asiento1 = 20, @Pasajero1 = @P,
     @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;

SELECT 'Retención creada' AS Paso, @R AS ReservaId, SYSUTCDATETIME() AS AhoraUtc, @V AS VenceUtc;

WAITFOR DELAY '00:01:05';

-- a) Confirmar una retención vencida
BEGIN TRY
    EXEC venta.usp_ConfirmarReserva @ReservaId = @R;
    SELECT 'Confirmada (no esperado)' AS Paso;
END TRY
BEGIN CATCH
    SELECT 'Confirmación rechazada' AS Paso, ERROR_NUMBER() AS Error, ERROR_MESSAGE() AS Mensaje;
END CATCH;

SELECT 'Antes de expirar' AS Momento, NumeroAsiento, EstadoAsiento
FROM venta.v_DisponibilidadSalida WHERE SalidaId = @S AND NumeroAsiento = 20;

-- b) Proceso de expiración (el mismo que ejecuta la tarea programada)
EXEC venta.usp_ExpirarReserva @Expiradas = @Expiradas OUTPUT;

SELECT 'Después de expirar' AS Momento, NumeroAsiento, EstadoAsiento
FROM venta.v_DisponibilidadSalida WHERE SalidaId = @S AND NumeroAsiento = 20;

SELECT @Expiradas AS ReservasExpiradas, Estado, VenceUtc, SYSUTCDATETIME() AS AhoraUtc
FROM venta.Reserva WHERE ReservaId = @R;

UPDATE cat.Parametro SET ValorEntero = 10 WHERE Clave = 'MINUTOS_RETENCION';
GO
