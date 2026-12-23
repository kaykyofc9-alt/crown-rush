extends SceneTree
## Modela os itens do chão e os drones (peças arredondadas, metal, vidro e etiquetas), junta tudo
## numa malha por item, gera os LODs e grava em assets/itens/*.res.
## Uso: godot --headless --path . --script res://tools/itens/gerar_itens.gd

# regiões do atlas (px): x, y, largura, altura
const GASTO := Rect2(0, 0, 256, 256)
const KIT := Rect2(256, 0, 128, 128)
const KIT_TXT := Rect2(384, 0, 128, 64)
const PERIGO := Rect2(384, 64, 128, 32)
const CROW := Rect2(384, 96, 128, 32)
const CARBONO := Rect2(0, 256, 128, 128)
const GAZE := Rect2(128, 256, 128, 128)
const CAPSULA := Rect2(256, 256, 128, 64)
const CORES_MUN := {1: Color(1, 0.85, 0.3), 2: Color(1, 0.55, 0.18), 3: Color(0.35, 0.72, 1), 4: Color(0.7, 0.42, 1)}

var st: SurfaceTool
var base := Transform3D.IDENTITY
# material da peça atual
var cor := Color.WHITE
var rug := 0.6
var met := 0.0
var luz := 0.0
var reg := GASTO

func _init() -> void:
	_gravar("kit", _kit)
	for t in [1, 2, 3, 4]:
		_gravar("municao_%d" % t, _municao.bind(t))
	_gravar("capsula", _capsula)
	_gravar("bandagem", _bandagem)
	_gravar("nucleo", _nucleo)
	_gravar("drone_item", _drone_dobrado)
	_gravar("drone", _drone)
	_gravar("helice", _helice)
	_gravar("drone_alma", _drone_alma)
	_gravar("helice_alma", _helice_alma)
	print("ITENS_FIM")
	quit()

func _gravar(nome: String, f: Callable) -> void:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	base = Transform3D.IDENTITY
	f.call()
	st.index()
	var bruto := st.commit()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, bruto.surface_get_arrays(0))
	im.generate_lods(60.0, 25.0, [])
	var tris := (bruto.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var menor := tris
	for i in im.get_surface_lod_count(0):
		menor = mini(menor, im.get_surface_lod_indices(0, i).size() / 3)
	var err := ResourceSaver.save(im.get_mesh(), "res://assets/itens/%s.res" % nome, ResourceSaver.FLAG_COMPRESS)
	print("ITEM %-12s tris=%d lods=%d menor=%d err=%d" % [nome, tris, im.get_surface_lod_count(0), menor, err])

# ---------------------------------------------------------------- material e peças
func mat(c: Color, p_rug := 0.6, p_met := 0.0, p_luz := 0.0, p_reg := GASTO) -> void:
	cor = c
	rug = p_rug
	met = p_met
	luz = p_luz
	reg = p_reg

func metal(c := Color(0.72, 0.74, 0.78), r := 0.3) -> void:
	mat(c, r, 1.0)

func borracha() -> void:
	mat(Color(0.12, 0.12, 0.13), 0.85)

func _v(p: Vector3, n: Vector3, uv: Vector2) -> void:
	st.set_color(Color(cor.r, cor.g, cor.b, luz))
	st.set_uv(uv)
	st.set_uv2(Vector2(rug, met))
	st.set_normal((base.basis * n).normalized())
	st.add_vertex(base * p)

## UV da superfície gasta: projeção pelo eixo dominante, dentro da região do atlas.
func _uv(p: Vector3, n: Vector3) -> Vector2:
	var a := n.abs()
	var q := Vector2(p.x, p.y)
	if a.x > a.y and a.x > a.z:
		q = Vector2(p.z, p.y)
	elif a.y > a.z:
		q = Vector2(p.x, p.z)
	var esc := 1.4 if reg == GASTO else 2.2
	q = Vector2(pingpong(q.x * esc + 0.5, 1.0), pingpong(q.y * esc + 0.5, 1.0)) * 0.96 + Vector2(0.02, 0.02)
	return (reg.position + q * reg.size) / 512.0

func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	# ordem horária vista de fora (frente no Godot)
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t := b
		b = c
		c = t
		t = nb
		nb = nc
		nc = t
	var nm := na + nb + nc
	_v(a, na, _uv(a, nm))
	_v(b, nb, _uv(b, nm))
	_v(c, nc, _uv(c, nm))

func em(pos: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot), pos)

