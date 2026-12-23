extends RefCounted
## Biblioteca de tufos de grama estilizada (folhas largas, curvas e pontudas), por código.
## Cada tipo tem LOD 0 (tufo completo) e LOD 1 (poucas folhas). Atributos por vértice:
##   COLOR.a = altura relativa na folha (0 base, 1 ponta): vento e degradê no shader.
##   COLOR.rgb = cor própria (só flores e plumas); UV.x = 0 folha, 2 flor, 3 pluma.
const D := preload("res://scripts/yamato/grama/grama_dados.gd")

static var _cache := {}

static func malha(tipo: int, lod: int) -> ArrayMesh:
	var chave := tipo * 10 + lod
	if _cache.has(chave):
		return _cache[chave]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + chave
	match tipo:
		D.CURTA:
			_tufo(st, rng, 7 if lod == 0 else 4, 2 if lod == 0 else 1, Vector2(0.07, 0.16), 0.05, 0.4, 0.13)
		D.MEDIA:
			_tufo(st, rng, 8 if lod == 0 else 4, 2 if lod == 0 else 1, Vector2(0.16, 0.34), 0.06, 0.45, 0.15)
		D.ALTA:
			_tufo(st, rng, 8 if lod == 0 else 4, 3 if lod == 0 else 2, Vector2(0.36, 0.7), 0.06, 0.5, 0.12)
		D.FLORES:
			_tufo(st, rng, 4 if lod == 0 else 2, 2 if lod == 0 else 1, Vector2(0.14, 0.28), 0.05, 0.45, 0.09)
			var cores := [Color(0.96, 0.95, 0.9), Color(1.0, 0.84, 0.22), Color(0.66, 0.46, 0.92), Color(1.0, 0.62, 0.72)]
			for i in (3 if lod == 0 else 2):
				var cor: Color = cores[rng.randi() % cores.size()]
				_flor(st, rng, cor.srgb_to_linear(), lod)
		D.SUSUKI:
			_tufo(st, rng, 7 if lod == 0 else 4, 3 if lod == 0 else 2, Vector2(0.6, 1.15), 0.05, 0.7, 0.1)
			for i in (3 if lod == 0 else 2):
				_pluma(st, rng, lod)
		D.LARGA:
			_tufo(st, rng, 5 if lod == 0 else 3, 3 if lod == 0 else 2, Vector2(0.3, 0.55), 0.11, 0.55, 0.1)
	st.index()
	var m := st.commit()
	_cache[chave] = m
	return m

## Folhas em volta do centro. alturas: [mín, máx]; larg = largura da base; curva = quanto a
## ponta cai para fora; espalha = raio da base do tufo.
static func _tufo(st: SurfaceTool, rng: RandomNumberGenerator, folhas: int, segs: int, alturas: Vector2, larg: float, curva: float, espalha: float) -> void:
	var giro0 := rng.randf() * TAU
	for i in folhas:
		var ang := giro0 + TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / folhas
		var dir := Vector3(cos(ang), 0, sin(ang))
		var base := dir * rng.randf_range(0.0, espalha)
		var h := rng.randf_range(alturas.x, alturas.y)
		var queda := h * curva * rng.randf_range(0.6, 1.2)
		var w := larg * rng.randf_range(0.8, 1.2)
		# a folha gira um pouco em torno do próprio eixo (não fica de chapa para o centro)
		var lado := dir.rotated(Vector3.UP, PI * 0.5 + rng.randf_range(-0.5, 0.5))
		_folha(st, base, dir, lado, h, queda, w, segs)

static func _folha(st: SurfaceTool, base: Vector3, dir: Vector3, lado: Vector3, h: float, queda: float, w: float, segs: int) -> void:
	var pts: Array = []
	for s in segs + 1:
		var t := float(s) / (segs + 0.5)
		var p := base + Vector3.UP * h * t + dir * queda * t * t
		var ww := w * pow(1.0 - t, 0.7)
		pts.append([p - lado * ww * 0.5, p + lado * ww * 0.5, t])
	var ponta := base + Vector3.UP * h * 0.97 + dir * queda * 1.05
	var nrm := (Vector3.UP * 0.8 + dir * 0.2).normalized()
	for s in segs:
		var a: Array = pts[s]
		var b: Array = pts[s + 1]
		_tri(st, a[0], a[2], b[0], b[2], a[1], a[2], nrm)
		_tri(st, a[1], a[2], b[0], b[2], b[1], b[2], nrm)
	var u: Array = pts[segs]
	_tri(st, u[0], u[2], ponta, 1.0, u[1], u[2], nrm)

