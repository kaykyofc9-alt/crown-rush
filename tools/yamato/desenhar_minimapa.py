"""Etapa 2 do minimapa: pinta a carta a partir da captura (capturar_mapa.gd) e dos dados do mapa.
Uso: python desenhar_minimapa.py <pasta da captura> <pasta maps/yamato> [2048]
Saída: minimapa.png (2048) e minimapa_4k.png (4096, só Ultra). Norte (-Z) para cima, 1 px = lado/tamanho."""
import json, sys, hashlib
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
cap, mapa = sys.argv[1], sys.argv[2]
D = json.load(open(cap + "/dados.json"))
T = int(sys.argv[3]) if len(sys.argv) > 3 else 4096   # 2048 = prévia rápida (não grava no jogo)
Q, K = T // 4, 8192 // T               # quadro e redução da captura
M = T / D["lado"]                      # px por metro
px = lambda v: (v + D["lado"] / 2) * M
hexa = lambda s: np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)], np.float32)

def juntar(letra):
    """Os 16 quadros reduzidos pela metade: cor (média do que está coberto) e cobertura."""
    cor = np.zeros((T, T, 3), np.uint8); cob = np.zeros((T, T), np.uint8)
    for i in range(4):
        for j in range(4):
            a = np.asarray(Image.open(f"{cap}/{letra}_{i}_{j}.png"), np.float32)
            w = a[..., 3:4] / 255
            soma = lambda x: x.reshape(Q, K, Q, K, -1).mean((1, 3))
            s = soma(w)
            y, x = np.s_[j * Q:(j + 1) * Q], np.s_[i * Q:(i + 1) * Q]
            cor[y, x] = soma(a[..., :3] * w) / np.maximum(s, 1e-3)
            cob[y, x] = s[..., 0] * 255
    return cor, cob

def altura():
    """Altura das construções (32 × 32 níveis gravados em R e G, ver o shader da captura)."""
    lin = np.arange(256) / 255.0
    lin = np.where(lin <= .04045, lin / 12.92, ((lin + .055) / 1.055) ** 2.4)
    niv = np.rint(lin * 31).astype(np.float32)
    h = np.full((T, T), -99, np.float32)
    for i in range(4):
        for j in range(4):
            a = np.asarray(Image.open(f"{cap}/h_{i}_{j}.png"))
            v = (niv[a[..., 0]] + niv[a[..., 1]] / 32) / 32 * 400 - 10
            v[a[..., 3] < 128] = -99
            v = v.reshape(Q, K, Q, K).max((1, 3))
            h[j * Q:(j + 1) * Q, i * Q:(i + 1) * Q] = v
    return h

def ampliar(g):
    """Grade do relevo (nós) → tela, com o mesmo alinhamento do mundo."""
    n = g.shape[0]
    im = Image.fromarray(g.astype(np.float32), "F")
    c = (n - 1) / T
    return np.asarray(im.transform((T, T), Image.AFFINE, (c, 0, .5, 0, c, .5), Image.BICUBIC))

def filtro(m, f): return np.asarray(Image.fromarray(m).filter(f))
def mistura(base, cor, a): base += (cor - base) * a[..., None]
def desloca(m, d): r = np.zeros_like(m); r[d:, d:] = m[:-d, :-d]; return r

n = D["n"]
hg = np.frombuffer(open(mapa + "/alturas.bin", "rb").read(), np.float32, offset=4).reshape(n, n)
rio = np.frombuffer(open(mapa + "/rio_nivel.bin", "rb").read(), np.float32).reshape(n, n)
eixo = np.arange(n) * D["celula"] - D["lado"] / 2
X, Z = np.meshgrid(eixo, eixo)
lx, lz, rx, rz, ln = D["lago"]
no_lago = ((X - lx) / (rx * 1.05)) ** 2 + ((Z - lz) / (rz * 1.05)) ** 2 < 1
agua = np.maximum(-hg, np.where(no_lago, ln - hg, -50))
agua = np.maximum(agua, np.where(rio > -100, rio - hg, -50))
agua = np.clip(agua, -6, 60)
bx, bz, br, bn = D["brejo"]
brejo = np.where((X - bx) ** 2 + (Z - bz) ** 2 < br * br, np.clip(bn - hg, -6, 6), -6)

