@echo off
rem Abre o painel no navegador. Feche esta janela (ou Ctrl+C) para desligar tudo.
rem Uso: painel.bat [--ligar br,4x4] [--br playit.cfg]
cd /d "%~dp0"
title Painel do servidor Crown Rush
where python >nul 2>nul || (echo Instale o Python 3 em python.org e marque "Add to PATH". & pause & exit /b 1)
start "" /b cmd /c "timeout /t 2 /nobreak >nul & start http://127.0.0.1:7399"
python painel.py %*
if errorlevel 1 pause
