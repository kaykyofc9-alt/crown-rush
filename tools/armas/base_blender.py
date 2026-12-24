"""Armas V2 do Crown Rush - ferramentas de modelagem e de textura (Blender, sem janela).
Coordenadas iguais as do jogo: x = lado, y = cima, z = cano; empunhadura na origem.
Cada arma vira UMA malha + superficie de brilho e UM conjunto de texturas (albedo, ORM, normal),
pintado a partir da posicao 3D de cada ponto (nada de imagem de terceiros)."""
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix

ESCURO, CLARO, POLIMERO, PINTURA, MADEIRA, BORRACHA, VIDRO, LATAO, CARTUCHO, BRILHO, PINTURA2 = range(11)
partes = []

def G(x, y, z):
    return Vector((x, -z, y))

def limpar():
    partes.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)

def _obj(bm, tipo, lod=0):
    me = bpy.data.meshes.new("p")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new("p", me)
    bpy.context.collection.objects.link(ob)
    ob["tipo"] = tipo
    partes.append(ob)
    return ob

def arredonda(pts, n=3):
    """(a, b) ou (a, b, raio): canto arredondado."""
    out = []
    m = len(pts)
    for i, p in enumerate(pts):
        if len(p) < 3 or p[2] <= 0:
            out.append((p[0], p[1])); continue
        a = Vector(pts[i - 1][:2]); b = Vector(p[:2]); c = Vector(pts[(i + 1) % m][:2])
        d1 = (a - b); d2 = (c - b)
        r = min(p[2], d1.length * .49, d2.length * .49)
        p1 = b + d1.normalized() * r; p2 = b + d2.normalized() * r
        for k in range(n + 1):
            t = k / n
            q = p1 * (1 - t) ** 2 + b * 2 * t * (1 - t) + p2 * t * t
            out.append((q.x, q.y))
    return out

def perfil(pts, larg, tipo, chanfro=.003, x=0., seg=1, n=3, ponta=None):
    """Silhueta lateral (z, y) com espessura no eixo x. ponta = largura em cima (afina)."""
    pts = arredonda(pts, n)
    bm = bmesh.new()
    a = [bm.verts.new(G(x - larg / 2, y, z)) for z, y in pts]
    b = [bm.verts.new(G(x + larg / 2, y, z)) for z, y in pts]
    fa = bm.faces.new(a); fb = bm.faces.new(b[::-1])
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if chanfro > 0:
        es = [e for e in bm.edges if any(f in (fa, fb) for f in e.link_faces)]
        bmesh.ops.bevel(bm, geom=es, offset=chanfro, segments=seg, profile=.5, affect='EDGES', clamp_overlap=True)
    return _obj(bm, tipo)

def prisma(sec, z0, z1, tipo, chanfro=.002, esc1=1., cy=0.):
    """Secao (x, y) puxada ao longo do cano."""
    bm = bmesh.new()
    a = [bm.verts.new(G(x, y, z0)) for x, y in sec]
    b = [bm.verts.new(G(x * esc1, cy + (y - cy) * esc1, z1)) for x, y in sec]
    fa = bm.faces.new(a); fb = bm.faces.new(b[::-1])
    for i in range(len(sec)):
        j = (i + 1) % len(sec)
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if chanfro > 0:
        es = [e for e in bm.edges if any(f in (fa, fb) for f in e.link_faces)]
        bmesh.ops.bevel(bm, geom=es, offset=chanfro, segments=1, affect='EDGES', clamp_overlap=True)
    return _obj(bm, tipo)

def oct(w, h, c, y):
    """Retangulo de cantos cortados."""
    w /= 2; h /= 2
    return [(-w, y - h + c), (-w + c, y - h), (w - c, y - h), (w, y - h + c), (w, y + h - c), (w - c, y + h), (-w + c, y + h), (-w, y + h - c)]

def torno(prof, tipo, y=.04, x=0., lados=12, fecha=True):
    """Peca redonda: prof = [(z, raio), ...]."""
    bm = bmesh.new()
    an = []
    for z, r in prof:
        an.append([bm.verts.new(G(x + math.cos(TAU * i / lados) * r, y + math.sin(TAU * i / lados) * r, z)) for i in range(lados)])
    for k in range(len(an) - 1):
        for i in range(lados):
            j = (i + 1) % lados
            bm.faces.new((an[k][i], an[k][j], an[k + 1][j], an[k + 1][i]))
    if fecha:
        bm.faces.new(an[0]); bm.faces.new(an[-1][::-1])
    return _obj(bm, tipo)

