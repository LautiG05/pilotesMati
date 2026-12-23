@echo off
title PilotesGen Web - Servidor Localhost
echo Iniciando PilotesGen Web en http://127.0.0.1:8080/ ...
powershell -ExecutionPolicy Bypass -File "%~dp0start_web.ps1"
pause