## Caixa de cantos arredondados.
func caixa(tam: Vector3, r: float, xf: Transform3D, seg := 1) -> void:
	var ant := base
	base = ant * xf
	var h := tam * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.98)
	var inn := h - Vector3.ONE * r
	for eixo in 3:
		var u := (eixo + 1) % 3
		var w := (eixo + 2) % 3
		var cu := _cortes(h[u], r, seg)
		var cw := _cortes(h[w], r, seg)
		for s in [-1.0, 1.0]:
			var g := []
			for i in cu.size():
				for j in cw.size():
					var p := Vector3.ZERO
					p[eixo] = h[eixo] * s
					p[u] = cu[i]
					p[w] = cw[j]
					var q := p.clamp(-inn, inn)
					var n := (p - q).normalized()
					g.append([q + n * r, n])
			var m := cw.size()
			for i in cu.size() - 1:
				for j in m - 1:
					var a: Array = g[i * m + j]
					var b: Array = g[(i + 1) * m + j]
					var c: Array = g[(i + 1) * m + j + 1]
					var d: Array = g[i * m + j + 1]
					tri(a[0], b[0], c[0], a[1], b[1], c[1])
					tri(a[0], c[0], d[0], a[1], c[1], d[1])
	base = ant

func _cortes(h: float, r: float, seg: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for i in seg + 1:
		o.append(-h + r * i / seg)
	for i in range(seg, -1, -1):
		o.append(h - r * i / seg)
	return o

## Sólido de revolução em volta de Y: perfil [raio, altura] de baixo para cima.
func torno(perfil: Array, lados: int, xf: Transform3D, a0 := 0.0, a1 := TAU) -> void:
	var ant := base
	base = ant * xf
	var ns := []
	for i in perfil.size() - 1:
		var d: Vector2 = perfil[i + 1] - perfil[i]
		ns.append(Vector2(d.y, -d.x).normalized())
	for i in perfil.size() - 1:
		var n0: Vector2 = ns[i]
		var n1: Vector2 = ns[i]
		# suaviza só entre trechos parecidos (quinas continuam vivas)
		if i > 0 and n0.dot(ns[i - 1]) > 0.75:
			n0 = (n0 + ns[i - 1]).normalized()
		if i < ns.size() - 1 and n1.dot(ns[i + 1]) > 0.75:
			n1 = (n1 + ns[i + 1]).normalized()
		var p0: Vector2 = perfil[i]
		var p1: Vector2 = perfil[i + 1]
		for k in lados:
			var a := lerpf(a0, a1, float(k) / lados)
			var b := lerpf(a0, a1, float(k + 1) / lados)
			var da := Vector3(cos(a), 0, sin(a))
			var db := Vector3(cos(b), 0, sin(b))
			var y := Vector3.UP
			var na0 := da * n0.x + y * n0.y
			var nb0 := db * n0.x + y * n0.y
			var na1 := da * n1.x + y * n1.y
			var nb1 := db * n1.x + y * n1.y
			if p0.x > 0.0001:
				tri(da * p0.x + y * p0.y, db * p0.x + y * p0.y, db * p1.x + y * p1.y, na0, nb0, nb1)
			if p1.x > 0.0001:
				tri(da * p0.x + y * p0.y, db * p1.x + y * p1.y, da * p1.x + y * p1.y, na0, nb1, na1)
	base = ant

func cil(r: float, h: float, lados: int, xf: Transform3D, ch := 0.0) -> void:
	var p := [Vector2(0, -h * 0.5)]
	if ch > 0.0:
		p.append_array([Vector2(r - ch, -h * 0.5), Vector2(r, -h * 0.5 + ch), Vector2(r, h * 0.5 - ch), Vector2(r - ch, h * 0.5)])
	else:
		p.append_array([Vector2(r, -h * 0.5), Vector2(r, h * 0.5)])
	p.append(Vector2(0, h * 0.5))
	torno(p, lados, xf)

func bola(r: Vector3, lados: int, aneis: int, xf: Transform3D, de := -0.5, ate := 0.5) -> void:
	var p := []
	for i in aneis + 1:
		var a := lerpf(de, ate, float(i) / aneis) * PI
		p.append(Vector2(maxf(cos(a), 0.0), sin(a)))
	torno(p, lados, xf * Transform3D(Basis.from_scale(r), Vector3.ZERO))

## Rosca: anel de raio R e grossura r.
func anel(R: float, r: float, lados: int, seg: int, xf: Transform3D, achata := 1.0) -> void:
	var p := []
	for i in seg + 1:
		var a := TAU * i / seg - PI
		p.append(Vector2(R + cos(a) * r, sin(a) * r * achata))
	torno(p, lados, xf)

## Tubo por uma sequência de pontos.
func tubo(pts: Array, r: float, lados := 6) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var d := b - a
		var y := d.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		cil(r, d.length() + r * 0.5, lados, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5))

