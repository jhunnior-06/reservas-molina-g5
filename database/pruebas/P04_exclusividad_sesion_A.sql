/* =====================================================================
   P-04 Exclusividad – SESIÓN A (boletería)
   A reserva el asiento 12 con el procedimiento real y mantiene la
   transacción abierta 15 segundos. Antes de que termine, ejecute
   P04_exclusividad_sesion_B.sql en otra ventana.
   Requisito previo: 00_preparar_prueba.sql
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

-- Las búsquedas se hacen como administrador, antes de cambiar de identidad
DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @P int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-20'),
        @R bigint, @V datetime2(3);

EXECUTE AS USER = N'u_boleteria';

SELECT @@SPID AS SPID_SesionA, USER_NAME() AS Identidad;

BEGIN TRANSACTION;
    EXEC venta.usp_CrearReserva
         @SalidaId = @S, @SolicitanteId = @P,
         @Asiento1 = 12, @Pasajero1 = @P,
         @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;

    PRINT N'A: retención registrada; la confirmo dentro de 15 s...';
    WAITFOR DELAY '00:00:15';
COMMIT TRANSACTION;

SELECT 'A obtuvo el asiento 12' AS Resultado, @R AS ReservaId, @V AS VenceUtc;

REVERT;
GO
