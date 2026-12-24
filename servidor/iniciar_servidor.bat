@echo off
rem Uso: iniciar_servidor.bat [arquivo.cfg]    (sem nada: local.cfg)
rem GODOT aponta para o executavel do Godot 4.4; troque aqui ou defina a variavel antes.
setlocal
cd /d "%~dp0.."
if "%GODOT%"=="" for %%G in ("%~dp0..\..\..\Capa_Royale_Alpha_0_9_Projeto_Godot\.tools\android-build\godot\godot_console.exe") do set "GODOT=%%~fG"
if not exist "%GODOT%" (echo Godot nao encontrado: %GODOT% & pause & exit /b 1)
set "CFG=%~1"
if "%CFG%"=="" set "CFG=local.cfg"
for %%N in ("%CFG%") do set "NOME=avulso_%%~nN"
title Servidor Crown Rush - %CFG%
echo Enderecos deste PC na rede de casa:
ipconfig | findstr /c:"IPv4"
echo Feche esta janela (ou Ctrl+C) para desligar o servidor.
if not exist "%~dp0dados" mkdir "%~dp0dados"
del "%~dp0dados\%NOME%.json*" 2>nul
:partida
"%GODOT%" --headless --path . res://scenes/servidor.tscn -- --config=servidor/%CFG% "--estado=%~dp0dados/%NOME%.json"
if errorlevel 3 (echo Servidor desligado. & exit /b 0)
if errorlevel 2 (echo O servidor nao conseguiu abrir a porta. & pause & exit /b 2)
echo Partida encerrada: abrindo a proxima...
timeout /t 2 /nobreak >nul
goto partida
