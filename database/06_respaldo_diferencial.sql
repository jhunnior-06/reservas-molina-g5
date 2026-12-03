/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 06: respaldo DIFERENCIAL con verificación (cada 4 horas)
   Requiere que exista al menos un respaldo completo previo (script 05).
   Use la misma @Carpeta que en el script 05.
   ===================================================================== */
USE master;
GO
SET NOCOUNT ON;

DECLARE @Carpeta nvarchar(260) = N'C:\RespaldosIS382\',
        @Archivo nvarchar(400);

SET @Archivo = @Carpeta + N'SistemaReservasMolina_DIFERENCIAL_'
             + FORMAT(SYSDATETIME(), 'yyyyMMdd_HHmmss') + N'.bak';

BACKUP DATABASE SistemaReservasMolina
    TO DISK = @Archivo
    WITH DIFFERENTIAL, CHECKSUM, INIT, NAME = N'SistemaReservasMolina – respaldo diferencial', STATS = 25;

RESTORE VERIFYONLY FROM DISK = @Archivo WITH CHECKSUM;

PRINT N'Respaldo diferencial generado y verificado: ' + @Archivo;
GO
