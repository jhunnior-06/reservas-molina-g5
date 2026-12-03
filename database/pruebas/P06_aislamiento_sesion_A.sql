/* =====================================================================
   P-06 Aislamiento (Escenario 1) – SESIÓN A
   Orden: 00_preparar_prueba → este script (paso 1) → sesión B →
          diagnóstico → este script (paso 3)
   ===================================================================== */
USE SistemaReservasMolina;
GO

/* ---- Paso 1: venta en curso. Ejecute desde aquí hasta "FIN PASO 1". ---- */
DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @P int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-20'),
        @R bigint, @V datetime2(3);

SELECT @@SPID AS SPID_SesionA;

BEGIN TRANSACTION;   -- queda ABIERTA a propósito

    EXEC venta.usp_CrearReserva
         @SalidaId = @S, @SolicitanteId = @P,
         @Asiento1 = 12, @Pasajero1 = @P,
         @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;

SELECT @R AS ReservaProvisional, @@TRANCOUNT AS TransaccionesAbiertas;
/* ---- FIN PASO 1. Ahora ejecute el paso 1 y el paso 2 de la sesión B. ---- */


/* ---- Paso 3: reversión. Cuando haya registrado la espera de B en la
        ventana de diagnóstico, seleccione SOLO la línea siguiente y ejecútela. ---- */
-- ROLLBACK TRANSACTION;
