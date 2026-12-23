"""Texturas de um personagem GLB para o jogo: tira cor e relevo e reduz para 1024 (jogador) e
512 (bots). Importar SEM mipmaps, como as do Ghost: as ilhas de UV ficam coladas e a cor de uma
vaza na outra nos níveis menores (pontinhos claros na roupa escura). Uso: python tools/ghost/texturas_glb.py <arquivo.glb> <nome>"""
import sys, json, struct, io, os
import numpy as np
from PIL import Image, ImageDraw
glb, nome = sys.argv[1:3]
f = open(glb, "rb"); f.read(12)
l, _ = struct.unpack("<II", f.read(8)); j = json.loads(f.read(l))
l2, _ = struct.unpack("<II", f.read(8)); bn = f.read(l2)
def acc(i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]
    t = {5126: "f4", 5125: "u4", 5123: "u2"}[a["componentType"]]; n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0); tam = np.dtype(t).itemsize * n
    passo = v.get("byteStride", tam)
    r = np.frombuffer(bn, "u1", passo * (a["count"] - 1) + tam, o)
    return np.stack([np.frombuffer(r[k * passo:k * passo + tam].tobytes(), t) for k in range(a["count"])]) if passo != tam else np.frombuffer(r.tobytes(), t).reshape(-1, n)
def img(t):
    v = j["bufferViews"][j["images"][j["textures"][t["index"]]["source"]]["bufferView"]]; o = v.get("byteOffset", 0)
    return Image.open(io.BytesIO(bn[o:o + v["byteLength"]])).convert("RGB")
p = j["meshes"][0]["primitives"][0]; m = j["materials"][0]
uv = acc(p["attributes"]["TEXCOORD_0"]); idx = acc(p["indices"]).reshape(-1, 3)
N = 2048
# manchas claras do cabelo que o gerador pintou nos ombros do Benny: viram tecido
limpar = None
if nome == "benny":
    pos = acc(p["attributes"]["POSITION"]); c = pos[idx].mean(1)
    sel = (np.abs(c[:, 0]) > .085) & (np.abs(c[:, 0]) < .34) & (c[:, 1] > 1.36) & (c[:, 1] < 1.62)
    om = Image.new("L", (N, N), 0); d = ImageDraw.Draw(om)
    for t in uv[idx[sel]] * N - 0.5: d.polygon([tuple(q) for q in t], fill=255)
    limpar = np.asarray(om) > 0
os.makedirs(f"assets/{nome}", exist_ok=True)
def salvar(t, suf, tam):
    a = np.asarray(img(t).resize((N, N), Image.LANCZOS)).copy()
    if limpar is not None and suf[0] == "cor":
        x = a.astype(int); claro = limpar & (x.min(2) > 55) & (x.max(2) - x.min(2) < 45)
        for _ in range(3): claro |= limpar & (np.roll(claro, 1, 0) | np.roll(claro, -1, 0) | np.roll(claro, 1, 1) | np.roll(claro, -1, 1))
        tecido = np.median(a[limpar & ~claro], axis=0)
        a[claro] = np.clip(tecido + np.random.default_rng(1).normal(0, 2, (claro.sum(), 1)), 0, 255)
        print("pixels limpos", claro.sum())
    im = Image.fromarray(a)
    for s, k in zip(suf, tam): im.resize((k, k), Image.BOX).save(f"assets/{nome}/{nome}_{s}.jpg", quality=93, subsampling=0)
salvar(m["pbrMetallicRoughness"]["baseColorTexture"], ["cor", "cor_bot"], [1024, 512])
salvar(m["normalTexture"], ["relevo"], [1024])
print(nome, "ok")