## Etiqueta: retângulo virado para +Z local, com uma região inteira do atlas.
func placa(w: float, h: float, r: Rect2, xf: Transform3D, brilho := 0.0) -> void:
	var volta := [cor, rug, met, luz, reg]
	mat(Color.WHITE, 0.5, 0.0, brilho, r)
	var ant := base
	base = ant * xf
	var c := [Vector3(-w, -h, 0) * 0.5, Vector3(-w, h, 0) * 0.5, Vector3(w, h, 0) * 0.5, Vector3(w, -h, 0) * 0.5]
	var uv := [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		_v(c[i], Vector3.BACK, (r.position + Vector2(0.75, 0.75) + (uv[i] as Vector2) * (r.size - Vector2(1.5, 1.5))) / 512.0)
	base = ant
	mat(volta[0], volta[1], volta[2], volta[3], volta[4])   # as próximas peças não herdam a etiqueta

## Etiqueta curva em volta de um cilindro.
func placa_curva(raio: float, h: float, ang: float, r: Rect2, y: float, gira := 0.0) -> void:
	mat(Color.WHITE, 0.45, 0.0, 0.0, r)
	var n := 8
	for i in n:
		var q := []
		for k in [i, i + 1]:
			var a := gira + ang * (float(k) / n - 0.5)
			q.append(Vector3(sin(a), 0, cos(a)))
		var us := [float(i) / n, float(i + 1) / n]
		for c in [[0, 0], [0, 1], [1, 1], [0, 0], [1, 1], [1, 0]]:
			var d: Vector3 = q[c[0]]
			var u := Vector2(us[c[0]], 1.0 - c[1])
			_v(d * raio + Vector3(0, y + (c[1] - 0.5) * h, 0), d, (r.position + Vector2(0.75, 0.75) + u * (r.size - Vector2(1.5, 1.5))) / 512.0)

# ---------------------------------------------------------------- itens
## Maleta rígida de primeiros socorros: duas conchas com friso, cantoneiras de borracha,
## fechos de metal, alça e placa com a cruz nos dois lados.
func _kit() -> void:
	base = em(Vector3(0, 0.33, 0))
	var verm := Color(0.8, 0.09, 0.11)
	for s in [-1.0, 1.0]:
		mat(verm, 0.38)
		caixa(Vector3(0.48, 0.33, 0.092), 0.032, em(Vector3(0, 0, 0.051 * s)), 2)
		mat(verm.darkened(0.18), 0.45)
		caixa(Vector3(0.41, 0.26, 0.02), 0.009, em(Vector3(0, 0, 0.094 * s)))
		placa(0.17, 0.17, KIT, em(Vector3(-0.09, 0, 0.1055 * s), Vector3(0, 0.0 if s > 0 else PI, 0)) if s > 0 else em(Vector3(0.09, 0, 0.1055 * s), Vector3(0, PI, 0)))
		placa(0.15, 0.075, KIT_TXT, em(Vector3(0.105 * s, 0.035, 0.1055 * s), Vector3(0, 0.0 if s > 0 else PI, 0)))
		borracha()
		for x in [-1.0, 1.0]:
			for y in [-1.0, 1.0]:
				caixa(Vector3(0.075, 0.075, 0.07), 0.026, em(Vector3(0.211 * x, 0.136 * y, 0.068 * s)))
	mat(Color(0.88, 0.88, 0.87), 0.5)
	caixa(Vector3(0.474, 0.324, 0.014), 0.005, em(Vector3.ZERO))
	for x in [-0.15, 0.15]:
		metal()
		caixa(Vector3(0.05, 0.03, 0.07), 0.007, em(Vector3(x, 0.166, 0.0)))
		caixa(Vector3(0.034, 0.012, 0.09), 0.005, em(Vector3(x, 0.183, 0.012), Vector3(0.12, 0, 0)))
	borracha()
	for x in [-0.075, 0.075]:
		caixa(Vector3(0.03, 0.05, 0.036), 0.009, em(Vector3(x, 0.182, 0)))
	caixa(Vector3(0.19, 0.03, 0.038), 0.014, em(Vector3(0, 0.215, 0)))

## Caixa de munição de aço, aberta, com as balas em fileiras.
func _municao(t: int) -> void:
	var aco := Color(0.27, 0.31, 0.19)
	var c: Color = CORES_MUN[t]
	base = em(Vector3(0, 0.28, 0))
	mat(aco, 0.5, 0.35)
	caixa(Vector3(0.4, 0.22, 0.012), 0.005, em(Vector3(0, 0, 0.104)))
	caixa(Vector3(0.4, 0.22, 0.012), 0.005, em(Vector3(0, 0, -0.104)))
	caixa(Vector3(0.012, 0.22, 0.208), 0.005, em(Vector3(0.196, 0, 0)))
	caixa(Vector3(0.012, 0.22, 0.208), 0.005, em(Vector3(-0.196, 0, 0)))
	caixa(Vector3(0.41, 0.02, 0.226), 0.009, em(Vector3(0, -0.108, 0)))
	# frisos estampados e borda
	mat(aco.lightened(0.08), 0.42, 0.45)
	for s in [-1.0, 1.0]:
		caixa(Vector3(0.42, 0.018, 0.018), 0.008, em(Vector3(0, 0.108, 0.106 * s)))
		caixa(Vector3(0.018, 0.018, 0.21), 0.008, em(Vector3(0.198 * s, 0.108, 0)))
		for x in [-0.165, 0.165]:
			caixa(Vector3(0.022, 0.18, 0.012), 0.005, em(Vector3(x, -0.005, 0.111 * s)))
		placa(0.26, 0.13, Rect2(256 + ((t - 1) % 2) * 128, 128 + ((t - 1) / 2) * 64, 128, 64), em(Vector3(0, -0.005, 0.1115 * s), Vector3(0, 0.0 if s > 0 else PI, 0)))
	# tampa aberta para trás, com alça dobrável e dobradiça
	var tampa := em(Vector3(0, 0.112, -0.112), Vector3(-1.95, 0, 0))
	mat(aco.darkened(0.08), 0.48, 0.35)
	caixa(Vector3(0.424, 0.022, 0.232), 0.01, tampa * em(Vector3(0, 0.0, 0.116)))
	mat(c.darkened(0.12), 0.45)
	caixa(Vector3(0.36, 0.006, 0.05), 0.002, tampa * em(Vector3(0, -0.012, 0.116)))
	metal(Color(0.55, 0.56, 0.58), 0.35)
	cil(0.009, 0.36, 8, em(Vector3(0, 0.112, -0.118), Vector3(0, 0, PI * 0.5)))
	caixa(Vector3(0.06, 0.07, 0.012), 0.005, em(Vector3(0, 0.085, 0.116)))
	# fundo escuro onde as balas se apoiam
	mat(Color(0.06, 0.06, 0.055), 0.9)
	caixa(Vector3(0.385, 0.02, 0.2), 0.004, em(Vector3(0, 0.035, 0)))
	var latao := Color(0.86, 0.62, 0.24)
	if t == 3:
		for i in 5:
			for j in 2:
				var x := em(Vector3(-0.144 + i * 0.072, 0.045, -0.046 + j * 0.092))
				mat(Color(0.72, 0.08, 0.07), 0.42)
				torno([Vector2(0.03, 0.04), Vector2(0.03, 0.118), Vector2(0.024, 0.126), Vector2(0.0, 0.12)], 10, x)
				metal(latao, 0.22)
				torno([Vector2(0.033, 0.0), Vector2(0.033, 0.008), Vector2(0.031, 0.01), Vector2(0.031, 0.045), Vector2(0.03, 0.045)], 10, x)
		return
	var r: float = {1: 0.02, 2: 0.0215, 4: 0.03}[t]
	var alt: float = {1: 0.055, 2: 0.075, 4: 0.09}[t]
	var lados := 8 if t == 4 else 6
	var nx: int = {1: 7, 2: 6, 4: 4}[t]
	var nz: int = {1: 3, 2: 3, 4: 2}[t]
	for i in nx:
		for j in nz:
			var x := em(Vector3((i - (nx - 1) * 0.5) * 0.34 / nx, 0.045, (j - (nz - 1) * 0.5) * 0.18 / nz))
			metal(latao, 0.2)
			torno([Vector2(r, 0.02), Vector2(r, alt), Vector2(r * 0.72, alt + r * 0.6)], lados, x)
			metal(Color(0.72, 0.4, 0.26), 0.25)
			torno([Vector2(r * 0.7, alt + r * 0.6), Vector2(r * 0.62, alt + r * 1.5), Vector2(r * 0.36, alt + r * 2.3)], lados, x)
			mat(c, 0.4)
			torno([Vector2(r * 0.36, alt + r * 2.3), Vector2(0, alt + r * 2.8)], lados, x)

## Cápsula de escudo: célula de energia azul em vidro, com tampas usinadas, garras e bocal.
func _capsula() -> void:
	base = em(Vector3(0, 0.33, 0))
	_capsula_corpo()

func _capsula_corpo() -> void:
	mat(Color(0.12, 0.66, 1.0), 0.06, 0.0, 0.42)
	torno([Vector2(0.056, -0.088), Vector2(0.061, -0.06), Vector2(0.061, 0.06), Vector2(0.056, 0.088)], 18, em(Vector3.ZERO))
	# espiral de energia mais clara por cima do vidro
	mat(Color(0.75, 0.95, 1.0), 0.1, 0.0, 0.85)
	var pts := []
	for i in 15:
		var a := i * TAU / 7.0
		pts.append(Vector3(cos(a) * 0.0605, -0.075 + i * 0.0107, sin(a) * 0.0605))
	tubo(pts, 0.0035, 4)
	for s in [-1.0, 1.0]:
		var x := em(Vector3.ZERO, Vector3(0 if s > 0 else PI, 0, 0))
		mat(Color(0.13, 0.17, 0.25), 0.35, 0.6)
		torno([Vector2(0.07, 0.078), Vector2(0.074, 0.084), Vector2(0.074, 0.104), Vector2(0.069, 0.108), Vector2(0.069, 0.114), Vector2(0.074, 0.118), Vector2(0.072, 0.13), Vector2(0.05, 0.142), Vector2(0.0, 0.142)], 18, x)
		mat(Color(1.0, 0.76, 0.25), 0.25, 1.0)
		torno([Vector2(0.0705, 0.107), Vector2(0.0725, 0.111), Vector2(0.0705, 0.115)], 18, x)
	mat(Color(0.16, 0.2, 0.29), 0.35, 0.6)
	for k in 3:
		var a := TAU * k / 3.0 + 0.9
		caixa(Vector3(0.02, 0.18, 0.014), 0.005, em(Vector3(sin(a) * 0.067, 0, cos(a) * 0.067), Vector3(0, a, 0)))
	placa_curva(0.0635, 0.052, 1.5, CAPSULA, 0.0, 0.9 - PI / 3.0)
	metal(Color(0.8, 0.82, 0.86), 0.2)
	torno([Vector2(0.024, 0.14), Vector2(0.024, 0.158), Vector2(0.018, 0.164), Vector2(0.018, 0.176), Vector2(0, 0.178)], 10, em(Vector3.ZERO))

func _bandagem() -> void:
	base = em(Vector3(0, 0.28, 0), Vector3(0, 0, PI * 0.5))
	mat(Color(0.97, 0.95, 0.9), 0.95, 0.0, 0.0, GAZE)
	torno([Vector2(0.03, -0.08), Vector2(0.105, -0.08), Vector2(0.112, -0.074), Vector2(0.112, 0.074), Vector2(0.105, 0.08), Vector2(0.03, 0.08)], 20, em(Vector3.ZERO))
	for s in [-1.0, 1.0]:
		mat(Color(0.8, 0.77, 0.7), 0.95, 0.0, 0.0, GAZE)
		for r in [0.05, 0.068, 0.086]:
			anel(r, 0.003, 16, 4, em(Vector3(0, 0.081 * s, 0)))
	mat(Color(0.75, 0.68, 0.55), 0.8)
	torno([Vector2(0.031, 0.079), Vector2(0.031, -0.079)], 12, em(Vector3.ZERO))
	mat(Color(0.82, 0.12, 0.14), 0.6)
	torno([Vector2(0.1125, -0.024), Vector2(0.1145, -0.02), Vector2(0.1145, 0.02), Vector2(0.1125, 0.024)], 20, em(Vector3.ZERO))
	# ponta solta e presilha
	mat(Color(0.96, 0.94, 0.88), 0.95, 0.0, 0.0, GAZE)
	caixa(Vector3(0.008, 0.15, 0.13), 0.003, em(Vector3(-0.112, 0, 0.055), Vector3(0, -0.16, 0)))
	metal(Color(0.8, 0.8, 0.82), 0.25)
	caixa(Vector3(0.012, 0.03, 0.03), 0.004, em(Vector3(0.113, 0, 0)))

## Núcleo de Escudo: reator azul com anéis de contenção e três placas blindadas.
func _nucleo() -> void:
	base = em(Vector3(0, 0.38, 0))
	mat(Color(0.2, 0.74, 1.0), 0.08, 0.0, 0.6)
	bola(Vector3.ONE * 0.098, 18, 10, em(Vector3.ZERO))
	mat(Color(0.85, 0.98, 1.0), 0.1, 0.0, 1.0)
	anel(0.1, 0.005, 22, 4, em(Vector3.ZERO, Vector3(0.5, 0, 0.3)))
	anel(0.1, 0.005, 22, 4, em(Vector3.ZERO, Vector3(-0.7, 0, -0.5)))
	mat(Color(1.0, 0.75, 0.24), 0.22, 1.0)
	anel(0.15, 0.013, 28, 6, em(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)), 1.7)
	mat(Color(0.2, 0.25, 0.34), 0.35, 0.7)
	anel(0.15, 0.018, 28, 6, em(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)), 0.55)
	for k in 3:
		var x := em(Vector3.ZERO, Vector3(0, 0, TAU * k / 3.0))
		mat(Color(0.17, 0.21, 0.3), 0.32, 0.6)
		caixa(Vector3(0.12, 0.05, 0.075), 0.014, x * em(Vector3(0, 0.178, 0)), 2)
		caixa(Vector3(0.07, 0.034, 0.055), 0.012, x * em(Vector3(0, 0.208, 0)))
		mat(Color(0.35, 0.85, 1.0), 0.2, 0.0, 1.0)
		for s in [-1.0, 1.0]:
			caixa(Vector3(0.065, 0.01, 0.004), 0.0015, x * em(Vector3(0, 0.18, 0.038 * s)))
		metal(Color(0.7, 0.72, 0.76))
		cil(0.009, 0.05, 6, x * em(Vector3(0, 0.125, 0)))
	mat(Color(0.14, 0.17, 0.24), 0.4, 0.5)
	torno([Vector2(0.0, -0.262), Vector2(0.115, -0.262), Vector2(0.12, -0.254), Vector2(0.105, -0.232), Vector2(0.05, -0.222), Vector2(0.04, -0.15)], 18, em(Vector3.ZERO))
	mat(Color(0.3, 0.8, 1.0), 0.2, 0.0, 0.9)
	torno([Vector2(0.09, -0.2295), Vector2(0.075, -0.2255)], 18, em(Vector3.ZERO))

