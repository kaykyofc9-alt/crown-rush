"""Atlas 512 dos itens: metal gasto (cor vem do vértice), etiquetas e fibra de carbono. Tudo desenhado aqui.
Uso: python tools/itens/gerar_atlas.py"""
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R = np.random.default_rng(7); K = 2
def fonte(t):
    for n in ("bahnschrift.ttf", "arialbd.ttf"):
        try: return ImageFont.truetype(n, t)
        except OSError: pass
    return ImageFont.load_default()
at = Image.new("RGB", (512, 512), (255, 255, 255))
# superfície gasta (0,0,256,256): manchas largas, grão fino e riscos claros
m = Image.fromarray((R.random((10, 10)) * 255).astype("u1")).resize((256, 256), Image.BICUBIC)
g = 226 + (np.asarray(m, float) / 255 - .5) * 26 + R.normal(0, 4, (256, 256))
s = Image.new("L", (256, 256), 0); d = ImageDraw.Draw(s)
for _ in range(70):
    x, y = R.integers(0, 256, 2); a = R.random() * 6.28; c = R.integers(4, 26)
    d.line((x, y, x + np.cos(a) * c, y + np.sin(a) * c), fill=int(R.integers(30, 110)))
g += (np.asarray(s, float) - 25 * (np.asarray(s) > 0)) * .22
at.paste(Image.fromarray(np.clip(g, 0, 255).astype("u1")).convert("RGB"), (0, 0))
def bloco(x, y, w, h, fundo, fn):
    im = Image.new("RGB", (w * K, h * K), fundo); fn(ImageDraw.Draw(im), w * K, h * K)
    at.paste(im.resize((w, h), Image.LANCZOS), (x, y))
def txt(d, x, y, t, tam, cor, anc="mm"): d.text((x, y), t, font=fonte(tam), fill=cor, anchor=anc)
# placa do kit: cruz branca no vermelho com traço de batimento
def med(d, w, h):
    v = (196, 22, 30); b = (250, 250, 248)
    d.rounded_rectangle((6, 6, w - 6, h - 6), 26, outline=b, width=6)
    d.rounded_rectangle((w * .39, h * .14, w * .61, h * .86), 8, fill=b); d.rounded_rectangle((w * .14, h * .39, w * .86, h * .61), 8, fill=b)
    p = [(.2, .5), (.38, .5), (.44, .4), (.51, .62), (.57, .46), (.62, .5), (.8, .5)]
    d.line([(a * w, c * h) for a, c in p], fill=v, width=7, joint="curve")
bloco(256, 0, 128, 128, (196, 22, 30), med)
def med2(d, w, h):
    txt(d, w / 2, h * .32, "KIT MÉDICO", 40, (180, 20, 28)); txt(d, w / 2, h * .7, "PRIMEIROS SOCORROS", 21, (70, 70, 74))
bloco(384, 0, 128, 64, (240, 239, 234), med2)
# etiquetas de munição
for i, (n, c, cor) in enumerate((("LEVE", "9 mm · 60 UN", (232, 196, 60)), ("MÉDIA", "5,5 mm · 60 UN", (232, 130, 40)), ("CARTUCHOS", "CALIBRE 12 · 20 UN", (70, 165, 225)), ("PESADA", "12 mm · 20 UN", (165, 95, 230)))):
    def f(d, w, h):
        d.rectangle((0, 0, w, h * .16), fill=cor); d.rectangle((0, h * .9, w, h), fill=cor)
        txt(d, w / 2, h * .44, n, 46 if len(n) < 8 else 38, (242, 238, 222)); txt(d, w / 2, h * .74, c, 21, (214, 208, 186))
    bloco(256 + (i % 2) * 128, 128 + (i // 2) * 64, 128, 64, (44, 50, 34), f)
# faixa de perigo
def per(d, w, h):
    for x in range(-h, w + h, 40): d.polygon([(x, h), (x + 20, h), (x + 20 + h, 0), (x + h, 0)], fill=(28, 28, 30))
bloco(384, 64, 128, 32, (240, 180, 30), per)
bloco(384, 96, 128, 32, (24, 26, 32), lambda d, w, h: txt(d, w / 2, h / 2, "CROW LIFT", 42, (250, 196, 50)))
# fibra de carbono (0,256,128,128)
y, x = np.mgrid[0:128, 0:128]; t = ((x // 4 + y // 4) % 4 < 2)
c = np.where(t, 150 + 60 * ((x % 8) / 8), 95 + 60 * ((y % 8) / 8)); at.paste(Image.fromarray(c.astype("u1")).convert("RGB"), (0, 256))
# gaze (128,256,128,128)
c = 232 + 14 * np.sin(x * 1.57) * np.sin(y * 1.57) + R.normal(0, 3, (128, 128)); at.paste(Image.fromarray(np.clip(c, 0, 255).astype("u1")).convert("RGB"), (128, 256))
# etiqueta da cápsula de escudo (256,256,128,64)
def cap(d, w, h):
    x = w * .17; d.polygon([(x - 30, h * .2), (x, h * .12), (x + 30, h * .2), (x + 28, h * .55), (x, h * .88), (x - 28, h * .55)], fill=(90, 215, 255))
    txt(d, w * .62, h * .38, "ESCUDO", 38, (235, 248, 255)); txt(d, w * .62, h * .72, "CÉLULA DE ENERGIA", 17, (150, 205, 230))
bloco(256, 256, 128, 64, (20, 34, 56), cap)
at.save("assets/itens/atlas.png"); print("ATLAS_OK")
