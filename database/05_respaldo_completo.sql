/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   Script 05: respaldo COMPLETO con verificación (una vez al día)
   Lo ejecuta la tarea tareas\respaldo_completo.cmd o puede correrse a mano.

   Ajuste @Carpeta al medio de respaldo (otro disco o una unidad externa
   con acceso restringido). La carpeta debe existir.
   SQL Server Express no admite COMPRESSION, por eso no se usa.
   ===================================================================== */
USE master;
GO
SET NOCOUNT ON;

DECLARE @Carpeta nvarchar(260) = N'C:\RespaldosIS382\',
        @Archivo nvarchar(400);

SET @Archivo = @Carpeta + N'SistemaReservasMolina_COMPLETO_'
             + FORMAT(SYSDATETIME(), 'yyyyMMdd_HHmmss') + N'.bak';

BACKUP DATABASE SistemaReservasMolina
    TO DISK = @Archivo
    WITH CHECKSUM, INIT, NAME = N'SistemaReservasMolina – respaldo completo', STATS = 25;

RESTORE VERIFYONLY FROM DISK = @Archivo WITH CHECKSUM;

PRINT N'Respaldo completo generado y verificado: ' + @Archivo;
GO