# ---------------------------------------------------------------- drone Crow Lift
const BRACO := 0.47   # do centro ao motor

## Drone de carga: casco de fibra de carbono, quatro braços, protetores de hélice, câmera na
## frente (-Z) e, embaixo, a haste com a empunhadura em T que o personagem segura.
func _drone() -> void:
	_drone_corpo()
	# haste e empunhadura (centro da mão em y = -0.42)
	metal(Color(0.62, 0.64, 0.68), 0.28)
	cil(0.016, 0.2, 10, em(Vector3(0, -0.17, 0)))
	cil(0.021, 0.05, 10, em(Vector3(0, -0.285, 0)), 0.005)
	for s in [-1.0, 1.0]:
		tubo([Vector3(0, -0.3, 0), Vector3(0.075 * s, -0.34, 0), Vector3(0.075 * s, -0.42, 0)], 0.011, 8)
	borracha()
	cil(0.02, 0.135, 12, em(Vector3(0, -0.42, 0), Vector3(0, 0, PI * 0.5)), 0.004)
	mat(Color(1.0, 0.72, 0.1), 0.45)
	for s in [-1.0, 1.0]:
		cil(0.024, 0.016, 12, em(Vector3(0.075 * s, -0.42, 0), Vector3(0, 0, PI * 0.5)), 0.003)