TAU = math.pi * 2

def cil_x(z, y, r, x0, x1, tipo, lados=10):
    """Pino deitado (eixo x)."""
    bm = bmesh.new()
    s = 1 if x1 > x0 else -1
    an = [[bm.verts.new(G(xx, y + math.sin(TAU * i / lados) * rr, z + math.cos(TAU * i / lados) * rr)) for i in range(lados)]
          for xx, rr in ((x0, r), (x1 - s * r * .2, r), (x1, r * .8))]
    for k in range(2):
        for i in range(lados):
            j = (i + 1) % lados
            bm.faces.new((an[k][i], an[k][j], an[k + 1][j], an[k + 1][i]))
    bm.faces.new(an[-1])
    return _obj(bm, tipo)

def cil_y(z, x, r, y0, y1, tipo, lados=10, r1=None):
    bm = bmesh.new()
    an = [[bm.verts.new(G(x + math.sin(TAU * i / lados) * rr, yy, z + math.cos(TAU * i / lados) * rr)) for i in range(lados)]
          for yy, rr in ((y0, r), (y1, r if r1 is None else r1))]
    for i in range(lados):
        j = (i + 1) % lados
        bm.faces.new((an[0][i], an[0][j], an[1][j], an[1][i]))
    bm.faces.new(an[0]); bm.faces.new(an[1])
    return _obj(bm, tipo)

def caixa(c, s, tipo, chanfro=.002, rx=0.):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.)
    R = Matrix.Rotation(-rx, 3, 'X')
    for v in bm.verts:
        q = Vector((v.co.x * s[0], v.co.y * s[2], v.co.z * s[1]))
        v.co = R @ q + G(*c)
    if chanfro > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=chanfro, segments=1, affect='EDGES', clamp_overlap=True)
    return _obj(bm, tipo)

def arame(pts, r, tipo, lados=7):
    """Tubo por uma linha de pontos (x, y, z)."""
    P = [G(*p) for p in pts]
    bm = bmesh.new()
    an = []
    up = Vector((1, 0, 0))
    for i, p in enumerate(P):
        t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        u = (up - t * up.dot(t))
        u = u.normalized() if u.length > .1 else Vector((0, 0, 1)).cross(t).normalized()
        v = t.cross(u)
        an.append([bm.verts.new(p + (u * math.cos(TAU * k / lados) + v * math.sin(TAU * k / lados)) * r) for k in range(lados)])
    for i in range(len(an) - 1):
        for k in range(lados):
            j = (k + 1) % lados
            bm.faces.new((an[i][k], an[i][j], an[i + 1][j], an[i + 1][k]))
    bm.faces.new(an[0]); bm.faces.new(an[-1])
    return _obj(bm, tipo)

def trilho(z0, z1, y, tipo=ESCURO, larg=.022, passo=.018, alt=.007):
    """Trilho de encaixe numa peca so (perfil dentado)."""
    n = int((z1 - z0) / passo)
    pts = [(z0, y)]
    for i in range(n):
        a = z0 + i * passo
        pts += [(a + .001, y + alt), (a + passo * .56, y + alt), (a + passo * .6, y + alt * .45), (a + passo * .98, y + alt * .45)]
    pts += [(z0 + n * passo, y)]
    return perfil(pts, larg, tipo, 0)

def furo(ob, cortes):
    """Recorta 'ob' com as pecas dadas (que somem)."""
    for c in cortes:
        m = ob.modifiers.new("b", 'BOOLEAN'); m.operation = 'DIFFERENCE'; m.solver = 'EXACT'; m.object = c
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear(); ob.data = me
    for c in cortes:
        partes.remove(c); bpy.data.objects.remove(c)
    return ob

