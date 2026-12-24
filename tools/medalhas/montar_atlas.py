"""Recorta o fundo verde das duas folhas de medalhas e monta o atlas 4x3 (256 px cada).
Uso: python montar_atlas.py <folha_a.png> <folha_b.png> <saida.png>"""
import sys
import numpy as np
from PIL import Image

def recorta(im):
    a = np.asarray(im.convert("RGB")).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    verde = g - np.maximum(r, b)
    alfa = 1.0 - np.clip((verde - 25.0) / 130.0, 0, 1)
    g = np.minimum(g, np.maximum(r, b) + 6)          # tira o reflexo verde da borda
    # cor da borda sem mistura com o fundo; fora da peça, preto (o contorno é escuro)
    rgb = np.stack([r, g, b], -1) * np.where(alfa > 0.02, 1, 0)[..., None]
    return Image.fromarray(np.dstack([rgb, alfa * 255]).clip(0, 255).astype(np.uint8), "RGBA")

saida = Image.new("RGBA", (1024, 768))
n = 0
for arq in sys.argv[1:3]:
    f = recorta(Image.open(arq))
    for i in range(6):
        c = f.crop((i % 3 * 512, i // 3 * 512, i % 3 * 512 + 512, i // 3 * 512 + 512))
        cx = c.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()
        c = c.crop(cx)
        # mesma folga em todas, reduzindo com alfa pré-multiplicado (sem halo)
        k = 244 / max(c.size)
        p = np.asarray(c).astype(np.float32) / 255
        p[..., :3] *= p[..., 3:]
        canais = [Image.fromarray(p[..., j]).resize((round(c.width * k), round(c.height * k)), Image.LANCZOS) for j in range(4)]
        q = np.dstack([np.asarray(x) for x in canais]).clip(0, 1)
        q[..., :3] = np.where(q[..., 3:] > 0.004, q[..., :3] / np.maximum(q[..., 3:], 0.004), 0)
        m = Image.fromarray((q.clip(0, 1) * 255).astype(np.uint8), "RGBA")
        saida.paste(m, (n % 4 * 256 + (256 - m.width) // 2, n // 4 * 256 + (256 - m.height) // 2))
        n += 1
saida.save(sys.argv[3], optimize=True)
print(sys.argv[3], saida.size)
