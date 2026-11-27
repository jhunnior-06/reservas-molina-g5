@echo off
REM IS-382 Grupo 5 - Registra las tareas en el Programador de tareas de Windows.
REM Ejecutar como administrador. SQL Server Express no incluye el Agente SQL Server.
schtasks /Create /F /TN "IS382\ExpirarRetenciones"  /TR "\"%~dp0expirar_retenciones.cmd\""  /SC MINUTE /MO 1
schtasks /Create /F /TN "IS382\RespaldoCompleto"    /TR "\"%~dp0respaldo_completo.cmd\""    /SC DAILY  /ST 02:00
schtasks /Create /F /TN "IS382\RespaldoDiferencial" /TR "\"%~dp0respaldo_diferencial.cmd\"" /SC HOURLY /MO 4 /ST 04:00
schtasks /Query /TN "IS382\ExpirarRetenciones"
echo.
echo Tareas registradas. Para quitarlas: schtasks /Delete /TN "IS382\ExpirarRetenciones" /F  (y lo mismo con las otras dos)
pause