# ------------------------------------------------------------------ juntar, UV e assar
def montar(nome, tam, pasta, margem=.004):
    for o in partes:
        me = o.data
        at = me.attributes.new("tipo", 'FLOAT', 'FACE')
        at.data.foreach_set("value", np.full(len(me.polygons), float(o["tipo"]), np.float32))
    bpy.ops.object.select_all(action='DESELECT')
    for o in partes: o.select_set(True)
    ob = partes[0]
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    ob.name = nome
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.00004)
    bmesh.ops.dissolve_degenerate(bm, dist=.0001, edges=bm.edges)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    for f in bm.faces: f.smooth = True
    for e in bm.edges:
        e.smooth = not (len(e.link_faces) != 2 or e.calc_face_angle(0) > math.radians(38))
    bm.to_mesh(ob.data); bm.free()
    m1 = bpy.data.materials.new("corpo"); m2 = bpy.data.materials.new("brilho")
    ob.data.materials.clear(); ob.data.materials.append(m1); ob.data.materials.append(m2)
    t = np.zeros(len(ob.data.polygons), np.float32); ob.data.attributes["tipo"].data.foreach_get("value", t)
    ob.data.polygons.foreach_set("material_index", (t == BRILHO).astype(np.int32))
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=margem, area_weight=.2)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=margem)
    bpy.ops.object.mode_set(mode='OBJECT')
    return ob

def assar(ob, tam):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'
    sc.render.bake.margin = 0
    res = {}
    def passo(nome, liga, amostras, tipo='EMIT'):
        img = bpy.data.images.new(nome, tam, tam, alpha=True, float_buffer=True)
        img.generated_color = (0, 0, 0, 0); img.colorspace_settings.name = 'Non-Color'
        for m in ob.data.materials:
            m.use_nodes = True
            nt = m.node_tree; nt.nodes.clear()
            out = nt.nodes.new('ShaderNodeOutputMaterial')
            liga(nt, out)
            it = nt.nodes.new('ShaderNodeTexImage'); it.image = img; nt.nodes.active = it
        sc.cycles.samples = amostras; sc.cycles.use_adaptive_sampling = False
        import time; t0 = time.time()
        bpy.ops.object.bake(type=tipo, margin=0, use_clear=True)
        a = np.empty(tam * tam * 4, np.float32); img.pixels.foreach_get(a)
        res[nome] = a.reshape(tam, tam, 4)
        bpy.data.images.remove(img); print('PASSO', nome, round(time.time() - t0, 1), flush=True)
    def emite(nt, out, soc):
        e = nt.nodes.new('ShaderNodeEmission'); nt.links.new(soc, e.inputs[0]); nt.links.new(e.outputs[0], out.inputs[0])
    def f_pos(nt, out): emite(nt, out, nt.nodes.new('ShaderNodeNewGeometry').outputs['Position'])
    def f_nor(nt, out):
        g = nt.nodes.new('ShaderNodeNewGeometry')
        v = nt.nodes.new('ShaderNodeVectorMath'); v.operation = 'MULTIPLY_ADD'
        nt.links.new(g.outputs['True Normal'], v.inputs[0]); v.inputs[1].default_value = (.5,) * 3; v.inputs[2].default_value = (.5,) * 3
        emite(nt, out, v.outputs[0])
    def f_ao(nt, out):
        a = nt.nodes.new('ShaderNodeAmbientOcclusion'); a.samples = 1; a.inputs['Distance'].default_value = .07
        b = nt.nodes.new('ShaderNodeBevel'); b.samples = 1; b.inputs['Radius'].default_value = .0035
        g = nt.nodes.new('ShaderNodeNewGeometry')
        d = nt.nodes.new('ShaderNodeVectorMath'); d.operation = 'DOT_PRODUCT'
        nt.links.new(b.outputs[0], d.inputs[0]); nt.links.new(g.outputs['Normal'], d.inputs[1])
        at = nt.nodes.new('ShaderNodeAttribute'); at.attribute_name = 'tipo'
        dv = nt.nodes.new('ShaderNodeMath'); dv.operation = 'MULTIPLY_ADD'; dv.inputs[1].default_value = .05; dv.inputs[2].default_value = .05
        nt.links.new(at.outputs['Fac'], dv.inputs[0])
        c = nt.nodes.new('ShaderNodeCombineXYZ')
        nt.links.new(a.outputs['AO'], c.inputs[0]); nt.links.new(d.outputs['Value'], c.inputs[1]); nt.links.new(dv.outputs[0], c.inputs[2])
        emite(nt, out, c.outputs[0])
    def f_bis(nt, out):
        b = nt.nodes.new('ShaderNodeBevel'); b.samples = 1; b.inputs['Radius'].default_value = .0022
        s = nt.nodes.new('ShaderNodeBsdfDiffuse'); nt.links.new(b.outputs[0], s.inputs['Normal']); nt.links.new(s.outputs[0], out.inputs[0])
    passo("pos", f_pos, 1); passo("nor", f_nor, 1); passo("ao", f_ao, 20); passo("bis", f_bis, 12, 'NORMAL')
    return res