func _drone_corpo() -> void:
	var carb := Color(0.3, 0.32, 0.37)
	var amar := Color(1.0, 0.7, 0.08)
	mat(carb, 0.38, 0.25, 0.0, CARBONO)
	caixa(Vector3(0.27, 0.09, 0.4), 0.042, em(Vector3.ZERO), 2)
	# carenagem amarela por cima, com bateria e grade
	mat(amar, 0.34)
	caixa(Vector3(0.2, 0.055, 0.3), 0.026, em(Vector3(0, 0.055, 0.012)), 2)
	mat(Color(0.1, 0.11, 0.13), 0.55)
	caixa(Vector3(0.115, 0.03, 0.15), 0.01, em(Vector3(0, 0.08, 0.055)))
	for i in 4:
		caixa(Vector3(0.09, 0.006, 0.008), 0.002, em(Vector3(0, 0.084, -0.06 - i * 0.017)))
	placa(0.1, 0.03, CROW, em(Vector3(0, 0.0955, 0.055), Vector3(-PI * 0.5, 0, 0)))
	for s in [-1.0, 1.0]:
		placa(0.13, 0.032, PERIGO, em(Vector3(0.1355 * s, 0.0, 0), Vector3(0, PI * 0.5 * s, 0)))
	# câmera/gimbal na frente
	mat(Color(0.08, 0.09, 0.11), 0.3, 0.3)
	bola(Vector3.ONE * 0.052, 14, 8, em(Vector3(0, -0.035, -0.2)))
	metal(Color(0.6, 0.62, 0.66))
	cil(0.036, 0.02, 14, em(Vector3(0, -0.035, -0.246), Vector3(PI * 0.5, 0, 0)), 0.004)
	mat(Color(0.12, 0.45, 0.85), 0.04, 0.0, 0.35)
	bola(Vector3(0.027, 0.012, 0.027), 12, 3, em(Vector3(0, -0.035, -0.255), Vector3(-PI * 0.5, 0, 0)), 0.0, 0.5)
	# faróis finos
	mat(Color(0.75, 0.93, 1.0), 0.2, 0.0, 1.0)
	for s in [-1.0, 1.0]:
		caixa(Vector3(0.05, 0.012, 0.01), 0.004, em(Vector3(0.083 * s, 0.022, -0.197)))
	mat(Color(1.0, 0.12, 0.08), 0.2, 0.0, 0.9)
	for s in [-1.0, 1.0]:
		caixa(Vector3(0.05, 0.012, 0.01), 0.004, em(Vector3(0.083 * s, 0.022, 0.198)))
	mat(Color(0.14, 0.15, 0.18), 0.45, 0.3)
	caixa(Vector3(0.1, 0.05, 0.12), 0.016, em(Vector3(0, -0.055, 0)))
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		var d := Vector3(cos(a), 0, sin(a))
		var x := em(d * BRACO, Vector3(0, -a, 0))
		mat(carb, 0.38, 0.25, 0.0, CARBONO)
		caixa(Vector3(0.3, 0.034, 0.05), 0.014, em(d * 0.3 + Vector3(0, 0.012, 0), Vector3(0, -a, 0)))
		mat(amar, 0.36)
		caixa(Vector3(0.045, 0.04, 0.058), 0.014, em(d * 0.36 + Vector3(0, 0.012, 0), Vector3(0, -a, 0)))
		mat(Color(0.16, 0.17, 0.2), 0.3, 0.8)
		torno([Vector2(0.0, -0.04), Vector2(0.03, -0.034), Vector2(0.046, -0.01), Vector2(0.046, 0.04), Vector2(0.036, 0.05), Vector2(0.012, 0.052), Vector2(0.012, 0.066)], 14, x)
		metal(Color(0.78, 0.55, 0.3), 0.3)
		torno([Vector2(0.0465, 0.006), Vector2(0.0475, 0.014), Vector2(0.0465, 0.022)], 14, x)
		# protetor da hélice
		mat(Color(0.13, 0.14, 0.17), 0.45, 0.2)
		anel(0.205, 0.0085, 28, 5, em(d * BRACO + Vector3(0, 0.05, 0)), 1.6)
		for q in 3:
			var b := a + TAU * q / 3.0
			tubo([d * BRACO + Vector3(cos(b) * 0.04, 0.02, sin(b) * 0.04), d * BRACO + Vector3(cos(b) * 0.203, 0.044, sin(b) * 0.203)], 0.005, 4)
		# luz de posição: verde na frente, vermelha atrás
		mat(Color(0.2, 1.0, 0.45) if d.z < 0.0 else Color(1.0, 0.2, 0.15), 0.2, 0.0, 1.0)
		bola(Vector3.ONE * 0.012, 6, 4, em(d * (BRACO + 0.05) + Vector3(0, -0.015, 0)))

