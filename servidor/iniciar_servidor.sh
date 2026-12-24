#!/usr/bin/env bash
# Linux: ./iniciar_servidor.sh [arquivo.cfg]   (sem nada: nuvem.cfg)
# GODOT = executável oficial do Godot 4.4 para Linux (o editor serve; roda sem tela).
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/opt/crownrush/godot}"
CFG="${1:-nuvem.cfg}"
[ -x "$GODOT" ] || { echo "Godot não encontrado: $GODOT (defina GODOT)"; exit 1; }
[ -d .godot/imported ] || "$GODOT" --headless --path . --import || true   # só na primeira vez
NOME="avulso_$(basename "$CFG" .cfg)"
mkdir -p servidor/dados
rm -f "servidor/dados/$NOME.json"*
while true; do
  "$GODOT" --headless --path . res://scenes/servidor.tscn -- --config="servidor/$CFG" --estado="$PWD/servidor/dados/$NOME.json"
  case $? in
    0) echo "Partida encerrada: abrindo a próxima..." ;;
    2) echo "A porta não abriu."; exit 2 ;;
    3) echo "Servidor desligado."; exit 0 ;;
    *) echo "O servidor caiu; tentando de novo em 5 s."; sleep 5 ;;
  esac
  sleep 1
done
