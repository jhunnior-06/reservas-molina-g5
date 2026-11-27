@echo off
REM IS-382 Grupo 5 - Respaldo diferencial cada 4 horas entre respaldos completos.
sqlcmd -S .\SQLEXPRESS -E -I -b -i "%~dp0..\06_respaldo_diferencial.sql" >> "%~dp0respaldos.log" 2>&1
