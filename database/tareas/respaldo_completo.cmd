@echo off
REM IS-382 Grupo 5 - Respaldo completo diario y limpieza de copias con mas de 7 dias.
REM La carpeta debe coincidir con @Carpeta del script 05.
set CARPETA=C:\RespaldosIS382
sqlcmd -S .\SQLEXPRESS -E -I -b -i "%~dp0..\05_respaldo_completo.sql" >> "%~dp0respaldos.log" 2>&1
forfiles /p "%CARPETA%" /m *.bak /d -7 /c "cmd /c del @path" 2>nul
