extends SceneTree
## Expansão do mapa Yamatō: 6 bairros e 8 POIs grandes em lotes livres (sem construção,
## estrada, água ou POI; árvores saem do lote). Não regera nada do que já existe:
##   - aplaina o relevo de cada lote (piso = mediana) com rampa suave em volta, sem tocar
##     estradas nem água;
##   - tira árvores/enfeites do lote e reassenta os da rampa;
##   - prédios exploráveis = registros em construcoes.dat["locais"] (kit urbano: interior,
##     escadas, loot e rotas dos bots);
##   - marcos (pista, hangar, torre, silos, arquibancada, roda-gigante, celeiro, cúpula...)
##     = geometria acrescentada aos ladrilhos n_/f_ (a colisão sai de
##     tools/yamato/gerar_colisao_visual.gd, que lê as malhas);
##   - loot externo em construcoes.dat["loot"].
## Depois: refazer_ruas.gd -- --so-malhas (relevo), gerar_colisao_visual.gd (com janela),
## gerar_mascara_grama.gd. Uso: godot --headless --path . -s res://tools/yamato/construir_expansao.gd [-- --seco]

const L := preload("res://scripts/yamato/yamato_layout.gd")
const Lotes := preload("res://tools/yamato/lotes_expansao.gd")
const U := preload("res://scripts/buildings/urbanas.gd")
const DIR := "res://maps/yamato/"
const TILE := 125.0
const RAMPA := 16.0

var lt: RefCounted
var n := L.GRID + 1
var h := PackedFloat32Array()
var h0 := PackedFloat32Array()
var d: Dictionary
var veg: Dictionary
var estrada := PackedByteArray()
var _near := {}   # Vector2i -> {mat: SurfaceTool}
var _far := {}    # Vector2i -> SurfaceTool
var relatorio: Array[String] = []
# moldura do lote atual
var o := Vector2.ZERO
var g := 0.0
var piso := 0.0
var meia := Vector2.ZERO
var regiao := ""
var lotes_feitos: Array = []   # [Rect2 mundo, piso]
var n_locais := 0
var n_loot := 0
var decor_novo: Array = []   # [espécie, 6 floats]: entra depois de reassentar a vegetação
var loot_novo := PackedVector3Array()

func b(ids: Array) -> Callable:
	return func(c: Vector2) -> float:
		var w := L.pesos_bioma(c.x, c.y)
		var s := 0.0
		for i in ids:
			s += w[i]
		return s

func _initialize() -> void:
	var seco := "--seco" in OS.get_cmdline_user_args()
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	f.close()
	h0 = h.duplicate()
	d = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	veg = FileAccess.open(DIR + "vegetacao.dat", FileAccess.READ).get_var()
	estrada = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	for loc in d.locais:
		if str(loc.get("regiao", "")).begins_with("exp_"):
			print("EXPANSAO já aplicada (", loc.regiao, ")")
			quit()
			return
	lt = Lotes.new()
	lt.carregar()
	# id, nome, tamanho do lote (x local = largura), bioma, mínimo, costa, desnível máx.
	var specs := [
		["aeroporto", "Crow Airport", Vector2(330, 110), b([0, 7]), 0.6, false, 12.0],
		["arena", "Crow Arena", Vector2(170, 140), b([0, 7]), 0.6, false, 9.0],
		["fazenda", "Fazenda Esmeralda", Vector2(160, 130), b([0, 7]), 0.6, false, 9.0],
		["industria", "Iron Industries", Vector2(160, 120), b([0, 7, 4]), 0.5, false, 9.0],
		["shopping", "Crow Shopping", Vector2(150, 110), b([0, 7]), 0.6, false, 8.0],
		["porto", "Porto Dourado", Vector2(120, 90), b([0, 7, 4, 3]), 0.2, true, 10.0],
		["parque", "Rush Park", Vector2(140, 140), b([0, 7]), 0.6, false, 9.0],
		["academia", "Academia Central", Vector2(140, 120), b([0, 7]), 0.6, false, 8.0],
		["omega", "Complexo Ômega", Vector2(110, 95), b([5, 3]), 0.5, false, 12.0],
		["neo", "Neo Crow City", Vector2(140, 110), b([0, 7]), 0.6, false, 8.0],
		["sunset", "Sunset Hills", Vector2(130, 90), b([0, 7]), 0.6, false, 7.0],
		["tropical", "Vila Tropical", Vector2(120, 90), b([3, 4]), 0.6, false, 7.0],
		["frost", "Frost Village", Vector2(100, 80), b([1]), 0.35, false, 14.0],
		["dust", "Dust Town", Vector2(105, 80), b([2]), 0.35, false, 12.0],
	]
	var achados: Array = []
	for s in specs:
		var res: Dictionary = lt.achar(s[2], s[3], s[4], s[5], s[6])
		if res.is_empty():
			relatorio.append("SEM LOTE: %s" % s[1])
			continue
		lt.reservar(res.ret)
		achados.append([s, res])
	for par in achados:
		var s: Array = par[0]
		var res: Dictionary = par[1]
		_abrir_lote(s, res)
		call("_" + s[0])
		relatorio.append("%s: centro %s, giro %d°, piso %.1f m, desnível %.1f m, estrada a %.0f m" % [s[1], str(o.round()), roundi(rad_to_deg(g)), piso, res.desnivel, res.estrada])
	for linha in relatorio:
		print(linha)
	print("EXPANSAO locais=%d loot=%d ladrilhos=%d" % [n_locais, n_loot, _near.size()])
	if seco:
		quit()
		return
	_aplainar()
	_vegetacao()
	for par in decor_novo:
		if not d.decor.has(par[0]):
			d.decor[par[0]] = PackedFloat32Array()
		var a: PackedFloat32Array = d.decor[par[0]]
		a.append_array(par[1])
		d.decor[par[0]] = a
	var lp: PackedVector3Array = d.loot
	lp.append_array(loot_novo)
	d.loot = lp
	_gravar_ladrilhos()
	_salvar()
	print("EXPANSAO_FIM")
	quit()

# ------------------------------------------------------------ moldura do lote
func _abrir_lote(s: Array, res: Dictionary) -> void:
	o = res.c
	meia = s[2] * 0.5
	piso = res.piso
	regiao = "exp_" + s[0]
	# frente (+Z local) para o lado da estrada mais próxima
	var g0: float = res.giro
	var melhor := INF
	g = g0
	for cand in [g0, g0 + PI]:
		var frente := Vector2(sin(cand), cos(cand))
		for dist in range(0, 260, 6):
			var p := o + frente * (meia.y + dist)
			if estrada[_vertice(p)] > 120:
				if dist < melhor:
					melhor = dist
					g = cand
				break
	g = fmod(g, TAU)
	lotes_feitos.append([_ret_mundo(Vector2.ZERO, meia), piso])

## Local (x, y acima do piso, z) -> mundo.
func W(x: float, y: float, z: float) -> Vector3:
	var p := Basis(Vector3.UP, g) * Vector3(x, 0, z)
	return Vector3(o.x + p.x, piso + y, o.y + p.z)

func _ret_mundo(c: Vector2, m: Vector2) -> Rect2:
	var r := Rect2()
	var primeiro := true
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var w := W(c.x + sx * m.x, 0, c.y + sz * m.y)
			var q := Vector2(w.x, w.z)
			if primeiro:
				r = Rect2(q, Vector2.ZERO)
				primeiro = false
			else:
				r = r.expand(q)
	return r

