#!/bin/sh
# Correção das ruas do mapa Yamatō (dez/2026), a partir do mapa limpo do git.
# Uso: GODOT=/caminho/godot_console.exe sh tools/yamato/aplicar_correcao_ruas.sh
set -e
G="${GODOT:?defina GODOT}"
"$G" --headless --path . --script res://tools/yamato/refazer_ruas.gd
# casa e piso que sobraram dentro do rio, perto das pontes do Onsen
"$G" --headless --path . --script res://tools/yamato/remover_area.gd -- 637,-135,659,-117.2
"$G" --headless --path . --script res://tools/yamato/remover_area.gd -- 653,-130,672,-115.5
# meio portal que sobrou na beira da estrada (191,-522) e poste no meio da estrada de terra
"$G" --headless --path . --script res://tools/yamato/remover_area.gd -- 186,-525,202,-519.5
"$G" --headless --path . --script res://tools/yamato/remover_area.gd -- 201.5,-525,205,-519.5
"$G" --headless --path . --script res://tools/yamato/remover_area.gd -- -45.5,493.5,-42.5,496.5
"$G" --headless --path . --script res://tools/yamato/auditar_ruas.gd