# --- terreno: cor real do chão + relevo sombreado (luz de noroeste) + curvas de nível leves
H = ampliar(hg)
cor, cob = juntar("t")
img = cor.astype(np.float32); del cor
img[cob < 200] = hexa("ecd89a")
suave = np.asarray(Image.fromarray(img.astype(np.uint8)).filter(ImageFilter.GaussianBlur(5)), np.float32)
img = img * .35 + suave * .65; del suave
cinza = img.mean(2, keepdims=True); img = cinza + (img - cinza) * .9
hs = hg.copy()                                     # alisado: sem o quadriculado da grade de 4 m
for k in range(2):
    for e in (0, 1): hs = (np.roll(hs, 1, e) + 2 * hs + np.roll(hs, -1, e)) / 4
gz, gx = np.gradient(hs, D["celula"]); gx = ampliar(gx); gz = ampliar(gz)
nl = np.sqrt(gx * gx + gz * gz + 1)
luz = (gx * .55 + gz * .55 + .63) / nl / .63
img *= np.clip(.42 + .58 * luz, .55, 1.22)[..., None]
faixa = H / 20; perto = np.abs(faixa - np.rint(faixa)) * 20 / np.maximum(np.hypot(gx, gz), .02) * M
mistura(img, img * .82, np.clip(1.4 - perto, 0, 1) * (H > 12) * .6)
del gx, gz, nl, luz, faixa, perto

# --- árvores e pedras: copas vistas de cima
copa = {"folhosa": ("3f8a35", 3.2), "sakura": ("ef9fc4", 3.2), "pinheiro": ("2c6b3a", 2.6), "conifera": ("23603a", 2.6),
        "bambu": ("6aa83c", 2.0), "pinheiro_neve": ("9dbfb9", 2.3), "cacto": ("4f8f4a", 1.4), "palmeira": ("4fa04a", 2.8),
        "arvore_mistica": ("8a6fd0", 3.2), "cogumelo": ("c06a8a", 1.2), "arvore_morta": ("7a6a52", 2.0), "salgueiro": ("63803a", 3.4),
        "rocha_grande": ("8f8c88", 3.2), "rocha_colossal": ("85807a", 9.0), "sakura_colossal": ("f0a4c8", 11.0)}
cam = Image.new("RGBA", (T, T), (0, 0, 0, 0)); des = ImageDraw.Draw(cam)
total = 0
for nome, (c, raio) in copa.items():
    v = np.array(D["veg"].get(nome, []), np.float32).reshape(-1, 6)
    c = hexa(c)
    for x, y, z, giro, esc, sorte in v:
        r = raio * esc * M * (.85 + .3 * (sorte % 1)); cx, cy = px(x), px(z); total += 1
        t = .9 + .2 * (sorte % 1)
        des.ellipse((cx - r + 1.5, cy - r + 1.5, cx + r + 2, cy + r + 2), fill=(20, 40, 30, 95))
        des.ellipse((cx - r, cy - r, cx + r, cy + r), fill=tuple(int(min(k * t * .82, 255)) for k in c) + (235,))
        q = r * .6
        des.ellipse((cx - q - r * .2, cy - q - r * .2, cx + q - r * .2, cy + q - r * .2), fill=tuple(int(min(k * t * 1.08, 255)) for k in c) + (235,))
print("copas", total)
cam = np.asarray(cam)

# --- água: turquesa na praia, azul profundo no mar
A = ampliar(agua)
p = np.clip(A / 14, 0, 1)[..., None] ** .6
mar = hexa("4cc7dc") * (1 - p) + hexa("1c5a9c") * p
mistura(img, mar, np.clip(A * 3 + .5, 0, 1))
mistura(img, hexa("e9fbfb"), np.clip(1 - np.abs(A - .25) * 2.6, 0, 1) * .75)
B = ampliar(brejo)
mistura(img, hexa("5f6b3a"), np.clip(B * 2 + .3, 0, 1) * .75)
del p, mar, B
extra = Image.new("RGBA", (T, T), (0, 0, 0, 0)); de = ImageDraw.Draw(extra)
def disco(x, z, r, c, borda): de.ellipse((px(x - r), px(z - r), px(x + r), px(z + r)), fill=c, outline=borda, width=4)
for x, z, r in D["gelo"]: disco(x, z, r, (190, 232, 250, 235), (245, 252, 255, 255))
x, z, r = D["vulcao"]
disco(x, z, r * 1.25, (90, 40, 30, 200), (60, 25, 22, 220)); disco(x, z, r, (255, 122, 32, 255), (255, 200, 80, 255))
extra = np.asarray(extra)
mistura(img, extra[..., :3].astype(np.float32), extra[..., 3] / 255.); del extra
mistura(img, cam[..., :3].astype(np.float32), cam[..., 3] / 255. * (A < .3)); del cam