# ------------------------------------------------------------ prédios exploráveis
func predio(tipo: String, nome: String, x: float, z: float, giro_l := 0.0) -> void:
	var meia_p := Vector2(13, 13.5)
	var desloc := 5.5
	if U.PLANTAS.has(tipo):
		meia_p = Vector2(U.PLANTAS[tipo][0] * 0.5 + 2.0, 9.0)
		desloc = 3.0
	var gl := g + giro_l
	var p := Basis(Vector3.UP, gl) * Vector3(0, 0, desloc)
	var c := W(x, 0.035, z)
	var lote := Rect2()
	var primeiro := true
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var q3 := c + Basis(Vector3.UP, gl) * Vector3(sx * meia_p.x, 0, sz * meia_p.y + desloc)
			var q := Vector2(q3.x, q3.z)
			if primeiro:
				lote = Rect2(q, Vector2.ZERO)
				primeiro = false
			else:
				lote = lote.expand(q)
	d.locais.append({"tipo": tipo, "nome": nome, "regiao": regiao, "pos": c, "giro": fmod(gl + TAU * 2.0, TAU), "lote": lote})
	n_locais += 1

func loot(x: float, z: float, y := 0.3) -> void:
	loot_novo.append(W(x, y, z))
	n_loot += 1

func arvore(esp: String, x: float, z: float, escala := 1.0) -> void:
	var w := W(x, 0, z)
	decor_novo.append([esp, PackedFloat32Array([w.x, w.y, w.z, randf() * TAU, escala, randf_range(0.35, 0.75)])])

func carro(x: float, z: float, giro_l: float, cor: Color) -> void:
	var w := W(x, 0.0, z)
	var a: PackedFloat32Array = d.carros
	a.append_array(PackedFloat32Array([w.x, w.y, w.z, g + giro_l, cor.r, cor.g, cor.b]))
	d.carros = a

# ------------------------------------------------------------ geometria
func _tile(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int((p.x + L.MAP_SIZE * 0.5) / TILE), 0, 23), clampi(int((p.z + L.MAP_SIZE * 0.5) / TILE), 0, 23))

func _st(t: Vector2i, mat: String) -> SurfaceTool:
	if not _near.has(t):
		_near[t] = {}
	if not _near[t].has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_near[t][mat] = st
	return _near[t][mat]

func _st_longe(t: Vector2i) -> SurfaceTool:
	if not _far.has(t):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_far[t] = st
	return _far[t]

## Quadrilátero com a face para `nrm` (corrige a ordem se vier invertida).
func _quad(st: SurfaceTool, p: Array, nrm: Vector3, cor: Color) -> void:
	var a: Vector3 = p[0]
	var bb: Vector3 = p[1]
	var c: Vector3 = p[2]
	if (bb - a).cross(c - a).dot(nrm) > 0.0:
		p = [p[0], p[3], p[2], p[1]]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm)
		st.set_color(cor)
		st.add_vertex(p[k])

func _tri(st: SurfaceTool, a: Vector3, bb: Vector3, c: Vector3, nrm: Vector3, cor: Color) -> void:
	if (bb - a).cross(c - a).dot(nrm) > 0.0:
		var t := bb
		bb = c
		c = t
	for v in [a, bb, c]:
		st.set_normal(nrm)
		st.set_color(cor)
		st.add_vertex(v)

## Caixa em espaço local do lote: centro (x, y acima do piso, z), tamanho, giro local.
func caixa(x: float, y: float, z: float, s: Vector3, cor: Color, mat := "fosco", giro_l := 0.0, longe := true) -> void:
	caixa_b(W(x, y, z), s, Basis(Vector3.UP, g + giro_l), cor, mat, longe)

func caixa_b(c: Vector3, s: Vector3, bs: Basis, cor: Color, mat := "fosco", longe := true) -> void:
	var t := _tile(c)
	var st := _st(t, mat)
	var e := [bs.x * s.x * 0.5, bs.y * s.y * 0.5, bs.z * s.z * 0.5]
	var vai_longe := longe and maxf(s.x, maxf(s.y, s.z)) > 4.0
	for i in 3:
		var u: Vector3 = e[(i + 1) % 3]
		var v: Vector3 = e[(i + 2) % 3]
		for sg in [1.0, -1.0]:
			var q: Vector3 = c + e[i] * sg
			var nrm: Vector3 = (e[i] as Vector3).normalized() * sg
			var pts := [q - u - v, q + u - v, q + u + v, q - u + v]
			var tom := cor.darkened(0.12) if nrm.y < -0.5 else cor
			_quad(st, pts, nrm, tom)
			if vai_longe and nrm.y > -0.5:
				_quad(_st_longe(t), pts, nrm, tom)

## Cilindro: base em (x, y, z) local, eixo vertical (ou o eixo y de `bs`).
func cilindro(x: float, y: float, z: float, r: float, alt: float, cor: Color, mat := "fosco", seg := 12, bs := Basis(), topo := true) -> void:
	cilindro_b(W(x, y, z), r, alt, cor, mat, seg, Basis(Vector3.UP, g) * bs, topo)

func cilindro_b(base: Vector3, r: float, alt: float, cor: Color, mat := "fosco", seg := 12, bs := Basis(), topo := true) -> void:
	var t := _tile(base)
	var st := _st(t, mat)
	var up := bs.y * alt
	var longe := alt > 6.0 or r > 3.0
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var d0 := bs.x * cos(a0) + bs.z * sin(a0)
		var d1 := bs.x * cos(a1) + bs.z * sin(a1)
		var pts := [base + d0 * r, base + d1 * r, base + d1 * r + up, base + d0 * r + up]
		var nrm := (d0 + d1).normalized()
		_quad(st, pts, nrm, cor)
		if longe:
			_quad(_st_longe(t), pts, nrm, cor)
		if topo:
			_tri(st, base + up, base + d0 * r + up, base + d1 * r + up, bs.y, cor.lightened(0.06))
			_tri(st, base, base + d0 * r, base + d1 * r, -bs.y, cor.darkened(0.15))
			if longe:
				_tri(_st_longe(t), base + up, base + d0 * r + up, base + d1 * r + up, bs.y, cor)

## Cone/pirâmide (tendas, telhado do carrossel, ponta de torre).
func cone(x: float, y: float, z: float, r: float, alt: float, cor: Color, mat := "fosco", seg := 8) -> void:
	var base := W(x, y, z)
	var st := _st(_tile(base), mat)
	var ponta := base + Vector3.UP * alt
	for k in seg:
		var a0 := TAU * k / seg + g
		var a1 := TAU * (k + 1) / seg + g
		var p0 := base + Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := base + Vector3(cos(a1), 0, sin(a1)) * r
		var nrm := (p1 - p0).cross(ponta - p0).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		_tri(st, p0, p1, ponta, nrm, cor)

