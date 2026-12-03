@echo off
REM IS-382 Grupo 5 - Expira las retenciones vencidas.
REM Se programa cada minuto con registrar_tareas.cmd.
REM Cambie .\SQLEXPRESS si su instancia tiene otro nombre.
sqlcmd -S .\SQLEXPRESS -E -I -b -d SistemaReservasMolina -Q "EXEC venta.usp_ExpirarReserva;" >> "%~dp0expiracion.log" 2>&1
