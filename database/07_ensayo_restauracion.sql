/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 07: ensayo de restauración (prueba P-08)

   1. Simula la indisponibilidad de la base (la pone OFFLINE).
   2. Busca en msdb el último respaldo completo y su último diferencial.
   3. Los restaura en una base de prueba con nombre y archivos propios.
   4. Ejecuta DBCC CHECKDB y vuelve a poner en línea la base original.
   5. Compara reservas, cupos y eventos, y muestra los tiempos.

   Si el script se interrumpe, vuelva a poner la base en línea con:
       ALTER DATABASE SistemaReservasMolina SET ONLINE;
   ===================================================================== */
USE master;
GO
SET NOCOUNT ON;

IF OBJECT_ID(N'tempdb..#Ensayo') IS NOT NULL DROP TABLE #Ensayo;
CREATE TABLE #Ensayo (Clave varchar(40) PRIMARY KEY, Valor nvarchar(400));

DECLARE @Inicio       datetime2(3) = SYSDATETIME(),
        @Completo     nvarchar(400), @FinCompleto datetime, @BaseLsn numeric(25, 0),
        @Diferencial  nvarchar(400), @FinDiferencial datetime,
        @RutaDatos    nvarchar(260) = CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS nvarchar(260)),
        @RutaLog      nvarchar(260) = CAST(SERVERPROPERTY('InstanceDefaultLogPath')  AS nvarchar(260)),
        @Mdf nvarchar(400), @Ldf nvarchar(400),
        @FinRestauracion datetime2(3), @FinTotal datetime2(3);

-- 1. Simular la falla
ALTER DATABASE SistemaReservasMolina SET OFFLINE WITH ROLLBACK IMMEDIATE;

-- 2. Último respaldo completo y su último diferencial
SELECT TOP (1) @Completo = mf.physical_device_name,
               @FinCompleto = bs.backup_finish_date,
               @BaseLsn = bs.checkpoint_lsn
FROM msdb.dbo.backupset AS bs
JOIN msdb.dbo.backupmediafamily AS mf ON mf.media_set_id = bs.media_set_id
WHERE bs.database_name = N'SistemaReservasMolina' AND bs.type = 'D'
ORDER BY bs.backup_finish_date DESC;

SELECT TOP (1) @Diferencial = mf.physical_device_name,
               @FinDiferencial = bs.backup_finish_date
FROM msdb.dbo.backupset AS bs
JOIN msdb.dbo.backupmediafamily AS mf ON mf.media_set_id = bs.media_set_id
WHERE bs.database_name = N'SistemaReservasMolina' AND bs.type = 'I'
  AND bs.differential_base_lsn = @BaseLsn
ORDER BY bs.backup_finish_date DESC;

IF @Completo IS NULL
BEGIN
    ALTER DATABASE SistemaReservasMolina SET ONLINE;
    THROW 50100, N'No hay respaldos completos registrados. Ejecute primero el script 05.', 1;
END;

-- 3. Restaurar en una base de prueba
IF DB_ID(N'SistemaReservasMolina_Prueba') IS NOT NULL
BEGIN
    ALTER DATABASE SistemaReservasMolina_Prueba SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE SistemaReservasMolina_Prueba;
END;

SET @Mdf = @RutaDatos + N'SistemaReservasMolina_Prueba.mdf';
SET @Ldf = @RutaLog   + N'SistemaReservasMolina_Prueba_log.ldf';

RESTORE DATABASE SistemaReservasMolina_Prueba
    FROM DISK = @Completo
    WITH MOVE N'SistemaReservasMolina'     TO @Mdf,
         MOVE N'SistemaReservasMolina_log' TO @Ldf,
         CHECKSUM, NORECOVERY, STATS = 25;

IF @Diferencial IS NOT NULL
    RESTORE DATABASE SistemaReservasMolina_Prueba
        FROM DISK = @Diferencial
        WITH CHECKSUM, NORECOVERY, STATS = 25;

RESTORE DATABASE SistemaReservasMolina_Prueba WITH RECOVERY;
SET @FinRestauracion = SYSDATETIME();

-- 4. Integridad de la copia restaurada y vuelta en línea de la original
DBCC CHECKDB (N'SistemaReservasMolina_Prueba') WITH NO_INFOMSGS;
SET @FinTotal = SYSDATETIME();

ALTER DATABASE SistemaReservasMolina SET ONLINE;

INSERT #Ensayo VALUES
    ('RespaldoCompleto',       @Completo),
    ('FinRespaldoCompleto',    CONVERT(nvarchar(30), @FinCompleto, 121)),
    ('RespaldoDiferencial',    ISNULL(@Diferencial, N'(ninguno)')),
    ('PuntoRecuperado',        CONVERT(nvarchar(30), ISNULL(@FinDiferencial, @FinCompleto), 121)),
    ('SegundosRestauracion',   CAST(DATEDIFF(SECOND, @Inicio, @FinRestauracion) AS nvarchar(20))),
    ('SegundosRecuperacionTotal', CAST(DATEDIFF(SECOND, @Inicio, @FinTotal) AS nvarchar(20))),
    ('ResultadoCHECKDB',       N'Sin errores (si hubiera, aparecen arriba en Mensajes)');
GO

-- 5. Evidencias (lote aparte: la base de prueba ya existe)
SELECT Clave, Valor FROM #Ensayo ORDER BY Clave;

SELECT 'Reservas' AS Objeto,
       (SELECT COUNT(*) FROM SistemaReservasMolina.venta.Reserva)               AS Original,
       (SELECT COUNT(*) FROM SistemaReservasMolina_Prueba.venta.Reserva)        AS Restaurada
UNION ALL
SELECT 'Cupos (AsientoSalida)',
       (SELECT COUNT(*) FROM SistemaReservasMolina.venta.AsientoSalida),
       (SELECT COUNT(*) FROM SistemaReservasMolina_Prueba.venta.AsientoSalida)
UNION ALL
SELECT 'Ocupaciones activas',
       (SELECT COUNT(*) FROM SistemaReservasMolina.venta.DetalleReserva WHERE LiberadaUtc IS NULL),
       (SELECT COUNT(*) FROM SistemaReservasMolina_Prueba.venta.DetalleReserva WHERE LiberadaUtc IS NULL)
UNION ALL
SELECT 'Eventos de auditoría',
       (SELECT COUNT(*) FROM SistemaReservasMolina.aud.EventoReserva),
       (SELECT COUNT(*) FROM SistemaReservasMolina_Prueba.aud.EventoReserva);
-- Las diferencias corresponden a cambios hechos DESPUÉS del punto recuperado
-- (en el modelo simple esa pérdida es como máximo de 4 horas: el RPO).
GO