# ------------------------------------------------------------------ pintura
def ruido(P, esc, sem=0):
    """Ruido suave 3D barato (soma de senos torcidos), 0..1."""
    x, y, z = [P[..., i] * esc for i in range(3)]
    a = np.sin(x * 1.7 + sem + np.sin(y * 2.3 + z)) + np.sin(y * 1.9 - sem + np.sin(z * 1.3 + x * 2.1)) + np.sin(z * 2.2 + sem * 2 + np.sin(x * 1.1 - y * 1.7))
    return a / 6 + .5

def suave(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def seg_dist(z, y, a, b):
    ax, ay = a; bx, by = b
    dx, dy = bx - ax, by - ay
    t = np.clip(((z - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-12), 0, 1)
    return np.hypot(z - ax - t * dx, y - ay - t * dy)

def dentro(z, y, poli):
    r = np.zeros(z.shape, bool); n = len(poli)
    for i in range(n):
        x1, y1 = poli[i]; x2, y2 = poli[(i + 1) % n]
        c = ((y1 > y) != (y2 > y)) & (z < (x2 - x1) * (y - y1) / (y2 - y1 + 1e-12) + x1)
        r ^= c
    return r

COROA = [(-1, -.7), (1, -.7), (1.15, .7), (.5, 0), (0, 1), (-.5, 0), (-1.15, .7)]

def lin(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return np.array(c, np.float32)          # trabalha em sRGB (pintura)

def pintar(res, tam, cfg):
    """cfg: cores {tipo: (hex, metal, rugos)}, riscos, parafusos, dentes, listras, coroa, vidro."""
    pos = res["pos"][..., :3]
    P = np.stack([pos[..., 0], pos[..., 2], -pos[..., 1]], -1)
    nn = res["nor"][..., :3] * 2 - 1
    N = np.stack([nn[..., 0], nn[..., 2], -nn[..., 1]], -1)
    mask = res["pos"][..., 3] > .5
    ao = np.clip(res["ao"][..., 0], 0, 1); bev = res["ao"][..., 1]
    tipo = np.where(mask, np.rint((res["ao"][..., 2] - .05) / .05), -1).astype(int)
    x, y, z = P[..., 0], P[..., 1], P[..., 2]
    lado = np.abs(N[..., 0]) > .6
    cor = np.zeros((tam, tam, 3), np.float32); met = np.zeros((tam, tam), np.float32); rug = np.full((tam, tam), .6, np.float32)
    h = np.zeros((tam, tam), np.float32)
    for t, (hexa, m, r) in cfg["cores"].items():
        k = tipo == t
        cor[k] = lin(hexa); met[k] = m; rug[k] = r
    ymin, ymax = np.percentile(y[mask], [3, 97])
    # variacao suave de tom (pintura a mao) + luz de cima
    n1 = ruido(P, 38, 1.3); n2 = ruido(P, 160, 4.1); n3 = ruido(P * np.array([1, 1, .12]), 420, 2.)
    tom = 1 + (n1 - .5) * .16 + (n2 - .5) * .07
    tom *= .9 + .2 * suave(ymin, ymax, y)
    tom *= 1 + .10 * np.clip(N[..., 1], -1, 1)
    # metal escovado: risquinhos ao longo do cano
    k = np.isin(tipo, (ESCURO, CLARO, LATAO)); tom = np.where(k, tom * (1 + (n3 - .5) * .08), tom)
    rug = np.where(k, rug + (n3 - .5) * .12 + (n1 - .5) * .12, rug + (n1 - .5) * .1)
    # madeira: veios
    k = tipo == MADEIRA
    veio = np.sin(y * 820 + z * 210 + np.sin(z * 55 + y * 30) * 2.2 + x * 240 + (ruido(P, 45, 7) - .5) * 7) * .5 + .5
    veio = veio * .55 + (np.sin(y * 330 + z * 70 + np.sin(z * 24) * 1.8) * .5 + .5) * .45
    tom = np.where(k, tom * (.84 + .24 * veio ** 1.4), tom); h -= k * (1 - veio) * .00012
    rug = np.where(k, rug + (1 - veio) * .12, rug)
    # polimero: granulado fino
    k = np.isin(tipo, (POLIMERO, BORRACHA)); h += k * (ruido(P, 1500, 3) - .5) * .00022
    cor *= tom[..., None]
    for l in cfg.get("dentes", []):          # serrilhado: {caixa z0,z1,y0,y1, passo, incl, prof}
        dd = lado & (z > l[0]) & (z < l[1]) & (y > l[2]) & (y < l[3])
        if len(l) > 7: dd = mask & (z > l[0]) & (z < l[1]) & (y > l[2]) & (y < l[3])
        w = (z + (y - l[2]) * l[5]) / l[4]; w = w - np.floor(w)
        s = suave(.0, .18, w) * (1 - suave(.55, .73, w))
        h += np.where(dd, (s - 1) * l[6], 0); cor *= np.where(dd, .62 + .42 * s, 1)[..., None]
    for l in cfg.get("riscos", []):          # linhas de chapa: (largura, [pontos])
        d = np.full(z.shape, 9., np.float32)
        for a, b in zip(l[1][:-1], l[1][1:]): d = np.minimum(d, seg_dist(z, y, a, b))
        s = np.where(lado, 1 - suave(l[0] * .45, l[0], d), 0); h -= s * .0009
        cor *= (1 - .6 * s)[..., None]
        bb = np.where(lado, suave(l[0], l[0] * 1.3, d) * (1 - suave(l[0] * 1.5, l[0] * 2.4, d)), 0)
        cor += (bb * .06)[..., None]
    for l in cfg.get("areas", []):           # chapa de outra cor: (hex, metal, rug, poli, rebaixo)
        s = lado & dentro(z, y, l[3]) & (tipo != BRILHO)
        cor[s] = lin(l[0]) * tom[s][:, None]; met[s] = l[1]; rug[s] = l[2] + (n1[s] - .5) * .1
        h -= s * l[4]
    for l in cfg.get("listras", []):         # faixa zebrada: (hexA, hexB, z0, z1, y0, y1, passo, incl)
        s = lado & (z > l[2]) & (z < l[3]) & (y > l[4]) & (y < l[5])
        w = ((z + (y - l[4]) * l[7]) / l[6]) % 1. < .5
        cor[s & w] = lin(l[0]) * tom[s & w][:, None]; cor[s & ~w] = lin(l[1]) * tom[s & ~w][:, None]; met[s] = .1; rug[s] = .5
    for c in cfg.get("coroa", []):           # emblema: (z, y, tamanho, hex)
        for lx in (-1, 1):
            s = lado & (np.sign(x) == lx) & dentro((z - c[0]) * -lx / c[2], (y - c[1]) / c[2], COROA)
            cor[s] = lin(c[3]); met[s] = .3; rug[s] = .4
    for c in cfg.get("aneis", []):           # anel pintado nas pecas redondas: (z0, z1, hex)
        s = mask & (z > c[0]) & (z < c[1]) & np.isin(tipo, (ESCURO, CLARO, POLIMERO, PINTURA)) & (y > c[3]) & (y < c[4])
        cor[s] = lin(c[2]) * tom[s][:, None]; met[s] = .2; rug[s] = .42
    for f in cfg.get("parafusos", []):       # (z, y, raio)
        d = np.hypot(z - f[0], y - f[1]); r = f[2]
        s = lado & (d < r * 1.35)
        h += np.where(s, np.where(d < r, .0007 * (1 - suave(r * .75, r, d)), -.0006), 0)
        fenda = s & (d < r * .55); h -= np.where(fenda, .0009, 0)
        c1 = s & (d < r); cor[c1] = lin("#8d9299") * (.85 + .3 * n2[c1])[:, None]; met[c1] = .8; rug[c1] = .35
        cor[fenda] *= .3; cor[s & (d >= r)] *= .4
    # vidro das miras: profundo, com reflexo azul em diagonal
    k = tipo == VIDRO
    if k.any():
        g = suave(-.03, .03, (y - cfg.get("y_vidro", .1)) + x * .8)
        c0 = lin(cfg.get("vidro", ("#0b1830", "#5fc4ff"))[0]); c1 = lin(cfg.get("vidro", ("#0b1830", "#5fc4ff"))[1])
        cor[k] = (c0 + (c1 - c0) * g[..., None] ** 1.6)[k]; met[k] = .0; rug[k] = .06
    # bordas: clareadas e gastas (so nas quinas para fora), sujeira nos cantos
    quina = np.clip((1 - bev) * 7, 0, 1) * suave(.45, .8, ao)
    gasto = quina * suave(.35, .75, ruido(P, 210, 9) * .6 + ruido(P, 60, 2) * .4)
    k = np.isin(tipo, (ESCURO, CLARO, PINTURA, PINTURA2, LATAO, POLIMERO))
    cor += ((quina * .13) * np.where(k, 1, .5))[..., None]
    aco = lin("#a9adb3")
    a = np.where(np.isin(tipo, (ESCURO, PINTURA, PINTURA2)), gasto * .55, 0)
    cor = cor * (1 - a)[..., None] + aco * a[..., None]; met = met * (1 - a) + .85 * a; rug = rug - quina * .1
    suj = 1 - suave(.25, .85, ao)
    cor *= (1 - .55 * suj)[..., None] * np.array([.97, .98, 1], np.float32); rug += suj * .15
    # relevo -> normal, somado ao bisel assado
    nrm = res["bis"][..., :3] * 2 - 1
    def inclina(ax):
        a1, a0 = np.roll(h, -1, ax), np.roll(h, 1, ax)
        p1, p0 = np.roll(P, -1, ax), np.roll(P, 1, ax)
        d = np.linalg.norm(p1 - p0, axis=-1)
        ok = mask & np.roll(mask, 1, ax) & np.roll(mask, -1, ax) & (d < .02) & (d > 1e-6)
        return np.where(ok, (a1 - a0) / np.maximum(d, 1e-5), 0)
    nrm[..., 0] -= np.clip(inclina(1), -1.2, 1.2) * np.maximum(nrm[..., 2], .3)
    nrm[..., 1] -= np.clip(inclina(0), -1.2, 1.2) * np.maximum(nrm[..., 2], .3)
    nrm /= np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-6)
    orm = np.stack([.35 + .65 * ao, np.clip(rug, .05, 1), np.clip(met, 0, 1)], -1)
    al = np.clip(cor, 0, 1); nm = nrm * .5 + .5
    return [espalha(i, mask) for i in (al, orm, nm)]

def espalha(img, mask, passos=14):
    """Estica as bordas das ilhas para o mipmap nao puxar preto."""
    img = img.copy(); m = mask.copy()
    med = img[mask].mean(0)
    for _ in range(passos):
        ac = np.zeros_like(img); ct = np.zeros(m.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            mm = np.roll(m, (dy, dx), (0, 1)); ac += np.roll(img, (dy, dx), (0, 1)) * mm[..., None]; ct += mm
        novo = ~m & (ct > 0)
        img[novo] = ac[novo] / ct[novo][:, None]; m |= novo
    img[~m] = med
    return img

def salvar(img, caminho):
    tam = img.shape[0]
    im = bpy.data.images.new("s", tam, tam, alpha=False); im.colorspace_settings.name = 'Non-Color'
    a = np.ones((tam, tam, 4), np.float32); a[..., :3] = img
    im.pixels.foreach_set(a.ravel()); im.filepath_raw = caminho; im.file_format = 'PNG'; im.save()
    bpy.data.images.remove(im)

def exportar(ob, caminho):
    for m in ob.data.materials: m.node_tree.nodes.clear()
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=caminho, export_format='GLB', use_selection=True, export_yup=True,
        export_normals=True, export_texcoords=True, export_tangents=False, export_materials='PLACEHOLDER', export_attributes=False)
