/* =====================================================================
   P-09 Auditoría (una sola ventana)
   a) Una transacción revertida no deja eventos de auditoría.
   b) Una reserva confirmada deja sus eventos con actor y fecha.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @P int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-24'),
        @R bigint, @V datetime2(3),
        @EventosAntes int, @EventosDentro int, @EventosDespues int;

/* a) Transacción revertida */
SELECT @EventosAntes = COUNT(*) FROM aud.EventoReserva;

BEGIN TRANSACTION;
    EXEC venta.usp_CrearReserva @SalidaId = @S, @SolicitanteId = @P, @Asiento1 = 35, @Pasajero1 = @P,
         @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;
    SELECT @EventosDentro = COUNT(*) FROM aud.EventoReserva;
ROLLBACK TRANSACTION;

SELECT @EventosDespues = COUNT(*) FROM aud.EventoReserva;

SELECT @EventosAntes AS EventosAntes, @EventosDentro AS EventosDentroDeLaTransaccion,
       @EventosDespues AS EventosTrasRollback,
       CASE WHEN @EventosAntes = @EventosDespues THEN 'OK: el conteo no cambió' ELSE 'REVISAR' END AS Verificacion;

/* b) Cambios confirmados: crear (como boletería) y confirmar */
EXECUTE AS USER = N'u_boleteria';
    EXEC venta.usp_CrearReserva @SalidaId = @S, @SolicitanteId = @P, @Asiento1 = 36, @Pasajero1 = @P,
         @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;
    EXEC venta.usp_ConfirmarReserva @ReservaId = @R;
REVERT;

SELECT EventoId, ReservaId, Actor, FechaUtc, Accion, EstadoAnterior, EstadoNuevo
FROM aud.EventoReserva
WHERE ReservaId = @R
ORDER BY FechaUtc, EventoId;
GO
