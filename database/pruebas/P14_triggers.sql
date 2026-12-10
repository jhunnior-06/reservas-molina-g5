/* =====================================================================
   P-14 Triggers (una sola ventana)
   a) Borrar o modificar un evento de auditoría -> rechazado.
   b) Modificar un pago -> rechazado.
   c) Cambiar el teléfono de un pasajero -> queda registrado en
      aud.CambioPasajero con el valor anterior y el nuevo.
   Todo se hace dentro de transacciones que se revierten: la base queda
   igual que antes.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

DECLARE @Resultados TABLE (Orden int IDENTITY, Prueba nvarchar(80), Esperado nvarchar(20), Obtenido nvarchar(300));

/* a) Auditoría protegida */
BEGIN TRY
    BEGIN TRANSACTION;
    DELETE TOP (1) FROM aud.EventoReserva;
    INSERT @Resultados VALUES (N'Borrar un evento de auditoría', N'Rechazado',
        CASE WHEN @@ROWCOUNT = 0 THEN N'No había eventos para probar' ELSE N'PERMITIDO (error)' END);
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @Resultados VALUES (N'Borrar un evento de auditoría', N'Rechazado',
        CONCAT(N'Rechazado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()));
END CATCH;

BEGIN TRY
    BEGIN TRANSACTION;
    UPDATE TOP (1) aud.EventoReserva SET Actor = N'otro';
    INSERT @Resultados VALUES (N'Modificar un evento de auditoría', N'Rechazado',
        CASE WHEN @@ROWCOUNT = 0 THEN N'No había eventos para probar' ELSE N'PERMITIDO (error)' END);
    ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @Resultados VALUES (N'Modificar un evento de auditoría', N'Rechazado',
        CONCAT(N'Rechazado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()));
END CATCH;

/* b) Pago protegido (se crea un pago de prueba dentro de la transacción) */
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @Reserva bigint = (SELECT TOP (1) ReservaId FROM venta.Reserva ORDER BY ReservaId);
    IF @Reserva IS NULL
        INSERT @Resultados VALUES (N'Modificar un pago', N'Rechazado', N'No hay reservas para probar');
    ELSE
    BEGIN
        INSERT venta.Pago (ReservaId, Tipo, Monto, Canal, RegistradoPor)
        VALUES (@Reserva, 'TOTAL', 1.00, 'BOLETERIA', N'prueba P-14');
        UPDATE venta.Pago SET Monto = 999.00 WHERE PagoId = SCOPE_IDENTITY();
        INSERT @Resultados VALUES (N'Modificar un pago', N'Rechazado', N'PERMITIDO (error)');
    END;
    IF @@TRANCOUNT > 0 ROLLBACK;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT @Resultados VALUES (N'Modificar un pago', N'Rechazado',
        CONCAT(N'Rechazado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()));
END CATCH;

/* c) Cambio de datos del pasajero queda registrado */
BEGIN TRANSACTION;
DECLARE @Pasajero int = (SELECT TOP (1) PasajeroId FROM cat.Pasajero ORDER BY PasajeroId),
        @UltimoCambio bigint = ISNULL((SELECT MAX(CambioId) FROM aud.CambioPasajero), 0);

UPDATE cat.Pasajero
SET Telefono = CASE WHEN Telefono = '911111111' THEN '922222222' ELSE '911111111' END
WHERE PasajeroId = @Pasajero;

INSERT @Resultados
SELECT N'Cambiar teléfono del pasajero ' + CONVERT(nvarchar(10), @Pasajero), N'Registrado',
       CONCAT(N'Registrado: ', Campo, N' de "', ISNULL(ValorAnterior, N'(vacío)'), N'" a "', ValorNuevo,
              N'" por ', Actor)
FROM aud.CambioPasajero
WHERE CambioId > @UltimoCambio AND PasajeroId = @Pasajero;

ROLLBACK;   -- la prueba no deja cambios

SELECT Orden, Prueba, Esperado, Obtenido FROM @Resultados ORDER BY Orden;
GO
