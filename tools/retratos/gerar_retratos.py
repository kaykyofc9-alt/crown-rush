"""Retratos da interface: reduz os originais para 256 px e pinta a jaqueta do Ghost com a cor
de cada skin (a gola/jaqueta roxa; o fundo e a pele ficam como estão).
Uso: python tools/retratos/gerar_retratos.py <pasta dos originais>"""
import sys, colorsys, os
import numpy as np
from PIL import Image, ImageFilter
SRC = sys.argv[1]; OUT = "assets/ui/retratos/"
SKINS = {"carmesim": (.75,.1,.15), "artico": (.35,.65,.95), "jade": (.15,.62,.4),
         "ouro": (.92,.68,.15), "sombra": (.16,.16,.2), "sakura": (.95,.4,.7)}
def salvar(im, nome): im.resize((256, 256), Image.LANCZOS).save(OUT + nome + ".webp", quality=90)
g = Image.open(SRC + "/retrato_ghost.png").convert("RGB")
salvar(g, "skin_ghost")
for arq, nome in (("aya", "aya"), ("aurora", "aurora"), ("benny", "benny")):
    if os.path.exists(f"{SRC}/retrato_{arq}.png"):
        salvar(Image.open(f"{SRC}/retrato_{arq}.png").convert("RGB"), nome)
# máscara da jaqueta: contorno desenhado à mão em volta dela (coordenadas em 500 px)
from PIL import ImageDraw
JAQ = [(0,500),(0,418),(60,388),(108,378),(125,300),(120,275),(150,262),(178,268),(190,300),(230,330),(290,352),
       (320,345),(346,334),(362,322),(382,330),(380,360),(378,398),(420,412),(470,432),(500,470),(500,500)]
m = Image.new("L", g.size, 0)
k = g.size[0] / 500
ImageDraw.Draw(m).polygon([(x * k, y * k) for x, y in JAQ], fill=255)
a = np.asarray(g).astype(float) / 255
hsv = np.asarray(g.convert("HSV")).astype(float) / 255
roxo = np.clip(1 - np.abs(hsv[..., 0] - .75) / .13, 0, 1) ** .5   # só tons roxos (a pele fica fora)
msk = np.asarray(m.filter(ImageFilter.GaussianBlur(3))).astype(float) / 255 * np.minimum(1, roxo * 1.6)
lum = a @ np.array([.3, .5, .2])
for nome, cor in SKINS.items():
    c = np.array(cor); lc = c @ np.array([.3, .5, .2])
    ganho = np.clip(lum / .17, 0, 6)[..., None] * .8           # sombras e brilhos do original
    novo = np.clip(c * ganho * (.75 if lc > .3 else 1.0), 0, 1)
    brilho = np.clip((lum - .4) / .5, 0, 1)[..., None]
    novo = novo * (1 - brilho * .5) + brilho * .5
    r = a * (1 - msk[..., None]) + novo * msk[..., None]
    salvar(Image.fromarray((r * 255).astype("uint8")), "skin_" + nome)