## Telhado de duas águas: beiral em (x, y, z), cumeeira ao longo do x local.
func telhado(x: float, y: float, z: float, larg: float, fundo: float, alt: float, cor: Color, mat := "telha", giro_l := 0.0) -> void:
	var bs := Basis(Vector3.UP, g + giro_l)
	var c := W(x, y, z)
	var st := _st(_tile(c), mat)
	var ex := bs.x * larg * 0.5
	var ez := bs.z * fundo * 0.5
	var topo := Vector3.UP * alt
	for sg in [1.0, -1.0]:
		var a: Vector3 = c - ex + ez * sg
		var bb: Vector3 = c + ex + ez * sg
		var nrm: Vector3 = (bs.z * sg * alt + Vector3.UP * fundo * 0.5).normalized()
		_quad(st, [a, bb, c + ex + topo, c - ex + topo], nrm, cor)
		_quad(_st_longe(_tile(c)), [a, bb, c + ex + topo, c - ex + topo], nrm, cor)
		var lado: Vector3 = c + ex * sg
		_tri(st, lado - ez, lado + ez, lado + topo, bs.x * sg, cor.darkened(0.1))

## Piso (laje rasa com o topo a `y` acima do piso do lote).
func laje(x: float, z: float, sx: float, sz: float, cor: Color, y := 0.02, mat := "fosco", giro_l := 0.0) -> void:
	caixa(x, y - 0.25, z, Vector3(sx, 0.5, sz), cor, mat, giro_l)

func poste(x: float, z: float, alt := 6.0) -> void:
	caixa(x, alt * 0.5, z, Vector3(0.22, alt, 0.22), Color("3b4150"), "metal", 0.0, false)
	caixa(x, alt + 0.05, z, Vector3(0.9, 0.18, 0.4), Color("3b4150"), "metal", 0.0, false)
	caixa(x, alt - 0.08, z, Vector3(0.6, 0.06, 0.28), Color("fff3c4"), "luz", 0.0, false)

func cerca(x0: float, z0: float, x1: float, z1: float, cor := Color("e9e2d0"), alt := 1.2) -> void:
	var a := Vector2(x0, z0)
	var c := Vector2(x1, z1)
	var comp := a.distance_to(c)
	var dir := (c - a) / maxf(comp, 0.01)
	var giro_l := atan2(-dir.y, dir.x)
	var k := 0.0
	while k <= comp:
		var p := a + dir * k
		caixa(p.x, alt * 0.5, p.y, Vector3(0.16, alt, 0.16), cor, "madeira", 0.0, false)
		k += 3.0
	var m := (a + c) * 0.5
	for yy in [alt * 0.45, alt * 0.85]:
		caixa(m.x, yy, m.y, Vector3(comp, 0.1, 0.06), cor, "madeira", giro_l, false)

func banco(x: float, z: float, giro_l := 0.0) -> void:
	caixa(x, 0.45, z, Vector3(1.8, 0.1, 0.5), Color("9a6a43"), "madeira", giro_l, false)
	for s in [-0.75, 0.75]:
		var p := Vector2(s, 0).rotated(-giro_l)
		caixa(x + p.x, 0.22, z + p.y, Vector3(0.12, 0.44, 0.45), Color("3b4150"), "metal", giro_l, false)

func conteiner(x: float, y: float, z: float, cor: Color, giro_l := 0.0) -> void:
	caixa(x, y + 1.3, z, Vector3(6.1, 2.6, 2.45), cor, "metal", giro_l)
	for s in [-1.0, 1.0]:
		var p := Vector2(s * 3.06, 0).rotated(-giro_l)
		caixa(x + p.x, y + 1.3, z + p.y, Vector3(0.08, 2.5, 2.3), cor.darkened(0.25), "metal", giro_l, false)

# ------------------------------------------------------------ bairros
func _sunset() -> void:
	laje(0, 0, meia.x * 2.0 - 8.0, 8.0, Color("4a4d57"), 0.06, "chao")
	laje(meia.x - 14.0, (meia.y) * 0.5 + 2.0, 8.0, meia.y - 4.0, Color("4a4d57"), 0.06, "chao")
	for x in [-45.0, -15.0, 15.0, 45.0]:
		predio("casa_sunset", "Casa de Sunset Hills", x, -20.0, 0.0)
		cerca(x - 9.0, -6.5, x - 3.5, -6.5, Color("fff1dc"), 0.9)
		cerca(x + 3.5, -6.5, x + 9.0, -6.5, Color("fff1dc"), 0.9)
		arvore("sakura" if int(x) % 2 == 0 else "folhosa", x + 15.0, -38.0, 1.0)
	for x in [-45.0, -15.0]:
		predio("casa_sunset", "Casa de Sunset Hills", x, 20.0, PI)
		arvore("arbusto", x + 15.0, 34.0, 1.2)
	predio("residencial", "Sobrado Poente", 15.0, 20.0, PI)
	for x in range(-55, 60, 22):
		poste(x, 5.2)
	loot(0, 0)
	loot(-30, 2)
	loot(30, -2)

func _neo() -> void:
	laje(0, 0, meia.x * 2.0 - 6.0, meia.y * 2.0 - 6.0, Color("c9ccd4"))
	predio("torre_neo", "Torre Neo Crow", -40.0, -28.0, 0.0)
	predio("torre_neo", "Torre Neo Crow II", 40.0, -28.0, 0.0)
	predio("arranha_ceu", "Edifício Pulso", -40.0, 24.0, PI)
	predio("residencial_grande", "Residencial Néon", 40.0, 24.0, PI)
	# praça: fonte, totens de néon, bancos
	cilindro(0, 0.06, 0, 7.0, 0.7, Color("a7adbd"), "fosco", 20)
	cilindro(0, 0.5, 0, 6.2, 0.25, Color("49b8ff"), "brilho", 20)
	cilindro(0, 0.7, 0, 0.9, 3.2, Color("dfe4ee"), "fosco", 12)
	for s in [-1.0, 1.0]:
		caixa(s * 14.0, 4.0, 0, Vector3(1.4, 8.0, 1.4), Color("1b2140"), "metal")
		caixa(s * 14.0, 4.5, 0.72, Vector3(1.0, 6.5, 0.05), Color("ff3fb1") if s < 0 else Color("37e6ff"), "neon", 0.0, false)
		caixa(s * 14.0, 4.5, -0.72, Vector3(1.0, 6.5, 0.05), Color("37e6ff") if s < 0 else Color("ff3fb1"), "neon", 0.0, false)
		for k in 3:
			banco(s * 9.0, -6.0 + k * 6.0, PI * 0.5)
	for x in [-60.0, -20.0, 20.0, 60.0]:
		poste(x, 0.0, 7.0)
	for k in 4:
		carro(-22.0 + k * 14.0, 40.0, PI * 0.5, [Color("37e6ff"), Color("ff3fb1"), Color("f2f2f2"), Color("2f2f36")][k])
	loot(0, 9)
	loot(-14, -4)
	loot(14, 4)

func _tropical() -> void:
	var casas := [[-35.0, -18.0, 0.0], [0.0, -24.0, 0.0], [36.0, -16.0, 0.0], [-28.0, 22.0, PI], [24.0, 24.0, PI]]
	for c in casas:
		predio("casa_tropical", "Casa da Vila Tropical", c[0], c[1], c[2])
	# passarelas de madeira e mirante
	laje(0, 0, meia.x * 2.0 - 12.0, 4.0, Color("a87a4d"), 0.3, "madeira")
	laje(0, 20.0, 4.0, 36.0, Color("a87a4d"), 0.3, "madeira")
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			caixa(50.0 + s * 2.2, 3.5, 30.0 + t * 2.2, Vector3(0.4, 7.0, 0.4), Color("7a5232"), "madeira")
			caixa(50.0 + s * 2.2, 8.2, 30.0 + t * 2.2, Vector3(0.24, 2.6, 0.24), Color("7a5232"), "madeira")   # segura o telhado
	laje(50.0, 30.0, 6.0, 6.0, Color("a87a4d"), 7.0, "madeira")
	cone(50.0, 9.2, 30.0, 5.0, 2.6, Color("e9c46a"), "madeira", 4)
	for k in 6:
		arvore("palmeira", -50.0 + k * 20.0, 36.0 if k % 2 == 0 else -36.0, 1.1)
	loot(50.0, 30.0, 7.3)
	loot(0, 2)
	loot(-10, 20)

