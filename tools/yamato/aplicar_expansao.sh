#!/bin/sh
# Construções grandes da expansão (bairros e POIs), a partir do mapa com as ruas corrigidas.
# Uso: GODOT=/caminho/godot_console.exe sh tools/yamato/aplicar_expansao.sh
set -e
G="${GODOT:?defina GODOT}"
"$G" --headless --path . --script res://tools/yamato/construir_expansao.gd
"$G" --headless --path . --script res://tools/yamato/refazer_ruas.gd -- --so-malhas
"$G" --path . --script res://tools/yamato/gerar_colisao_visual.gd     # com janela
"$G" --headless --path . -s res://tools/yamato/gerar_mascara_grama.gd