func _helice() -> void:
	_pas(0.185, Color(0.2, 0.21, 0.25), Color(1.0, 0.72, 0.1), 3)

## Pás torcidas com ponta colorida e cubo.
func _pas(raio: float, c: Color, ponta: Color, n: int) -> void:
	for k in n:
		var x := em(Vector3.ZERO, Vector3(0, TAU * k / n, 0))
		mat(c, 0.35)
		caixa(Vector3(raio * 0.72, 0.006, raio * 0.2), 0.0028, x * em(Vector3(raio * 0.42, 0, 0), Vector3(0.28, 0, 0)))
		mat(ponta, 0.35)
		caixa(Vector3(raio * 0.2, 0.006, raio * 0.17), 0.0028, x * em(Vector3(raio * 0.88, 0, 0), Vector3(0.2, 0, 0)))
	metal(Color(0.75, 0.77, 0.8), 0.25)
	torno([Vector2(0.018, -0.008), Vector2(0.018, 0.008), Vector2(0.009, 0.018), Vector2(0, 0.02)], 10, em(Vector3.ZERO))

## O mesmo drone em tamanho de mochila, com as hélices paradas.
func _drone_dobrado() -> void:
	var b := em(Vector3(0, 0.36, 0)) * Transform3D(Basis.from_scale(Vector3.ONE * 0.62), Vector3.ZERO)
	base = b
	_drone()
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		base = b * em(Vector3(cos(a) * BRACO, 0.07, sin(a) * BRACO), Vector3(0, 0.6 + k * 1.3, 0))
		_helice()

