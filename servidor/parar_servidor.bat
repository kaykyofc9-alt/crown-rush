@echo off
rem Pede a todas as salas para fecharem (os jogadores sao avisados). So mexe nas salas deste painel.
rem Se o painel estiver aberto, ele abre a sala de novo: use o botao Desligar ou feche o painel.
cd /d "%~dp0dados" 2>nul || exit /b 0
for %%S in (br.json 4x4.json avulso_*.json) do if exist %%S echo.>%%S.parar