func _frost() -> void:
	var chales := [[-28.0, -16.0, 0.0], [10.0, -20.0, 0.0], [-14.0, 18.0, PI], [24.0, 16.0, PI]]
	for c in chales:
		predio("chale_gelo", "Chalé de Frost Village", c[0], c[1], c[2])
	# fogueira com pedras, lenha e trenós
	for k in 10:
		var a := TAU * k / 10.0
		caixa(cos(a) * 2.4 + 34.0, 0.25, sin(a) * 2.4, Vector3(0.7, 0.5, 0.7), Color("8d8f96"), "fosco", a, false)
	caixa(34.0, 0.4, 0, Vector3(2.4, 0.3, 0.35), Color("6b4a2f"), "madeira", 0.6, false)
	caixa(34.0, 0.4, 0, Vector3(2.4, 0.3, 0.35), Color("6b4a2f"), "madeira", -0.6, false)
	caixa(34.0, 0.9, 0, Vector3(0.8, 0.9, 0.8), Color("ff8a2a"), "luz", 0.0, false)
	for k in 3:
		caixa(-40.0, 0.5 + k * 0.6, 4.0, Vector3(4.0, 0.55, 0.55), Color("7a5232"), "madeira", 0.0, false)
	caixa(40.0, 0.4, -24.0, Vector3(1.4, 0.4, 3.2), Color("c0392b"), "madeira", 0.2, false)
	for k in 5:
		arvore("pinheiro_neve", -45.0 + k * 22.0, -34.0, 1.2)
	loot(34.0, 4.0)
	loot(-40.0, 8.0)

func _dust() -> void:
	laje(0, 0, meia.x * 2.0 - 6.0, 10.0, Color("c9a26b"), 0.05, "fosco")
	predio("casa_adobe", "Casa de Adobe", -32.0, -18.0, 0.0)
	predio("casa_adobe", "Casa de Adobe", 0.0, -18.0, 0.0)
	predio("hotel", "Saloon Poeira Alta", 28.0, -18.0, 0.0)
	predio("casa_adobe", "Casa de Adobe", -20.0, 20.0, PI)
	# caixa-d'água em pernas, carroça, cactos
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			caixa(26.0 + s * 2.0, 4.5, 22.0 + t * 2.0, Vector3(0.35, 9.0, 0.35), Color("6b4a2f"), "madeira")
	cilindro(26.0, 9.0, 22.0, 3.0, 3.6, Color("8a5a35"), "madeira", 14)
	cone(26.0, 12.6, 22.0, 3.3, 1.2, Color("6b4a2f"), "madeira", 14)
	caixa(6.0, 1.0, 14.0, Vector3(4.0, 0.8, 2.2), Color("8a5a35"), "madeira", 0.3, false)
	for s in [-1.0, 1.0]:
		cilindro(6.0 + s * 1.2, 0.0, 14.0 + 1.3, 0.7, 0.15, Color("4a3220"), "madeira", 10, Basis(Vector3.RIGHT, PI * 0.5))
	for k in 6:
		arvore("palmeira" if k % 3 == 0 else "arbusto", -45.0 + k * 18.0, 34.0, 0.9)
	loot(26.0, 22.0, 12.7)
	loot(0, 2)

func _porto() -> void:
	laje(0, 0, meia.x * 2.0 - 6.0, meia.y * 2.0 - 6.0, Color("b9b4a6"))
	predio("galpao_ferro", "Armazém Dourado 1", -36.0, -22.0, 0.0)
	predio("galpao_ferro", "Armazém Dourado 2", -8.0, -22.0, 0.0)
	# pilhas de contêineres e pórtico dourado sobre elas
	var cores := [Color("e58a1f"), Color("2e86de"), Color("27ae60"), Color("c0392b"), Color("8e44ad"), Color("f1c40f")]
	for fila in 3:
		for k in 4:
			var cx := 22.0 + fila * 3.2
			var cz := -26.0 + k * 7.0
			var alt := (fila + k) % 3
			for nv in alt + 1:
				conteiner(cx, 0.02 + nv * 2.6, cz, cores[(fila * 4 + k + nv) % cores.size()], PI * 0.5)
	var ouro := Color("e0a31c")
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			caixa(25.0 + s * 9.0, 7.0, -4.0 + t * 1.6, Vector3(0.8, 14.0, 0.8), ouro, "metal")
		caixa(25.0 + s * 9.0, 0.6, -4.0, Vector3(1.6, 1.2, 4.2), Color("3a3d44"), "metal")
	caixa(25.0, 14.4, -4.0, Vector3(22.0, 1.2, 4.4), ouro, "metal")
	caixa(25.0, 13.2, -4.0, Vector3(3.0, 1.6, 3.0), Color("24364f"), "metal")
	# cabeços de amarração, farolete e lanternas
	for k in 6:
		cilindro(-50.0 + k * 20.0, 0.02, 40.0, 0.35, 0.8, Color("2f2f36"), "metal", 8)
	cilindro(50.0, 0.02, 38.0, 1.4, 9.0, Color("f2f2f2"), "fosco", 12)
	cilindro(50.0, 9.0, 38.0, 1.6, 2.0, Color("ffd36b"), "luz", 12)
	cone(50.0, 11.0, 38.0, 1.7, 1.6, Color("c0392b"), "metal", 12)
	for x in [-45.0, -15.0, 15.0, 45.0]:
		poste(x, 8.0, 7.0)
	loot(25.0, -4.0, 14.9)
	loot(-22.0, 6.0)
	loot(10.0, 20.0)

