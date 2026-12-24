#!/bin/bash
# Redesenha o minimapa a partir do mapa real. Rodar quando construções ou estradas mudarem.
# Uso: GODOT=<godot_console.exe> bash tools/yamato/gerar_minimapa.sh <pasta temporária>
set -e
cd "$(dirname "$0")/../.."
mkdir -p "$1"
"$GODOT" --path . --resolution 320x180 res://tools/yamato/capturar_mapa.tscn -- "--saida=$1"
python tools/yamato/desenhar_minimapa.py "$1" maps/yamato
"$GODOT" --headless --path . --import
