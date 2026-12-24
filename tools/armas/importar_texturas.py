"""Copia as texturas assadas para o jogo e escreve o .import (VRAM comprimida + mipmaps)."""
import sys, shutil, os
src, dst = sys.argv[1], sys.argv[2]
for f in sorted(os.listdir(src)):
    if not f.endswith(".png"): continue
    d = os.path.join(dst, f); shutil.copy(os.path.join(src, f), d)
    if os.path.exists(d + ".import"): continue
    nrm = 1 if f.endswith("_normal.png") else 2
    open(d + ".import", "w", newline="\n").write(f'''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/armas_v2/{f}"

[params]

compress/mode=2
compress/high_quality=false
compress/normal_map={nrm}
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=false
detect_3d/compress_to=0
''')