# ------------------------------------------------------------ POIs
func _industria() -> void:
	laje(0, 0, meia.x * 2.0 - 8.0, meia.y * 2.0 - 8.0, Color("9fa1a3"))
	predio("galpao_ferro", "Oficina Iron", -50.0, 36.0, PI)
	predio("galpao_ferro", "Almoxarifado Iron", -10.0, 36.0, PI)
	# nave da fundição (marco): paredes, telhado em dente de serra, portão
	var cx := 30.0
	var cz := -20.0
	caixa(cx, 7.0, cz - 12.0, Vector3(44.0, 14.0, 0.6), Color("b7472a"), "fosco")
	caixa(cx, 7.0, cz + 12.0, Vector3(44.0, 14.0, 0.6), Color("b7472a"), "fosco")
	caixa(cx - 22.0, 7.0, cz, Vector3(0.6, 14.0, 24.0), Color("b7472a"), "fosco")
	caixa(cx + 22.0, 10.5, cz, Vector3(0.6, 7.0, 24.0), Color("b7472a"), "fosco")
	for s in [-1.0, 1.0]:
		caixa(cx + 22.0, 3.5, cz + s * 8.0, Vector3(0.6, 7.0, 8.0), Color("b7472a"), "fosco")
	for k in 4:
		telhado(cx - 16.5 + k * 11.0, 14.0, cz, 24.0, 11.0, 2.2, Color("5a6068"), "metal", PI * 0.5)
	# silos, chaminés, tubulação
	for k in 3:
		cilindro(-60.0 + k * 11.0, 0.06, -32.0, 4.2, 18.0, Color("d6d9dd"), "metal", 16)
		cone(-60.0 + k * 11.0, 18.06, -32.0, 4.4, 2.4, Color("8d939b"), "metal", 16)
	for k in 2:
		cilindro(62.0, 0.06, -40.0 + k * 9.0, 1.7, 32.0, Color("f2f2f2") if k == 0 else Color("c0392b"), "fosco", 12)
		cilindro(62.0, 26.0, -40.0 + k * 9.0, 1.85, 2.0, Color("c0392b") if k == 0 else Color("f2f2f2"), "fosco", 12, Basis(), false)
	caixa(-27.0, 12.0, -32.0, Vector3(16.0, 1.2, 1.2), Color("5a6068"), "metal")
	cilindro(-38.0, 13.0, -32.0, 0.6, 28.0, Color("8d939b"), "metal", 8, Basis(Vector3.FORWARD, -PI * 0.5), false)
	for k in 4:
		conteiner(-60.0 + k * 7.0, 0.06, 8.0, [Color("e58a1f"), Color("2e86de"), Color("27ae60"), Color("c0392b")][k], PI * 0.5)
	conteiner(-53.0, 2.66, 8.0, Color("f1c40f"), PI * 0.5)
	for x in [-70.0, -30.0, 10.0, 50.0]:
		poste(x, 18.0, 8.0)
	loot(cx, cz)
	loot(cx - 12.0, cz + 6.0)
	loot(-49.0, -26.0)
	loot(-46.0, 14.0)

func _shopping() -> void:
	laje(0, 18.0, meia.x * 2.0 - 8.0, 60.0, Color("3d4048"), 0.06, "chao")
	laje(0, -16.0, meia.x * 2.0 - 8.0, 10.0, Color("e6e1d8"))
	for k in 3:
		predio("loja_crow", ["Crow Shopping Ala Leste", "Crow Shopping Central", "Crow Shopping Ala Oeste"][k], -48.0 + k * 48.0, -34.0, 0.0)
	# galeria coberta entre as lojas e o estacionamento
	caixa(0, 5.4, -15.0, Vector3(140.0, 0.4, 7.0), Color("2a2340"), "metal")
	for x in range(-66, 70, 12):
		cilindro(x, 0.06, -12.0, 0.25, 5.2, Color("e83f6f"), "metal", 8)
	caixa(0, 5.85, -11.6, Vector3(140.0, 0.5, 0.2), Color("ff7aa8"), "neon", 0.0, false)
	# vagas pintadas e carros
	for x in range(-64, 66, 6):
		for zz in [8.0, 30.0]:
			caixa(x, 0.075, zz, Vector3(0.15, 0.03, 5.0), Color("f2f2f2"), "fosco", 0.0, false)
	var cores := [Color("d94c4c"), Color("f2f2f2"), Color("3f6fd1"), Color("f2c14e"), Color("2f2f36"), Color("27ae60")]
	for k in 8:
		carro(-61.0 + k * 18.0, 8.0 if k % 2 == 0 else 30.0, 0.0, cores[k % cores.size()])
	# totem
	caixa(64.0, 7.0, 44.0, Vector3(3.0, 14.0, 1.2), Color("2a2340"), "metal")
	caixa(64.0, 11.0, 44.62, Vector3(2.4, 4.0, 0.05), Color("ff3f7f"), "neon", 0.0, false)
	for x in [-60.0, -20.0, 20.0, 60.0]:
		poste(x, 19.0, 7.0)
	loot(0, -15.0)
	loot(-40.0, 19.0)
	loot(40.0, 19.0)

func _academia() -> void:
	laje(0, 0, meia.x * 2.0 - 8.0, meia.y * 2.0 - 8.0, Color("ddd6c8"))
	predio("escola", "Academia Central", -32.0, -26.0, 0.0)
	predio("residencial_grande", "Alojamento da Academia", 34.0, -26.0, 0.0)
	# quadra poliesportiva com arquibancada e traves
	var qx := 0.0
	var qz := 30.0
	laje(qx, qz, 40.0, 22.0, Color("2f8f5b"), 0.1)
	for s in [-1.0, 1.0]:
		caixa(qx + s * 20.0, 0.14, qz, Vector3(0.2, 0.02, 22.0), Color("f2f2f2"), "fosco", 0.0, false)
		caixa(qx, 0.14, qz + s * 11.0, Vector3(40.0, 0.02, 0.2), Color("f2f2f2"), "fosco", 0.0, false)
		caixa(qx + s * 18.6, 1.0, qz, Vector3(0.12, 2.0, 5.0), Color("f2f2f2"), "metal", 0.0, false)
	caixa(qx, 0.14, qz, Vector3(0.2, 0.02, 22.0), Color("f2f2f2"), "fosco", 0.0, false)
	for k in 3:
		caixa(qx, 0.4 + k * 0.6, qz - 14.0 - k * 1.2, Vector3(36.0, 0.6 + k * 1.2, 1.2), Color("f2b134") if k % 2 else Color("2c4a7a"), "fosco", 0.0, true)
	# mastro e jardim
	cilindro(-60.0, 0.1, 30.0, 0.12, 10.0, Color("dfe4ee"), "metal", 8)
	caixa(-58.6, 9.0, 30.0, Vector3(2.6, 1.6, 0.04), Color("2c4a7a"), "fosco", 0.0, false)
	for k in 4:
		arvore("sakura", 58.0, 10.0 + k * 12.0, 1.0)
	loot(qx, qz)
	loot(-60.0, 34.0)