# ---------------------------------------------------------------- drone que leva a alma
const BRACO_ALMA := 0.44

## Casco branco perolado com filetes de ouro, quatro turbinas em anel e, embaixo, o relicário
## de vidro aberto para onde a alma sobe.
func _drone_alma() -> void:
	var perola := Color(0.8, 0.82, 0.88)
	var ouro := Color(1.0, 0.76, 0.3)
	var grafite := Color(0.13, 0.14, 0.19)
	mat(perola, 0.16, 0.12)
	torno([Vector2(0.1, -0.085), Vector2(0.19, -0.05), Vector2(0.235, 0.0), Vector2(0.225, 0.035), Vector2(0.17, 0.082), Vector2(0.13, 0.1)], 28, em(Vector3.ZERO))
	mat(ouro, 0.2, 1.0)
	anel(0.234, 0.008, 32, 6, em(Vector3(0, 0.004, 0)), 1.3)
	anel(0.13, 0.006, 24, 5, em(Vector3(0, 0.101, 0)))
	# cúpula escura de vidro com coroa dourada
	mat(Color(0.05, 0.08, 0.14), 0.05, 0.1)
	bola(Vector3(0.128, 0.075, 0.128), 24, 6, em(Vector3(0, 0.1, 0)), 0.0, 0.5)
	mat(ouro, 0.2, 1.0)
	torno([Vector2(0.034, 0.168), Vector2(0.04, 0.176), Vector2(0.034, 0.184), Vector2(0.0, 0.184)], 12, em(Vector3.ZERO))
	for k in 5:
		var a := TAU * k / 5.0
		torno([Vector2(0.008, 0.18), Vector2(0.0, 0.215)], 5, em(Vector3(cos(a) * 0.03, 0, sin(a) * 0.03)))
	# fendas de luz em volta do casco
	mat(Color(0.6, 0.9, 1.0), 0.2, 0.0, 1.0)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		caixa(Vector3(0.06, 0.008, 0.008), 0.003, em(Vector3(cos(a) * 0.2, 0.055, sin(a) * 0.2), Vector3(0, PI * 0.5 - a, 0)))
	# relicário: aro de ouro, garras curvas e lente
	mat(grafite, 0.3, 0.6)
	torno([Vector2(0.0, -0.1), Vector2(0.07, -0.1), Vector2(0.1, -0.082)], 20, em(Vector3.ZERO))
	mat(ouro, 0.2, 1.0)
	anel(0.1, 0.009, 24, 6, em(Vector3(0, -0.092, 0)))
	for k in 4:
		var a := TAU * k / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		mat(perola, 0.2, 0.1)
		tubo([d * 0.1 + Vector3(0, -0.09, 0), d * 0.145 + Vector3(0, -0.15, 0), d * 0.125 + Vector3(0, -0.215, 0)], 0.011, 6)
		mat(ouro, 0.2, 1.0)
		torno([Vector2(0.0, -0.04), Vector2(0.012, 0.0), Vector2(0.0, 0.01)], 6, em(d * 0.12 + Vector3(0, -0.22, 0), Vector3(d.z * 0.4, 0, -d.x * 0.4)))
	# braços em asa e turbinas
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		var d := Vector3(cos(a), 0, sin(a))
		mat(perola, 0.18, 0.1)
		caixa(Vector3(0.17, 0.03, 0.06), 0.014, em(d * 0.27 + Vector3(0, 0.012, 0), Vector3(0, -a, 0)), 2)
		mat(ouro, 0.2, 1.0)
		caixa(Vector3(0.15, 0.006, 0.012), 0.002, em(d * 0.27 + Vector3(0, 0.029, 0), Vector3(0, -a, 0)))
		var c := em(d * BRACO_ALMA + Vector3(0, 0.012, 0))
		mat(perola, 0.16, 0.1)
		torno([Vector2(0.112, -0.03), Vector2(0.126, -0.034), Vector2(0.142, -0.012), Vector2(0.142, 0.018), Vector2(0.128, 0.034), Vector2(0.114, 0.026), Vector2(0.112, -0.03)], 24, c)
		mat(ouro, 0.2, 1.0)
		anel(0.129, 0.005, 24, 5, c * em(Vector3(0, 0.034, 0)))
		mat(Color(0.5, 0.88, 1.0), 0.2, 0.0, 0.9)
		anel(0.12, 0.004, 24, 4, c * em(Vector3(0, -0.035, 0)))
		mat(grafite, 0.35, 0.5)
		cil(0.024, 0.045, 10, c, 0.005)
		for q in 3:
			var b := a + TAU * (q + 0.5) / 3.0
			tubo([c * Vector3(cos(b) * 0.02, -0.018, sin(b) * 0.02), c * Vector3(cos(b) * 0.115, -0.018, sin(b) * 0.115)], 0.005, 4)

func _helice_alma() -> void:
	_pas(0.105, Color(0.85, 0.87, 0.92), Color(1.0, 0.76, 0.3), 5)