static func _tri(st: SurfaceTool, p0: Vector3, t0: float, p1: Vector3, t1: float, p2: Vector3, t2: float, nrm: Vector3) -> void:
	for v in [[p0, t0], [p1, t1], [p2, t2]]:
		st.set_normal(nrm)
		st.set_uv(Vector2(0.0, v[1]))
		st.set_color(Color(1, 1, 1, v[1]))
		st.add_vertex(v[0])

static func _cor_tri(st: SurfaceTool, ps: Array, cor: Color, t: float, marca: float) -> void:
	for p: Vector3 in ps:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(marca, t))
		st.set_color(Color(cor, t))
		st.add_vertex(p)

## Flor: haste fina e uma estrela de 5 pétalas (vista de cima e de lado).
static func _flor(st: SurfaceTool, rng: RandomNumberGenerator, cor: Color, lod: int) -> void:
	var ang := rng.randf() * TAU
	var base := Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(0.02, 0.09)
	var h := rng.randf_range(0.26, 0.4)
	var topo := base + Vector3(rng.randf_range(-0.03, 0.03), h, rng.randf_range(-0.03, 0.03))
	var lado := Vector3(cos(ang + PI * 0.5), 0, sin(ang + PI * 0.5)) * 0.008
	_tri(st, base - lado, 0.0, topo, 0.95, base + lado, 0.0, Vector3.UP)
	var r := rng.randf_range(0.06, 0.085)
	var n := 5 if lod == 0 else 3
	var miolo := Color(1.0, 0.8, 0.2).srgb_to_linear() if cor.g < 0.8 else Color(0.95, 0.55, 0.1).srgb_to_linear()
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 0.5) / n
		var p1 := topo + Vector3(cos(a0) * r * 0.35, 0.004, sin(a0) * r * 0.35)
		var p2 := topo + Vector3(cos(a1) * r, 0.012, sin(a1) * r)
		var p3 := topo + Vector3(cos(a1 + TAU / n * 0.5) * r * 0.35, 0.004, sin(a1 + TAU / n * 0.5) * r * 0.35)
		_cor_tri(st, [p1, p2, p3], cor, 1.0, 2.0)
	_cor_tri(st, [topo + Vector3(-0.012, 0.016, -0.007), topo + Vector3(0.012, 0.016, -0.007), topo + Vector3(0, 0.016, 0.014)], miolo, 1.0, 2.0)

## Pluma do capim susuki: haste e um penacho dourado claro curvado.
static func _pluma(st: SurfaceTool, rng: RandomNumberGenerator, lod: int) -> void:
	var ang := rng.randf() * TAU
	var dir := Vector3(cos(ang), 0, sin(ang))
	var base := dir * rng.randf_range(0.0, 0.06)
	var h := rng.randf_range(0.95, 1.25)
	var topo := base + Vector3.UP * h + dir * 0.12
	var lado := dir.rotated(Vector3.UP, PI * 0.5) * 0.008
	_tri(st, base - lado, 0.0, topo, 0.85, base + lado, 0.0, Vector3.UP)
	var cor := Color(0.93, 0.86, 0.68).srgb_to_linear()
	var comp := rng.randf_range(0.24, 0.32)
	var fim := topo + Vector3.UP * comp * 0.7 + dir * comp * 0.55
	for k in (2 if lod == 0 else 1):
		var l := dir.rotated(Vector3.UP, PI * 0.5 + k * PI * 0.5) * 0.045
		var meio := topo.lerp(fim, 0.45)
		_cor_tri(st, [topo, meio + l, fim], cor, 1.0, 3.0)
		_cor_tri(st, [topo, fim, meio - l], cor.darkened(0.12), 1.0, 3.0)