func _aeroporto() -> void:
	# pista 300 × 30 com faixas, cabeceiras e pátio
	laje(0, 18.0, 300.0, 30.0, Color("3a3d44"), 0.08, "chao")
	laje(-40.0, -10.0, 150.0, 26.0, Color("4a4d55"), 0.07, "chao")
	var x := -140.0
	while x < 140.0:
		caixa(x, 0.1, 18.0, Vector3(12.0, 0.03, 0.6), Color("f2f2f2"), "fosco", 0.0, false)
		x += 24.0
	for s in [-1.0, 1.0]:
		caixa(0, 0.1, 18.0 + s * 14.2, Vector3(300.0, 0.03, 0.4), Color("f2f2f2"), "fosco", 0.0, false)
		for k in 6:
			caixa(s * 145.0, 0.1, 6.0 + k * 4.8, Vector3(8.0, 0.03, 1.6), Color("f2f2f2"), "fosco", 0.0, false)
	predio("terminal_aero", "Terminal Crow Airport", -90.0, -34.0, 0.0)
	predio("terminal_aero", "Terminal de Cargas", -50.0, -34.0, 0.0)
	# hangar (marco aberto na frente)
	var hx := 40.0
	var hz := -30.0
	caixa(hx, 7.0, hz - 13.0, Vector3(40.0, 14.0, 0.6), Color("c9ced6"), "metal")
	for s in [-1.0, 1.0]:
		caixa(hx + s * 20.0, 7.0, hz, Vector3(0.6, 14.0, 26.0), Color("c9ced6"), "metal")
	for k in 5:
		# chapas em arco, encostadas uma na outra e nas paredes
		var a0 := PI * k / 5.0
		var a1 := PI * (k + 1) / 5.0
		var dy := (sin(a1) - sin(a0)) * 5.0
		var dz := (cos(a0) - cos(a1)) * 13.3
		var meio_c := W(hx, 14.0 + (sin(a0) + sin(a1)) * 2.5, hz - (cos(a0) + cos(a1)) * 6.65)
		caixa_b(meio_c, Vector3(41.0, 0.5, Vector2(dy, dz).length() + 0.5), Basis(Vector3.UP, g) * Basis(Vector3.RIGHT, -atan2(dy, dz)), Color("2e86de"), "metal")
	caixa(hx, 13.0, hz + 13.0, Vector3(40.0, 2.0, 0.6), Color("24364f"), "metal")
	# avião estacionado
	var ax := hx
	var az := hz + 2.0
	cilindro_b(W(ax - 11.0, 2.6, az), 1.9, 22.0, Color("f4f6f9"), "metal", 14, Basis(Vector3.UP, g) * Basis(Vector3.FORWARD, PI * 0.5))
	caixa(ax + 1.0, 2.6, az, Vector3(5.0, 0.35, 24.0), Color("dfe4ee"), "metal")
	caixa(ax - 9.5, 5.6, az, Vector3(3.0, 4.6, 0.3), Color("2e86de"), "metal")
	caixa(ax - 9.5, 3.4, az, Vector3(2.4, 0.25, 8.0), Color("dfe4ee"), "metal")
	for s in [-1.0, 1.0]:
		cilindro(ax + 2.0, 0.06, az + s * 4.0, 0.15, 1.8, Color("3b4150"), "metal", 6)
	# torre de controle
	var tx := 110.0
	var tz := -36.0
	cilindro(tx, 0.06, tz, 2.6, 22.0, Color("eef1f5"), "fosco", 14)
	cilindro(tx, 22.0, tz, 4.6, 0.6, Color("24364f"), "metal", 14)
	cilindro(tx, 22.6, tz, 4.3, 3.0, Color("9fd6ff"), "vidro", 14, Basis(), false)
	cilindro(tx, 25.6, tz, 4.8, 0.6, Color("24364f"), "metal", 14)
	cone(tx, 26.2, tz, 1.0, 4.0, Color("dfe4ee"), "metal", 8)
	caixa(tx, 30.4, tz, Vector3(0.6, 0.6, 0.6), Color("ff3b3b"), "luz", 0.0, false)
	for k in 6:
		poste(-130.0 + k * 50.0, 1.5, 6.0)
	loot(tx, tz + 5.0)
	loot(hx, hz - 6.0)
	loot(-10.0, -10.0)
	loot(110.0, -15.0)

func _parque() -> void:
	laje(0, 0, meia.x * 2.0 - 8.0, meia.y * 2.0 - 8.0, Color("e8dcc6"))
	predio("loja_crow", "Bilheteria Rush Park", 0.0, 52.0, PI)
	# roda-gigante
	var rx := -30.0
	var rz := -30.0
	var rr := 16.0
	var cy := rr + 3.0
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			var pe := W(rx + t * 7.0, 0.0, rz + s * 2.2)
			var hub := W(rx, cy, rz + s * 2.2)
			var meio := (pe + hub) * 0.5
			var dirv := (hub - pe)
			var bs := Basis.looking_at(dirv.normalized(), Basis(Vector3.UP, g).z)
			caixa_b(meio, Vector3(0.6, 0.6, dirv.length()), bs, Color("ff4fa3"), "metal")
	cilindro_b(W(rx, cy, rz - 2.6), 1.0, 5.2, Color("5b2a6e"), "metal", 12, Basis(Vector3.UP, g) * Basis(Vector3.RIGHT, PI * 0.5))
	var raios := 16
	for k in raios:
		var a := TAU * k / raios
		var p := Vector3(cos(a) * rr, sin(a) * rr, 0)
		var a2 := TAU * (k + 1) / raios
		var p2 := Vector3(cos(a2) * rr, sin(a2) * rr, 0)
		for s in [-1.0, 1.0]:
			var c0 := W(rx, cy, rz + s * 1.6) + Basis(Vector3.UP, g) * p
			var c1 := W(rx, cy, rz + s * 1.6) + Basis(Vector3.UP, g) * p2
			var bs := Basis.looking_at((c1 - c0).normalized(), Vector3.UP if absf((c1 - c0).normalized().y) < 0.95 else Basis(Vector3.UP, g).x)
			caixa_b((c0 + c1) * 0.5, Vector3(0.35, 0.35, c0.distance_to(c1)), bs, Color("ffd23f"), "metal")
		if k % 2 == 0:
			var cab := W(rx, cy, rz) + Basis(Vector3.UP, g) * p - Vector3(0, 1.4, 0)
			caixa_b(cab, Vector3(1.9, 1.9, 2.4), Basis(Vector3.UP, g), [Color("ff4fa3"), Color("37e6ff"), Color("8ae65c"), Color("ffd23f")][(k / 2) % 4], "fosco")
	# carrossel
	var kx := 30.0
	var kz := -28.0
	cilindro(kx, 0.06, kz, 9.0, 0.8, Color("fff0f5"), "fosco", 20)
	for k in 10:
		var a := TAU * k / 10.0
		cilindro(kx + cos(a) * 7.8, 0.8, kz + sin(a) * 7.8, 0.18, 4.6, Color("ffd23f"), "dourado", 6)
		caixa(kx + cos(a) * 6.0, 1.6, kz + sin(a) * 6.0, Vector3(0.6, 1.0, 1.6), [Color("ffffff"), Color("ff4fa3"), Color("37e6ff")][k % 3], "fosco", -a, false)
	cilindro(kx, 0.8, kz, 1.2, 4.6, Color("5b2a6e"), "fosco", 12)
	cone(kx, 5.4, kz, 9.6, 3.6, Color("ff4fa3"), "fosco", 20)
	# montanha-russa: trilho em anel sobre pilares
	for k in 28:
		var a := TAU * k / 28.0
		var a2 := TAU * (k + 1) / 28.0
		var alt := 5.0 + 4.0 * sin(a * 2.0)
		var alt2 := 5.0 + 4.0 * sin(a2 * 2.0)
		var p0 := W(cos(a) * 52.0, alt, 18.0 + sin(a) * 26.0)
		var p1 := W(cos(a2) * 52.0, alt2, 18.0 + sin(a2) * 26.0)
		var dv := (p1 - p0)
		caixa_b((p0 + p1) * 0.5, Vector3(2.2, 0.35, dv.length()), Basis.looking_at(dv.normalized(), Vector3.UP), Color("37e6ff"), "metal")
		if k % 2 == 0:
			cilindro_b(Vector3(p0.x, piso, p0.z), 0.3, alt, Color("5b2a6e"), "metal", 8)
	# barracas
	for k in 4:
		var bx := -54.0 + k * 12.0
		caixa(bx, 1.3, 30.0, Vector3(5.0, 2.6, 4.0), Color("fff0f5"), "fosco")
		telhado(bx, 2.6, 30.0, 5.6, 4.6, 1.4, [Color("ff4fa3"), Color("37e6ff"), Color("8ae65c"), Color("ffd23f")][k], "fosco")
	loot(kx, kz)
	loot(rx, rz + 5.0)
	loot(-40.0, 26.0)
	loot(20.0, 18.0)