# --- estradas: borda clara, asfalto grafite, terra marrom
cor, cob = juntar("e")
for x1, z1, x2, z2, w in D["pontes"]:
    im = Image.fromarray(cob); ImageDraw.Draw(im).line((px(x1), px(z1), px(x2), px(z2)), fill=255, width=int(w * M)); cob = np.array(im)
terra = np.clip((cor[..., 0].astype(np.float32) - cor[..., 1]) / 25, 0, 1)
borda = filtro(filtro(cob, ImageFilter.MaxFilter(7)), ImageFilter.GaussianBlur(1.2)) / 255.
mistura(img, img * .45 + hexa("f3ead0") * .55, borda * .85)
mistura(img, hexa("4d5159") * (1 - terra[..., None]) + hexa("b98f5e") * terra[..., None], cob / 255.)
del cor, borda, terra

# --- construções: pisos com a cor real; telhados com contorno, sombra e luz
cor, cob = juntar("c")
hc = altura()
chao = np.maximum(H, 0)
junto = np.where(hc > -50, hc, chao)
peq = Image.fromarray(junto).resize((512, 512), Image.BILINEAR)     # chão ao redor (30 m)
v = np.asarray(peq)
for k in range(5):
    q = np.pad(v, 1, mode="edge")
    v = np.min([q[1 + a:v.shape[0] + 1 + a, 1 + b:v.shape[1] + 1 + b] for a in (-1, 0, 1) for b in (-1, 0, 1)], 0)
redor = np.asarray(Image.fromarray(v).resize((T, T), Image.BILINEAR))
casa = ((hc - chao > 2.2) & (hc - redor > 2.2) & (cob > 60)).astype(np.uint8) * 255
casa = filtro(filtro(casa, ImageFilter.MaxFilter(3)), ImageFilter.MinFilter(3))   # fecha frestas
casa = filtro(filtro(casa, ImageFilter.MinFilter(3)), ImageFilter.MaxFilter(3))   # tira postes e fios
c = cor.astype(np.float32); del cor
baixo = (cob / 255.) * (casa == 0) * np.where(hc - chao > 2.2, 0, 1)
mistura(img, c * .82 + 255 * .10, baixo * .95)
sombra = np.zeros((T, T), np.uint8)
for d in (2, 4, 6): sombra = np.maximum(sombra, desloca(casa, d))
mistura(img, hexa("16202c"), filtro(sombra, ImageFilter.GaussianBlur(1.6)) / 255. * .5)
cont = filtro(filtro(casa, ImageFilter.MaxFilter(5)), ImageFilter.GaussianBlur(.8)) / 255.
mistura(img, hexa("2b2a33"), cont * .95)
hs = np.where(hc > -50, hc, chao)
for e in (0, 1): hs = (np.roll(hs, 1, e) + 2 * hs + np.roll(hs, -1, e)) / 4
gz, gx = np.gradient(hs)
teto = c * .72 + hexa("f2e6d2") * .34                                      # telhado escuro continua legível no celular
teto *= np.clip(1.02 + (gx + gz) * .22, .74, 1.22)[..., None]
mistura(img, teto, filtro(casa, ImageFilter.GaussianBlur(.5)) / 255.)
print("area construida m2", int((casa > 0).sum() / M / M))

fim = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
if T != 4096:
    fim.save(cap + "/previa.png"); sys.exit()
fim.save(mapa + "/minimapa_4k.png", optimize=True)
fim.resize((2048, 2048), Image.LANCZOS).filter(ImageFilter.UnsharpMask(1.0, 60, 2)).save(mapa + "/minimapa.png", optimize=True)
Image.fromarray(casa).resize((2048, 2048), Image.BILINEAR).save(cap + "/casas.png")   # para o teste de correspondência
# versão do mapa: o teste avisa quando as construções ou estradas mudarem sem redesenhar a carta
h = hashlib.md5()
for a in ("construcoes.dat", "estradas.dat", "alturas.bin", "vegetacao.dat"): h.update(open(f"{mapa}/{a}", "rb").read())
open(mapa + "/minimapa_versao.txt", "w").write(h.hexdigest() + "\n")
