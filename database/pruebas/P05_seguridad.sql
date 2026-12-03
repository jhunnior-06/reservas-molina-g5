/* =====================================================================
   P-05 Seguridad (una sola ventana)
   Cada intento se ejecuta con EXECUTE AS USER y se anota si fue
   permitido o denegado. Al final se muestra la tabla de resultados.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;

DECLARE @S int = (SELECT TOP (1) s.SalidaId FROM venta.Salida AS s
                  JOIN cat.Bus AS b ON b.BusId = s.BusId
                  WHERE b.Codigo = N'B-03' ORDER BY s.SaleUtc, s.SalidaId),
        @P int = (SELECT PasajeroId FROM cat.Pasajero WHERE CodigoDemo = N'P-23'),
        @Rbol bigint, @Rweb bigint, @R bigint, @V datetime2(3), @n int,
        @Res nvarchar(400);

DECLARE @Resultados TABLE (Orden int IDENTITY, Perfil sysname, Accion nvarchar(120),
                           Esperado varchar(10), Obtenido nvarchar(400));

/* 1. Boletería crea una retención (asiento 30) -> permitido */
EXECUTE AS USER = N'u_boleteria';
BEGIN TRY
    EXEC venta.usp_CrearReserva @SalidaId = @S, @SolicitanteId = @P, @Asiento1 = 30, @Pasajero1 = @P,
         @ReservaId = @Rbol OUTPUT, @VenceUtc = @V OUTPUT;
    SET @Res = CONCAT(N'Permitido (reserva ', @Rbol, N')');
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_boleteria', N'Crear retención con usp_CrearReserva', 'PERMITIDO', @Res);

/* 2. Boletería intenta leer la tabla Reserva directamente -> denegado */
EXECUTE AS USER = N'u_boleteria';
BEGIN TRY
    SELECT @n = COUNT(*) FROM venta.Reserva;
    SET @Res = N'Permitido';
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_boleteria', N'SELECT directo sobre venta.Reserva', 'DENEGADO', @Res);

/* 3. Canal web crea su propia retención (asiento 31) -> permitido */
EXECUTE AS USER = N'u_web';
BEGIN TRY
    EXEC venta.usp_CrearReserva @SalidaId = @S, @SolicitanteId = @P, @Asiento1 = 31, @Pasajero1 = @P,
         @ReservaId = @Rweb OUTPUT, @VenceUtc = @V OUTPUT;
    SET @Res = CONCAT(N'Permitido (reserva ', @Rweb, N')');
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_web', N'Crear su propia retención', 'PERMITIDO', @Res);

/* 4. Canal web consulta su propia reserva -> permitido */
EXECUTE AS USER = N'u_web';
BEGIN TRY
    EXEC venta.usp_ConsultarReserva @ReservaId = @Rweb;
    SET @Res = N'Permitido';
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_web', N'Consultar su propia reserva', 'PERMITIDO', @Res);

/* 5. Otro usuario web intenta consultar esa reserva -> denegado (50031) */
EXECUTE AS USER = N'u_web2';
BEGIN TRY
    EXEC venta.usp_ConsultarReserva @ReservaId = @Rweb;
    SET @Res = N'Permitido';
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_web2', N'Consultar la reserva de otro usuario', 'DENEGADO', @Res);

/* 6. Supervisión consulta la ocupación -> permitido */
EXECUTE AS USER = N'u_supervisor';
BEGIN TRY
    SELECT @n = COUNT(*) FROM venta.v_OcupacionSalida;
    SET @Res = N'Permitido';
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_supervisor', N'Consultar v_OcupacionSalida', 'PERMITIDO', @Res);

/* 7. Supervisión intenta reservar -> denegado (229) */
EXECUTE AS USER = N'u_supervisor';
BEGIN TRY
    EXEC venta.usp_CrearReserva @SalidaId = @S, @SolicitanteId = @P, @Asiento1 = 32, @Pasajero1 = @P,
         @ReservaId = @R OUTPUT, @VenceUtc = @V OUTPUT;
    SET @Res = N'Permitido';
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_supervisor', N'Ejecutar usp_CrearReserva', 'DENEGADO', @Res);

/* 8. Supervisión intenta ver los nombres de pasajeros -> denegado (229) */
EXECUTE AS USER = N'u_supervisor';
BEGIN TRY
    SELECT @n = COUNT(*) FROM cat.Pasajero;
    SET @Res = N'Permitido';
END TRY BEGIN CATCH SET @Res = CONCAT(N'Denegado: ', ERROR_NUMBER(), N' ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT @Resultados VALUES (N'u_supervisor', N'SELECT directo sobre cat.Pasajero', 'DENEGADO', @Res);

SELECT  Orden, Perfil, Accion, Esperado, Obtenido,
        CASE WHEN LEFT(Obtenido, 8) = LEFT(CASE Esperado WHEN 'PERMITIDO' THEN N'Permitido' ELSE N'Denegado' END, 8)
             THEN 'OK' ELSE 'REVISAR' END AS Verificacion
FROM @Resultados ORDER BY Orden;

-- Canal registrado para cada retención (lo deduce el servidor)
SELECT ReservaId, Canal, CreadaPor FROM venta.Reserva WHERE ReservaId IN (@Rbol, @Rweb);

-- Limpieza: se cancelan las retenciones de prueba
IF @Rbol IS NOT NULL EXEC venta.usp_CancelarReserva @ReservaId = @Rbol;
IF @Rweb IS NOT NULL EXEC venta.usp_CancelarReserva @ReservaId = @Rweb;
GO