func _omega() -> void:
	laje(0, 0, meia.x * 2.0 - 10.0, meia.y * 2.0 - 10.0, Color("5d6170"))
	predio("lab_omega", "Laboratório Ômega A", -24.0, -22.0, 0.0)
	predio("lab_omega", "Laboratório Ômega B", 26.0, 18.0, PI)
	# cúpula do reator
	var dx := 26.0
	var dz := -24.0
	cilindro(dx, 0.06, dz, 11.0, 4.0, Color("2b2540"), "metal", 20)
	for k in 5:
		var a0 := PI * 0.5 * k / 5.0
		var a1 := PI * 0.5 * (k + 1) / 5.0
		var r0 := cos(a0) * 10.6
		var r1 := cos(a1) * 10.6
		cilindro(dx, 4.0 + sin(a0) * 10.6, dz, (r0 + r1) * 0.5, (sin(a1) - sin(a0)) * 10.6, Color("d9dee8") if k % 2 == 0 else Color("b9a6ff"), "metal", 20, Basis(), k == 4)
	caixa(dx, 2.0, dz + 11.1, Vector3(4.0, 3.6, 0.3), Color("9b4dff"), "neon", 0.0, false)
	# antenas em treliça
	for s in [-1.0, 1.0]:
		var ax: float = -40.0 * s
		var az: float = 30.0 * s
		for c in 4:
			var a := TAU * c / 4.0 + PI * 0.25
			caixa(ax + cos(a) * 1.2, 11.0, az + sin(a) * 1.2, Vector3(0.18, 22.0, 0.18), Color("c9ced6"), "metal")
		for k in 6:
			caixa(ax, 2.0 + k * 3.6, az, Vector3(2.4, 0.12, 2.4), Color("c9ced6"), "metal", 0.0, false)
		caixa(ax, 22.4, az, Vector3(0.4, 0.4, 0.4), Color("ff3b3b"), "luz", 0.0, false)
	# heliponto e cerca com portão na frente
	cilindro(-26.0, 0.06, 26.0, 9.0, 0.3, Color("3a3d44"), "fosco", 20)
	caixa(-28.2, 0.38, 26.0, Vector3(0.8, 0.04, 6.0), Color("f2f2f2"), "fosco", 0.0, false)
	caixa(-23.8, 0.38, 26.0, Vector3(0.8, 0.04, 6.0), Color("f2f2f2"), "fosco", 0.0, false)
	caixa(-26.0, 0.38, 26.0, Vector3(4.4, 0.04, 0.8), Color("f2f2f2"), "fosco", 0.0, false)
	var hx := meia.x - 3.0
	var hz := meia.y - 3.0
	cerca(-hx, -hz, hx, -hz, Color("8d939b"), 2.6)
	cerca(-hx, -hz, -hx, hz, Color("8d939b"), 2.6)
	cerca(hx, -hz, hx, hz, Color("8d939b"), 2.6)
	cerca(-hx, hz, -8.0, hz, Color("8d939b"), 2.6)
	cerca(8.0, hz, hx, hz, Color("8d939b"), 2.6)
	loot(dx, dz + 14.0)
	loot(-26.0, 26.0, 0.6)
	loot(40.0, -30.0)

func _fazenda() -> void:
	predio("residencial", "Casa da Fazenda Esmeralda", -48.0, -36.0, 0.0)
	# celeiro (marco) com portão aberto
	var bx := 10.0
	var bz := -34.0
	var vermelho := Color("b8322a")
	caixa(bx, 5.0, bz - 9.0, Vector3(26.0, 10.0, 0.5), vermelho, "madeira")
	for s in [-1.0, 1.0]:
		caixa(bx + s * 13.0, 5.0, bz, Vector3(0.5, 10.0, 18.0), vermelho, "madeira")
		caixa(bx + s * 8.5, 5.0, bz + 9.0, Vector3(9.0, 10.0, 0.5), vermelho, "madeira")
	caixa(bx, 8.0, bz + 9.0, Vector3(8.0, 4.0, 0.5), vermelho, "madeira")
	telhado(bx, 10.0, bz, 27.0, 19.0, 5.0, Color("3a3d44"), "telha")
	laje(bx, bz, 25.0, 17.0, Color("a87a4d"), 0.1, "madeira")
	laje(bx, bz, 25.0, 6.0, Color("a87a4d"), 5.0, "madeira")
	for s in [-1.0, 1.0]:
		caixa(bx + s * 4.0, 5.0, bz + 9.3, Vector3(0.25, 4.0, 0.1), Color("f2f2f2"), "madeira", 0.0, false)
	for k in 2:
		cilindro(36.0 + k * 9.0, 0.0, -40.0, 3.6, 15.0, Color("cfd6c9"), "metal", 16)
		cone(36.0 + k * 9.0, 15.0, -40.0, 3.8, 2.8, Color("3fae5a"), "metal", 16)
	# plantação em canteiros e cerca
	for k in 9:
		caixa(-10.0 + 0.0, 0.35, 6.0 + k * 4.6, Vector3(110.0, 0.7, 1.6), Color("3fae5a") if k % 3 else Color("8ae65c"), "folhagem", 0.0, false)
	var fx0 := -68.0
	var fx1 := 48.0
	cerca(fx0, 2.0, fx1, 2.0)
	cerca(fx0, 2.0, fx0, 48.0)
	cerca(fx1, 2.0, fx1, 48.0)
	cerca(fx0, 48.0, -15.0, 48.0)
	cerca(-5.0, 48.0, fx1, 48.0)
	# trator e fardos de feno
	caixa(-20.0, 1.3, -14.0, Vector3(3.6, 1.6, 2.0), Color("3fae5a"), "metal")
	caixa(-21.0, 2.6, -14.0, Vector3(1.6, 1.4, 1.8), Color("9fd6ff"), "vidro", 0.0, false)
	for s in [-1.0, 1.0]:
		cilindro(-21.2, 1.0, -14.0 + s * 1.2, 1.0, 0.5, Color("2f2f36"), "fosco", 12, Basis(Vector3.RIGHT, PI * 0.5 * s))
		cilindro(-18.4, 0.6, -14.0 + s * 1.1, 0.6, 0.4, Color("2f2f36"), "fosco", 10, Basis(Vector3.RIGHT, PI * 0.5 * s))
	for k in 5:
		cilindro(-2.0 + k * 2.6, 0.75, -14.0 + (k % 2) * 2.0, 0.75, 1.5, Color("e3c26b"), "fosco", 12, Basis(Vector3.RIGHT, PI * 0.5))
	loot(bx, bz, 0.4)
	loot(bx, bz, 5.3)
	loot(-20.0, -10.0)
	loot(40.0, -32.0)

