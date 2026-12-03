/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 08: mantenimiento y comparación de rendimiento (prueba P-10)

   Parte A: revisión de integridad, tamaño, índices, estadísticas y esperas.
   Parte B: carga un volumen de laboratorio y compara la consulta de
            disponibilidad SIN y CON el índice IX_Salida_Ruta_Sale.
   Para ver los planes reales active "Incluir plan de ejecución real"
   (Ctrl + M) antes de ejecutar la parte B.
   ===================================================================== */
USE SistemaReservasMolina;
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   PARTE A – Mantenimiento
   ===================================================================== */
-- Integridad
DBCC CHECKDB (N'SistemaReservasMolina') WITH NO_INFOMSGS;

-- Tamaño de la base y de los archivos
EXEC sp_spaceused;
SELECT name AS ArchivoLogico, type_desc AS Tipo, size * 8 / 1024 AS TamanoMB, physical_name AS Ruta
FROM sys.database_files;

-- Fragmentación de índices
SELECT  OBJECT_SCHEMA_NAME(ips.object_id) + '.' + OBJECT_NAME(ips.object_id) AS Tabla,
        i.name AS Indice,
        ips.index_type_desc AS Tipo,
        ips.page_count AS Paginas,
        CAST(ips.avg_fragmentation_in_percent AS decimal(5, 1)) AS FragmentacionPct
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'LIMITED') AS ips
JOIN sys.indexes AS i ON i.object_id = ips.object_id AND i.index_id = ips.index_id
WHERE i.name IS NOT NULL
ORDER BY FragmentacionPct DESC;

-- Antigüedad de las estadísticas
SELECT  OBJECT_SCHEMA_NAME(s.object_id) + '.' + OBJECT_NAME(s.object_id) AS Tabla,
        s.name AS Estadistica,
        STATS_DATE(s.object_id, s.stats_id) AS UltimaActualizacion
FROM sys.stats AS s
WHERE OBJECTPROPERTY(s.object_id, 'IsUserTable') = 1
ORDER BY UltimaActualizacion;

-- Esperas más frecuentes de la instancia (excluye esperas de fondo habituales)
SELECT TOP (10) wait_type AS TipoEspera, waiting_tasks_count AS Veces,
       wait_time_ms AS TiempoTotalMs
FROM sys.dm_os_wait_stats
WHERE wait_type NOT LIKE 'SLEEP%' AND wait_type NOT LIKE 'BROKER%'
  AND wait_type NOT LIKE 'XE%'    AND wait_type NOT LIKE '%QUEUE%'
  AND wait_type NOT IN ('CHECKPOINT_QUEUE', 'LAZYWRITER_SLEEP', 'SQLTRACE_BUFFER_FLUSH',
                        'DIRTY_PAGE_POLL', 'HADR_FILESTREAM_IOMGR_IOCOMPLETION',
                        'SP_SERVER_DIAGNOSTICS_SLEEP', 'WAITFOR')
ORDER BY wait_time_ms DESC;

-- Actualización de estadísticas (mantenimiento de rutina)
EXEC sp_updatestats;
GO

/* =====================================================================
   PARTE B – Volumen de laboratorio (se ejecuta una sola vez)
   300 salidas adicionales alternando rutas y buses, cada 6 horas a partir
   del día siguiente a la salida de prueba (12 000 cupos aproximadamente).
   ===================================================================== */
IF (SELECT COUNT(*) FROM venta.Salida) < 100
BEGIN
    DECLARE @Base datetime2(3) = DATEADD(DAY, 1, (SELECT MAX(SaleUtc) FROM venta.Salida)),
            @Ida int    = (SELECT TOP (1) r.RutaId FROM cat.Ruta r JOIN cat.Terminal o ON o.TerminalId = r.OrigenId
                           WHERE o.Ciudad = N'Ayacucho'),
            @Vuelta int = (SELECT TOP (1) r.RutaId FROM cat.Ruta r JOIN cat.Terminal o ON o.TerminalId = r.OrigenId
                           WHERE o.Ciudad = N'Lima'),
            @B03 int = (SELECT BusId FROM cat.Bus WHERE Codigo = N'B-03'),
            @B07 int = (SELECT BusId FROM cat.Bus WHERE Codigo = N'B-07'),
            @i int = 1, @Nueva int, @Ruta int, @Bus int, @Sale datetime2(3);

    WHILE @i <= 300
    BEGIN
        SET @Ruta = CASE WHEN @i % 2 = 0 THEN @Ida ELSE @Vuelta END;
        SET @Bus  = CASE WHEN (@i / 2) % 2 = 0 THEN @B03 ELSE @B07 END;
        SET @Sale = DATEADD(HOUR, 6 * @i, @Base);
        EXEC venta.usp_ProgramarSalida @RutaId = @Ruta, @BusId = @Bus, @SaleUtc = @Sale, @SalidaId = @Nueva OUTPUT;
        SET @i += 1;
    END;
END;

UPDATE STATISTICS venta.Salida WITH FULLSCAN;
UPDATE STATISTICS venta.AsientoSalida WITH FULLSCAN;
SELECT COUNT(*) AS Salidas, (SELECT COUNT(*) FROM venta.AsientoSalida) AS Cupos FROM venta.Salida;
GO

/* =====================================================================
   PARTE B – Comparación de la consulta de disponibilidad (mismo filtro,
   mismos datos). Registre "lecturas lógicas" de la pestaña Mensajes.
   ===================================================================== */
DECLARE @RutaId int = (SELECT TOP (1) r.RutaId FROM cat.Ruta r JOIN cat.Terminal o ON o.TerminalId = r.OrigenId
                       WHERE o.Ciudad = N'Ayacucho'),
        @Desde datetime2(3), @Hasta datetime2(3);
SET @Desde = (SELECT MIN(SaleUtc) FROM venta.Salida WHERE RutaId = @RutaId);
SET @Hasta = DATEADD(DAY, 1, @Desde);

-- 1) SIN el índice
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Salida_Ruta_Sale' AND object_id = OBJECT_ID(N'venta.Salida'))
    DROP INDEX IX_Salida_Ruta_Sale ON venta.Salida;

PRINT N'===== Consulta SIN IX_Salida_Ruta_Sale =====';
SET STATISTICS IO, TIME ON;
SELECT v.SalidaId, v.SaleUtc, v.NumeroAsiento, v.EstadoAsiento
FROM venta.v_DisponibilidadSalida AS v
WHERE v.RutaId = @RutaId AND v.SaleUtc >= @Desde AND v.SaleUtc < @Hasta
ORDER BY v.SalidaId, v.NumeroAsiento
OPTION (RECOMPILE);
SET STATISTICS IO, TIME OFF;

-- 2) CON el índice
CREATE NONCLUSTERED INDEX IX_Salida_Ruta_Sale
    ON venta.Salida (RutaId, SaleUtc) INCLUDE (BusId, Estado);

PRINT N'===== Consulta CON IX_Salida_Ruta_Sale =====';
SET STATISTICS IO, TIME ON;
SELECT v.SalidaId, v.SaleUtc, v.NumeroAsiento, v.EstadoAsiento
FROM venta.v_DisponibilidadSalida AS v
WHERE v.RutaId = @RutaId AND v.SaleUtc >= @Desde AND v.SaleUtc < @Hasta
ORDER BY v.SalidaId, v.NumeroAsiento
OPTION (RECOMPILE);
SET STATISTICS IO, TIME OFF;
-- Compare en ambos planes el operador sobre venta.Salida (Clustered Index Scan
-- frente a Index Seek) y las lecturas lógicas de cada tabla.
GO
