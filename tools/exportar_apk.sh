#!/usr/bin/env bash
# Gera o APK e confere se os ajustes (.tres) de dentro dele são iguais aos do projeto.
# Uso: bash tools/exportar_apk.sh <arquivo.apk>
# Motivo: até a 0.10.6 o Godot convertia os .tres e guardava em cache; mudar só o valor padrão no
# script não refazia o cache, e o APK saiu com a câmera antiga (4,0 m em vez de 2,15 m).
set -u
cd "$(dirname "$0")/.."
G="${GODOT:-/c/Users/rkaka/Downloads/Capa_Royale_Alpha_0_9_Projeto_Godot/.tools/android-build/godot/godot_console.exe}"
T="$(mktemp -d)"
"$G" --headless --path . --export-release Android "$1" > "$T/export.txt" 2>&1 || { tail -20 "$T/export.txt"; exit 1; }
git checkout -- assets/ghost/*.jpg.import assets/feminina/*.jpg.import
python - "$1" "$T/apk" <<'P'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
z.extractall(sys.argv[2], [n for n in z.namelist() if n.startswith("assets/")])
P
cp tools/conferir_config.gd "$T/conferir_config.gd"
ler() { "$G" --headless --path "$1" --script "$(cygpath -m "$T/conferir_config.gd")" 2>&1 | grep '^CFG' | sed 's/<[^>]*>//g'; }
ler "$(cygpath -m "$T/apk/assets")" > "$T/a.txt"
ler . > "$T/p.txt"
n=$(wc -l < "$T/p.txt")
if [ "$n" -gt 0 ] && diff "$T/a.txt" "$T/p.txt"; then echo "CONFIG_OK $n valores iguais"; rm -rf "$T"; else echo "CONFIG_DIFERENTE: não publicar"; exit 1; fi