func _arena() -> void:
	predio("vestiario_arena", "Vestiário da Crow Arena", 0.0, -58.0, 0.0)
	var cz := 10.0
	laje(0, cz, 96.0, 66.0, Color("3c9a4a"), 0.1)
	for s in [-1.0, 1.0]:
		caixa(s * 46.0, 0.14, cz, Vector3(0.3, 0.02, 64.0), Color("f2f2f2"), "fosco", 0.0, false)
		caixa(0, 0.14, cz + s * 31.0, Vector3(92.0, 0.02, 0.3), Color("f2f2f2"), "fosco", 0.0, false)
		caixa(s * 44.0, 1.2, cz, Vector3(0.2, 2.4, 7.3), Color("f2f2f2"), "metal", 0.0, false)
	caixa(0, 0.14, cz, Vector3(0.3, 0.02, 64.0), Color("f2f2f2"), "fosco", 0.0, false)
	# arquibancadas em anel (4 degraus) com 2 entradas
	var segs := 36
	for k in segs:
		if k == 9 or k == 27:
			continue
		var a := TAU * (k + 0.5) / segs
		for t in 4:
			var ra := 58.0 + t * 2.6
			var rb := 42.0 + t * 2.6
			var p := Vector2(cos(a) * ra, sin(a) * rb + cz)
			var comp := TAU * maxf(ra, rb) / segs * 0.86 + 0.6
			var giro_l := -a + PI * 0.5
			var alt := 1.0 + t * 1.25
			caixa(p.x, alt * 0.5, p.y, Vector3(comp, alt, 2.7), Color("f5c400") if (k + t) % 2 else Color("26203a"), "fosco", giro_l)
		var pm := Vector2(cos(a) * 68.4, sin(a) * 52.4 + cz)
		caixa(pm.x, 3.8, pm.y, Vector3(TAU * 68.0 / segs + 0.6, 7.6, 0.6), Color("26203a"), "fosco", -a + PI * 0.5)
	# torres de iluminação
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var tx: float = sx * 76.0
			var tzz: float = cz + sz * 56.0
			caixa(tx, 11.0, tzz, Vector3(1.0, 22.0, 1.0), Color("8d939b"), "metal")
			caixa(tx, 22.5, tzz, Vector3(5.0, 3.0, 0.6), Color("26203a"), "metal", atan2(-tx, -(tzz - cz)))
			caixa(tx, 22.5, tzz, Vector3(4.4, 2.4, 0.7), Color("fffbe0"), "luz", atan2(-tx, -(tzz - cz)), false)
	loot(0, cz)
	loot(-30.0, cz + 10.0)
	loot(30.0, cz - 10.0)
	loot(0, -42.0)

# ------------------------------------------------------------ relevo, vegetação, gravação
func _aplainar() -> void:
	var mudados := 0
	for lf in lotes_feitos:
		var ret: Rect2 = lf[0]
		var y: float = lf[1]
		var fora := ret.grow(RAMPA)
		for iz in range(maxi(int((fora.position.y + 1500.0) / L.CELL), 0), mini(int((fora.end.y + 1500.0) / L.CELL) + 2, n)):
			for ix in range(maxi(int((fora.position.x + 1500.0) / L.CELL), 0), mini(int((fora.end.x + 1500.0) / L.CELL) + 2, n)):
				var p := Vector2(-1500.0 + ix * L.CELL, -1500.0 + iz * L.CELL)
				var q := Vector2(clampf(p.x, ret.position.x, ret.end.x), clampf(p.y, ret.position.y, ret.end.y))
				var dist := p.distance_to(q)
				if dist > RAMPA:
					continue
				var k := iz * n + ix
				if _perto_estrada(ix, iz):
					continue
				var w := 1.0 - smoothstep(0.0, RAMPA, dist)
				# rampa só desce até o lote o que estiver perto; o leito de rio não muda
				var novo := lerpf(h0[k], y - 0.02, w)
				if absf(novo - h[k]) > 0.005:
					h[k] = novo
					mudados += 1
	print("RELEVO dos lotes: %d vértices" % mudados)

func _perto_estrada(ix: int, iz: int) -> bool:
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var jx := clampi(ix + dx, 0, n - 1)
			var jz := clampi(iz + dz, 0, n - 1)
			if estrada[jz * n + jx] > 10:
				return true
	return false

func _altura(hh: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + 1500.0) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + 1500.0) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(hh[iz * n + ix], hh[iz * n + ix + 1], tx), lerpf(hh[(iz + 1) * n + ix], hh[(iz + 1) * n + ix + 1], tx), tz)

func _no_lote(p: Vector2, folga: float) -> bool:
	for lf in lotes_feitos:
		if (lf[0] as Rect2).grow(folga).has_point(p):
			return true
	return false

func _vegetacao() -> void:
	var tiradas := 0
	var assentadas := 0
	for fonte in [veg, d.decor]:
		for esp in fonte:
			var a: PackedFloat32Array = fonte[esp]
			var out := PackedFloat32Array()
			for i in range(0, a.size(), 6):
				var p := Vector2(a[i], a[i + 2])
				if _no_lote(p, 3.0):
					tiradas += 1
					continue
				var dy := _altura(h, p.x, p.y) - _altura(h0, p.x, p.y)
				if absf(dy) > 0.01:
					a[i + 1] += dy
					assentadas += 1
				out.append_array(a.slice(i, i + 6))
			fonte[esp] = out
	# loot externo antigo que caiu na rampa
	var lp: PackedVector3Array = d.loot
	for i in lp.size():
		var dy := _altura(h, lp[i].x, lp[i].z) - _altura(h0, lp[i].x, lp[i].z)
		if absf(dy) > 0.01 and absf(lp[i].y - _altura(h0, lp[i].x, lp[i].z)) < 1.5:
			lp[i].y += dy
	d.loot = lp
	print("VEGETAÇÃO tirada dos lotes=%d reassentada=%d" % [tiradas, assentadas])

## Soma num ladrilho só se ele já faz parte do mapa: na pasta há arquivos do mapa antigo de
## 4 km (outra origem), e somar neles punha casas no céu.
func _gravar_ladrilhos() -> void:
	var tris := 0
	for t: Vector2i in _near:
		var caminho := DIR + "construcoes/n_%02d_%02d.res" % [t.x, t.y]
		var m: ArrayMesh = load(caminho) if t in d.tiles and FileAccess.file_exists(caminho) else ArrayMesh.new()
		for mat in _near[t]:
			var st: SurfaceTool = _near[t][mat]
			st.index()
			var arr := st.commit_to_arrays()
			tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_name(m.get_surface_count() - 1, mat)
		if ResourceSaver.save(m, caminho, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("não gravou " + caminho)   # não registra: o arquivo do disco pode ser o antigo
			continue
		if not t in d.tiles:
			d.tiles.append(t)
	for t: Vector2i in _far:
		var caminho := DIR + "construcoes/f_%02d_%02d.res" % [t.x, t.y]
		var m: ArrayMesh = load(caminho) if t in d.far and FileAccess.file_exists(caminho) else ArrayMesh.new()
		var st: SurfaceTool = _far[t]
		st.index()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		m.surface_set_name(m.get_surface_count() - 1, "fosco")
		if ResourceSaver.save(m, caminho, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("não gravou " + caminho)   # não registra: o arquivo do disco pode ser o antigo
			continue
		if not t in d.far:
			d.far.append(t)
	print("LADRILHOS perto=%d longe=%d triângulos novos=%d" % [_near.size(), _far.size(), tris])

func _salvar() -> void:
	var f := FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE)
	f.store_var(d)
	f.close()
	f = FileAccess.open(DIR + "vegetacao.dat", FileAccess.WRITE)
	f.store_var(veg)
	f.close()
	f = FileAccess.open(DIR + "alturas.bin", FileAccess.WRITE)
	f.store_32(n)
	f.store_buffer(h.to_byte_array())
	f.close()

func _vertice(p: Vector2) -> int:
	var ix := clampi(roundi((p.x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((p.y + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	return iz * n + ix
