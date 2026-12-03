/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 04: datos de demostración (todos ficticios, salvo las agencias
   públicas de la empresa en Huamanga)
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Terminales
INSERT cat.Terminal (Nombre, Ciudad, Direccion) VALUES
    (N'Oficina Huamanga',     N'Ayacucho', N'Av. Universitaria 160, Huamanga'),
    (N'Terminal Wari',        N'Ayacucho', N'Av. Los Artesanos N.° 1, Huamanga'),
    (N'Terminal Lima (demo)', N'Lima',     N'Dirección de prueba');

-- Rutas: Ayacucho–Lima (caso de estudio) y Lima–Ayacucho (para pruebas de rendimiento)
DECLARE @Wari int = (SELECT TerminalId FROM cat.Terminal WHERE Nombre = N'Terminal Wari'),
        @Lima int = (SELECT TerminalId FROM cat.Terminal WHERE Nombre = N'Terminal Lima (demo)');

INSERT cat.Ruta (OrigenId, DestinoId) VALUES (@Wari, @Lima), (@Lima, @Wari);

-- Buses y su croquis: 40 asientos; piso 1 = asientos 1 a 10 (cama 180), piso 2 = 11 a 40 (cama)
INSERT cat.Bus (Codigo, Servicio) VALUES (N'B-03', 'VIP'), (N'B-07', 'VIP');

INSERT cat.AsientoBus (BusId, NumeroAsiento, Piso, Tipo)
SELECT  b.BusId,
        n.Numero,
        CASE WHEN n.Numero <= 10 THEN 1 ELSE 2 END,
        CASE WHEN n.Numero <= 10 THEN 'CAMA180' ELSE 'CAMA' END
FROM cat.Bus AS b
CROSS JOIN (SELECT TOP (40) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS smallint) AS Numero
            FROM sys.all_objects) AS n;

-- Pasajeros de prueba (los tres primeros son los del ejemplo de normalización)
INSERT cat.Pasajero (CodigoDemo, Nombre) VALUES
    (N'P-20', N'Ana Rojas'),
    (N'P-21', N'Luis Soto'),
    (N'P-22', N'María León'),
    (N'P-23', N'Pasajero Demo 23'),
    (N'P-24', N'Pasajero Demo 24'),
    (N'P-25', N'Pasajero Demo 25');
GO

-- Salida de prueba: Ayacucho–Lima con el bus B-03, dentro de 7 días a las 21:00 de Lima (02:00 UTC del día siguiente)
DECLARE @RutaId int = (SELECT r.RutaId FROM cat.Ruta r
                       JOIN cat.Terminal o ON o.TerminalId = r.OrigenId
                       WHERE o.Nombre = N'Terminal Wari'),
        @Bus03  int = (SELECT BusId FROM cat.Bus WHERE Codigo = N'B-03'),
        @Bus07  int = (SELECT BusId FROM cat.Bus WHERE Codigo = N'B-07'),
        @Sale   datetime2(3) = DATEADD(HOUR, 26, CAST(DATEADD(DAY, 7, CAST(SYSUTCDATETIME() AS date)) AS datetime2(3))),
        @SalidaDemo int, @OtraSalida int;

-- Precios de prueba en soles: piso 1 (cama 180) S/ 90 y piso 2 (cama) S/ 70
EXEC venta.usp_ProgramarSalida @RutaId = @RutaId, @BusId = @Bus03, @SaleUtc = @Sale, @SalidaId = @SalidaDemo OUTPUT,
     @PrecioPiso1 = 90.00, @PrecioPiso2 = 70.00;

-- Segunda salida a la misma hora con otro bus: el asiento 12 de esta salida es un cupo distinto
EXEC venta.usp_ProgramarSalida @RutaId = @RutaId, @BusId = @Bus07, @SaleUtc = @Sale, @SalidaId = @OtraSalida OUTPUT,
     @PrecioPiso1 = 90.00, @PrecioPiso2 = 70.00;

-- La salida del bus B-07 se reserva para la página "Laboratorio de concurrencia"
INSERT cat.Parametro (Clave, ValorEntero, Descripcion)
VALUES ('SALIDA_LABORATORIO', @OtraSalida, N'Salida que usa el laboratorio de concurrencia de la aplicación web.');

SELECT @SalidaDemo AS SalidaDePrueba_B03, @OtraSalida AS SalidaLaboratorio_B07, @Sale AS SaleUtc;

SELECT * FROM venta.v_OcupacionSalida ORDER BY SalidaId;
GO

/* Usuarios de demostración de la aplicación web.
   Clave de todos: Molina#2026  (hash PBKDF2-SHA512, 100 000 iteraciones).
   Solo para instalaciones locales: en una base publicada, cambie estas claves.
   Para cambiar una clave, genere el hash con:
       dotnet run --project src/ReservasMolina.Web -- hash "NuevaClave"
   y actualice la columna ClaveHash. */
INSERT seg.UsuarioApp (Usuario, ClaveHash, Perfil) VALUES
    (N'boleteria1', 'PBKDF2-SHA512$100000$6pxtSbWr2uLJU5ajtmQVIg==$XcRPkBkkARlvK+yuwGwyq3FeFynoA91d69jZKCv0QQ8=', 'BOLETERIA'),
    (N'cliente1', 'PBKDF2-SHA512$100000$6YJ5utG/hTGxAm2yzi1w9A==$eAn0rfkfGBZp6wVRy1OAhkINFLuj/g2MW2TgsJtRuEI=', 'WEB'),
    (N'cliente2', 'PBKDF2-SHA512$100000$B0ZM/2Vy+yVQf6xT9xS8iA==$J2hsZVXXnDGvQnNqyD/kyn85+LdWAFpvkaiBkGxR5KM=', 'WEB'),
    (N'supervisor1', 'PBKDF2-SHA512$100000$HTPp9+2QU0d12VhI9DOq4A==$2C7M/KPMCbggyHjWeofVXu+MyEt8KAqxxjwiWtwSU1Y=', 'SUPERVISION');
GO

PRINT N'Script 04 completado: datos de demostración cargados.';
GO
