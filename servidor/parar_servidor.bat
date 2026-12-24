@echo off
rem Pede a todas as salas para fecharem (os jogadores sao avisados). So mexe nas salas deste painel.
rem Se o painel estiver aberto, ele abre a sala de novo: use o botao Desligar ou feche o painel.
cd /d "%~dp0dados" 2>nul || exit /b 0
for %%S in (br 4x4 avulso) do if exist %%S.json echo.>%%S.json.parar
