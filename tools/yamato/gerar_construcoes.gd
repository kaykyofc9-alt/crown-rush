extends RefCounted
## Monta os 11 pontos de interesse do Yamatō com o kit de construções (scripts/yamato/kit)
## e peças extras feitas aqui (muralhas, termas, arrozais, ruas, sacos de areia, estátua...).
## Junta tudo em ladrilhos de 125 m: construcoes/n_X_Z.res (perto) e f_X_Z.res (longe),
## e salva colisões, loot e árvores decorativas em construcoes.dat.
const L := preload("res://scripts/yamato/yamato_layout.gd")
const Arq := preload("res://scripts/yamato/kit/arquitetura_japonesa.gd")
const Pre := preload("res://scripts/yamato/kit/predios_modernos.gd")
const MK := preload("res://scripts/yamato/kit/materiais_kit.gd")
const BK := preload("res://scripts/yamato/kit/bairro_kit.gd")
const TILE := 125.0
const TILES := int(L.MAP_SIZE / TILE)

var n := L.GRID + 1
var h := PackedFloat32Array()
var river := PackedFloat32Array()
var rng := RandomNumberGenerator.new()
var _kit_cache := {}
var _near := {}      # Vector2i -> {mat: SurfaceTool}
var _far := {}       # Vector2i -> SurfaceTool
var _cols := {}      # Vector2i -> PackedFloat32Array (12 xform + 3 tamanho)
var _vidros := {}    # Vector2i -> PackedFloat32Array (12 xform + 2 tamanho) por vidraça
var loot := PackedVector3Array()
var carros := PackedFloat32Array()   # x, y, z, giro, r, g, b por carro
var decor := {}      # especie -> PackedFloat32Array (mesmo formato do vegetacao.dat)
var pegadas: Array[Rect2] = []   # áreas ocupadas (evita sobreposição de casas soltas)
var stats := {}
var bairro_info := {}   # tipo -> [[posição, giro], ...] (para os testes do Bairro Hanami)

func gerar(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir + "construcoes"))
	var f := FileAccess.open(dir + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	river = FileAccess.get_file_as_bytes(dir + "rio_nivel.bin").to_float32_array()
	rng.seed = 77
	var extra: Dictionary = FileAccess.open(dir + "estradas.dat", FileAccess.READ).get_var()
	_castelo(); _kyoto(); _kamakura(); _templo_zen(); _porto(); _onsen(); _fazenda()
	_base(); _fabrica(); _santuario(); _fuji(); _lago()
	load("res://tools/yamato/gerar_bairro.gd").new().gerar(self)
	_vilas_biomas()
	_pontes(extra.pontes)
	_casas_soltas(extra.estradas)
	_salvar(dir)
	for k in stats:
		print("    %s: %d" % [k, stats[k]])
	print("    loot: %d  ladrilhos: %d" % [loot.size(), _near.size()])

# ============================================================ utilidades
func altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(h[iz * n + ix], h[iz * n + ix + 1], tx), lerpf(h[(iz + 1) * n + ix], h[(iz + 1) * n + ix + 1], tx), tz)

func c_of(id: String) -> Vector2:
	return L.px(L.POIS[id].px)

func _tile(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int((p.x + L.MAP_SIZE * 0.5) / TILE), 0, TILES - 1), clampi(int((p.z + L.MAP_SIZE * 0.5) / TILE), 0, TILES - 1))

func _st_near(t: Vector2i, mat: String) -> SurfaceTool:
	if not _near.has(t):
		_near[t] = {}
	if not _near[t].has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_near[t][mat] = st
	return _near[t][mat]

func _st_far(t: Vector2i) -> SurfaceTool:
	if not _far.has(t):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_far[t] = st
	return _far[t]

func _col(xf: Transform3D, size: Vector3) -> void:
	var t := _tile(xf.origin)
	if not _cols.has(t):
		_cols[t] = PackedFloat32Array()
	var b := xf.basis
	_cols[t].append_array([b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, xf.origin.x, xf.origin.y, xf.origin.z, size.x, size.y, size.z])

func _kit(tipo: String, v: int) -> Dictionary:
	var key := "%s_%d" % [tipo, v]
	if not _kit_cache.has(key):
		var d: Dictionary
		if tipo in BK.tipos_bairro():
			d = BK.construir_bairro(tipo, v, 7 + v)
		else:
			var lib = Arq if tipo in Arq.tipos() else Pre
			d = lib.construir(tipo, v, 7 + v)
		if not d.is_empty():
			d.malha = _sem_indice(d.malha)
			d.longe = _sem_indice(d.longe)
		_kit_cache[key] = d
	return _kit_cache[key]

## Copia a malha sem índices: misturar superfícies indexadas com vértices soltos no mesmo
## SurfaceTool descarta triângulos. Tudo entra sem índice e é indexado no fim.
func _sem_indice(m: ArrayMesh) -> ArrayMesh:
	if m == null:
		return null
	var out := ArrayMesh.new()
	for s in m.get_surface_count():
		var st := SurfaceTool.new()
		st.create_from(m, s)
		st.deindex()
		st.commit(out)
		out.surface_set_name(out.get_surface_count() - 1, m.surface_get_name(s))
	return out

## Coloca uma peça do kit. pos.y < -500 = apoia no chão (maior altura sob a planta).
## Devolve a altura usada. "base" cria um embasamento de pedra até o chão.
func peca(tipo: String, v: int, pos: Vector3, giro_graus: float, escala := 1.0, base := true) -> float:
	var d := _kit(tipo, v)
	if d.is_empty():
		push_error("peça inexistente " + tipo)
		return 0.0
	var ang := deg_to_rad(giro_graus)
	var basis := Basis(Vector3.UP, ang).scaled(Vector3.ONE * escala)
	var y := pos.y
	var w: float = d.W * escala * 0.5
	var dd: float = d.D * escala * 0.5
	var minimo := 1e9
	if y < -500.0:
		y = -1e9
		for o in [Vector2(0, 0), Vector2(w, dd), Vector2(-w, dd), Vector2(w, -dd), Vector2(-w, -dd)]:
			var r = o.rotated(-ang)
			var hh := altura(pos.x + r.x, pos.z + r.y)
			y = maxf(y, hh)
			minimo = minf(minimo, hh)
	var xf := Transform3D(basis, Vector3(pos.x, y, pos.z))
	var t := _tile(xf.origin)
	var malha: ArrayMesh = d.malha
	for s in malha.get_surface_count():
		_st_near(t, malha.surface_get_name(s)).append_from(malha, s, xf)
	var longe: ArrayMesh = d.longe
	if tipo in ["predio_hikari", "loja_hikari"]:
		# O kit Hikari já fornece janelas, toldos e caixa d'água simplificados.
		# Fundir todas as cores no mesmo lote opaco, inclusive os letreiros.
		for s in longe.get_surface_count():
			_st_far(t).append_from(longe, s, xf)
	elif tipo in Pre.tipos():
		# Versão distante dos prédios do kit: bloco na cor média da fachada (o "longe" do kit
		# só tem a estrutura). Peças finas (torres, cercas, tubos) somem de longe.
		if not tipo in ["guindaste_porto", "torre_transmissao", "torre_pico", "parabolica", "cerca_arame", "tubulacao", "pier"]:
			var aabb := malha.get_aabb()
			var corpo := xf * aabb.get_center()
			_caixa_longe(t, corpo, aabb.size * escala, ang, _cor_media(malha))
	elif longe:
		for s in longe.get_surface_count():
			_st_far(t).append_from(longe, s, xf)
	# vidraças das janelas (painéis no plano XY de cada transformação): NÃO entram na malha do
	# ladrilho. O jogo monta cada uma como vidro de verdade (colisão própria, quebra com tiro,
	# golpe ou ao atravessar): scripts/destruicao/vidracas.gd
	if not d.vidros.is_empty():
		if not _vidros.has(t):
			_vidros[t] = PackedFloat32Array()
		var lv: PackedFloat32Array = _vidros[t]
		for vd in d.vidros:
			if not (vd is Array) or vd.size() < 2 or not (vd[1] is Vector2):
				continue
			var vt: Transform3D = xf * (vd[0] as Transform3D)
			var tam: Vector2 = (vd[1] as Vector2) * escala
			var bs := vt.basis.orthonormalized()
			lv.append_array([bs.x.x, bs.x.y, bs.x.z, bs.y.x, bs.y.y, bs.y.z, bs.z.x, bs.z.y, bs.z.z,
				vt.origin.x, vt.origin.y, vt.origin.z, tam.x, tam.y])
		_vidros[t] = lv
	for c in d.colisoes:
		var cx: Transform3D = xf * c[0]
		var forma: Shape3D = c[1]
		var tam: Vector3 = forma.size if forma is BoxShape3D else forma.get_debug_mesh().get_aabb().size
		_col(Transform3D(cx.basis.orthonormalized(), cx.origin), tam * escala)
	for p in d.loot:
		loot.append(xf * p)
	if base and y - minimo > 0.25 and minimo < 1e8:
		var alto := y - minimo + 0.6
		caixa(Vector3(pos.x, y - alto * 0.5 + 0.02, pos.z), Vector3(d.W * escala * 0.92, alto, d.D * escala * 0.92), ang,
			MK.C.pedra_escura, "fosco", false)
	pegadas.append(Rect2(pos.x - maxf(w, dd), pos.z - maxf(w, dd), maxf(w, dd) * 2.0, maxf(w, dd) * 2.0))
	stats[tipo] = stats.get(tipo, 0) + 1
	return y

var _cores_cache := {}
func _cor_media(m: ArrayMesh) -> Color:
	if _cores_cache.has(m):
		return _cores_cache[m]
	var soma := Color(0, 0, 0)
	var conta := 0
	for s in m.get_surface_count():
		if m.surface_get_name(s) in ["vidro", "neon", "luz"]:
			continue
		var cs = m.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
		if cs == null:
			continue
		for i in range(0, cs.size(), 7):
			soma += cs[i]
			conta += 1
	var c := Color(soma.r / maxi(conta, 1), soma.g / maxi(conta, 1), soma.b / maxi(conta, 1))
	_cores_cache[m] = c
	return c

func _caixa_longe(t: Vector2i, c: Vector3, s: Vector3, giro: float, cor: Color) -> void:
	var b := Basis(Vector3.UP, giro)
	var e := [b.x * s.x * 0.5, b.y * s.y * 0.5, b.z * s.z * 0.5]
	for i in 3:
		var u: Vector3 = e[(i + 1) % 3]
		var v: Vector3 = e[(i + 2) % 3]
		for sg in [1.0, -1.0]:
			var q: Vector3 = c + e[i] * sg
			var pts := [q - u - v, q + u - v, q + u + v, q - u + v] if sg < 0 else [q - u - v, q - u + v, q + u + v, q + u - v]
			_face(_st_far(t), pts, e[i].normalized() * sg, cor)

## Ângulo (graus) para a frente (+Z da peça) olhar de "de" para "para".
func olhar(de: Vector2, para: Vector2) -> float:
	var d := para - de
	return rad_to_deg(atan2(d.x, d.y))

# ------------------------------------------------------------ geometria extra
func _face(st: SurfaceTool, p: Array, nrm: Vector3, cor: Color) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm)
		st.set_color(cor)
		st.add_vertex(p[k])

func caixa(c: Vector3, s: Vector3, giro: float, cor: Color, mat := "fosco", solido := true, longe := true) -> void:
	var b := Basis(Vector3.UP, giro)
	var t := _tile(c)
	var st := _st_near(t, mat)
	var e := [b.x * s.x * 0.5, b.y * s.y * 0.5, b.z * s.z * 0.5]
	for i in 3:
		var u: Vector3 = e[(i + 1) % 3]
		var v: Vector3 = e[(i + 2) % 3]
		for sg in [1.0, -1.0]:
			var q: Vector3 = c + e[i] * sg
			var nrm: Vector3 = e[i].normalized() * sg
			var pts := [q - u - v, q + u - v, q + u + v, q - u + v] if sg < 0 else [q - u - v, q - u + v, q + u + v, q + u - v]
			_face(st, pts, nrm, cor.darkened(0.12) if nrm.y < -0.5 else cor)
			if longe and s.length() > 3.0:
				_face(_st_far(t), pts, nrm, cor)
	if solido:
		_col(Transform3D(b, c), s)

## Elipsoide (estátuas, pedras do onsen). Sem colisão própria.
func elipsoide(c: Vector3, r: Vector3, cor: Color, mat := "fosco", gomos := 12) -> void:
	var sm := SphereMesh.new()
	sm.radial_segments = gomos
	sm.rings = gomos / 2
	var a := sm.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var st := _st_near(_tile(c), mat)
	for i in ix:
		st.set_normal((ns[i] / r).normalized())
		st.set_color(cor)
		st.add_vertex(c + vs[i] * 2.0 * r)

## Cilindro vertical (postes, tanques de água, lanternas).
func cilindro(c: Vector3, raio: float, alto: float, cor: Color, mat := "fosco", lados := 10, solido := false) -> void:
	var st := _st_near(_tile(c), mat)
	for i in lados:
		var a0 := TAU * i / lados
		var a1 := TAU * (i + 1) / lados
		var n0 := Vector3(cos(a0), 0, sin(a0))
		var n1 := Vector3(cos(a1), 0, sin(a1))
		var p := [c + n0 * raio, c + n0 * raio + Vector3(0, alto, 0), c + n1 * raio + Vector3(0, alto, 0), c + n1 * raio]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n0 if k in [0, 1] else n1)
			st.set_color(cor)
			st.add_vertex(p[k])
		for k in [[c + Vector3(0, alto, 0), p[2], p[1]]]:
			for q in k:
				st.set_normal(Vector3.UP)
				st.set_color(cor.lightened(0.05))
				st.add_vertex(q)
	if solido:
		_col(Transform3D(Basis(), c + Vector3(0, alto * 0.5, 0)), Vector3(raio * 1.6, alto, raio * 1.6))

## Cerca de arame em círculo (peças de 4 m), com abertura na direção "abre".
func cerca_anel(c: Vector2, r: float, abre: Vector2, limite: float) -> void:
	var pecas := int(r * TAU / 4.0)
	for k in pecas:
		var a := TAU * (k + 0.5) / pecas
		var d := Vector2(cos(a), sin(a))
		if d.dot(abre) > limite:
			continue
		var p := c + d * r
		peca("cerca_arame", 0, Vector3(p.x, -1000, p.y), rad_to_deg(-a) - 90.0, 1.0, false)

func arvore_decor(especie: String, x: float, z: float, esc := 1.0) -> void:
	if not decor.has(especie):
		decor[especie] = PackedFloat32Array()
	decor[especie].append_array([x, altura(x, z) - 0.1, z, rng.randf() * TAU, esc * rng.randf_range(0.9, 1.15), rng.randf()])

func poste(x: float, z: float) -> void:
	var y := altura(x, z)
	cilindro(Vector3(x, y, z), 0.09, 5.2, Color("3c4150"), "metal", 6)
	caixa(Vector3(x, y + 5.25, z), Vector3(0.9, 0.18, 0.3), 0.0, Color("3c4150"), "metal", false, false)
	caixa(Vector3(x + 0.3, y + 5.1, z), Vector3(0.35, 0.12, 0.25), 0.0, Color("ffe7b0"), "luz", false, false)

## Carros não entram nos ladrilhos: são objetos separados (a picareta destrói).
## Aqui só registra posição, giro e cor; o jogo monta (scripts/world/carros.gd).
func carro(x: float, z: float, giro: float, cor: Color) -> void:
	carros.append_array([x, altura(x, z), z, giro, cor.r, cor.g, cor.b])
	stats["carro"] = stats.get("carro", 0) + 1

func lanterna_pedra(x: float, z: float) -> void:
	peca("lanterna_pedra", 0, Vector3(x, -1000, z), rng.randf() * 360.0, 1.0, false)

## Muro com telhadinho (muralha do castelo, muros de templo).
func muro(a: Vector2, b: Vector2, alto: float, grosso: float, cor: Color, topo: Color) -> void:
	var dist := a.distance_to(b)
	var giro := atan2(b.x - a.x, b.y - a.y) + PI * 0.5
	var passos := maxi(int(dist / 6.0), 1)
	for i in passos:
		var p := a.lerp(b, (i + 0.5) / passos)
		var y := altura(p.x, p.y)
		var comp := dist / passos + 0.05
		caixa(Vector3(p.x, y + alto * 0.5 - 0.6, p.y), Vector3(comp, alto + 1.2, grosso), giro, cor)
		caixa(Vector3(p.x, y + alto + 0.12, p.y), Vector3(comp + 0.3, 0.3, grosso + 0.6), giro, topo, "telha", false)

# ============================================================ pontos de interesse
func _castelo() -> void:
	var c := c_of("himeji")
	var y := peca("castelo_sakura", 0, Vector3(c.x, -1000, c.y), 0.0)
	# muralha de pedra com portões ao sul e ao norte
	var r := 78.0
	var pedra := Color("b9b3a6")
	var topo := MK.C.telha_azulada
	var cantos := [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)]
	for i in 4:
		var a: Vector2 = c + cantos[i]
		var b: Vector2 = c + cantos[(i + 1) % 4]
		if i == 0 or i == 2:
			# lado com portão: deixa um vão de 14 m no meio
			var m := a.lerp(b, 0.5)
			var dirv := (b - a).normalized()
			muro(a, m - dirv * 7.0, 4.5, 2.2, pedra, topo)
			muro(m + dirv * 7.0, b, 4.5, 2.2, pedra, topo)
			peca("portao_castelo", 0, Vector3(m.x, -1000, m.y), 0.0 if i == 2 else 180.0)
		else:
			muro(a, b, 4.5, 2.2, pedra, topo)
		# torre de canto (pagode pequeno)
		peca("pagode", 0, Vector3(a.x, -1000, a.y), 45.0 + i * 90.0, 0.7)
	# caminho de lanternas e jardim de cerejeiras
	for k in 6:
		var z := c.y + 30.0 + k * 8.0
		lanterna_pedra(c.x - 6.0, z)
		lanterna_pedra(c.x + 6.0, z)
	for k in 26:
		var a := rng.randf() * TAU
		var d := rng.randf_range(32.0, 70.0)
		var p := c + Vector2(cos(a), sin(a)) * d
		if absf(p.x - c.x) < 9.0 and p.y > c.y:
			continue
		arvore_decor("sakura", p.x, p.y, 1.2)
	for k in 30:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(95.0, 165.0)
		if L.no_bairro(p.x, p.y, 8.0) or (p.y > c.y + 76.0 and p.x > c.x - 45.0 and p.x < c.x + 40.0):
			continue
		arvore_decor("sakura" if k % 3 else "pinheiro", p.x, p.y, 1.1)
	# casas de serviço dentro da muralha
	peca("casa_tradicional", 1, Vector3(c.x - 50, -1000, c.y + 40), 90.0)
	peca("casa_tradicional", 0, Vector3(c.x + 50, -1000, c.y + 40), -90.0)
	peca("templo_lago", 0, Vector3(c.x - 45, -1000, c.y - 45), 45.0)
	peca("celeiro", 0, Vector3(c.x + 48, -1000, c.y - 46), -45.0)

func _kyoto() -> void:
	var c := c_of("kyoto")
	var y0 := altura(c.x, c.y)
	var asf := Color("4d5058")
	var calc := Color("b9b6ae")
	# malha de ruas: 3 avenidas leste-oeste e 3 norte-sul
	var linhas := [-110.0, 0.0, 110.0]
	for k in linhas:
		_rua(c + Vector2(-230, k), c + Vector2(230, k), 12.0, asf, calc)
		_rua(c + Vector2(k, -200), c + Vector2(k, 200), 12.0, asf, calc)
	# quarteirões: prédios voltados para as ruas
	var quadras := [-55.0, 55.0, -165.0, 165.0]
	var idx := 0
	for qx in quadras:
		for qz in [-55.0, 55.0, -160.0, 160.0]:
			if absf(qx) > 160.0 and absf(qz) > 150.0:
				continue
			var centro := c + Vector2(qx, qz)
			# 4 lotes por quadra (2×2), frente para a rua mais próxima
			for lx in [-1, 1]:
				for lz in [-1, 1]:
					var p := centro + Vector2(lx * 21.0, lz * 22.0)
					var frente := Vector2(centro.x + lx * 60.0, p.y) if absf(qx) > absf(qz) else Vector2(p.x, centro.y + lz * 60.0)
					var giro := olhar(p, frente)
					idx += 1
					var tradicional = qx < -100.0
					if tradicional:
						peca("casa_tradicional", idx % 3, Vector3(p.x, -1000, p.y), giro)
					elif idx % 5 == 0:
						peca("loja_hikari", 0, Vector3(p.x, -1000, p.y), giro)
					else:
						peca("predio_hikari", idx % 6, Vector3(p.x, -1000, p.y), giro)
	# postes, carros, árvores de rua
	for k in linhas:
		var x := -220.0
		while x < 220.0:
			poste(c.x + x, c.y + k + 8.0)
			poste(c.x + k + 8.0, c.y + x)
			if rng.randf() < 0.35:
				carro(c.x + x + 3.0, c.y + k + 3.2, PI * 0.5, [Color("d94c4c"), Color("f2f2f2"), Color("3f6fd1"), Color("f2c14e"), Color("2f2f36")][rng.randi() % 5])
			if rng.randf() < 0.3:
				arvore_decor("sakura", c.x + x, c.y + k - 9.5, 0.8)
			x += 22.0
	# praça central com torii e lanternas
	peca("torii", 0, Vector3(c.x, -1000, c.y + 12.0), 0.0, 0.8)
	for k in 4:
		lanterna_pedra(c.x - 8.0 + k * 5.3, c.y - 8.0)

## Pátio de concreto em placas de 20 m (cada placa na altura máxima do relevo embaixo).
func patio(c: Vector2, tam: Vector2, giro: float, cor: Color) -> void:
	var b := Vector2(cos(giro), -sin(giro))
	var f := Vector2(sin(giro), cos(giro))
	var nx := int(ceil(tam.x / 20.0))
	var nz := int(ceil(tam.y / 20.0))
	for i in nx:
		for j in nz:
			var p := c + b * (i - (nx - 1) * 0.5) * 20.0 + f * (j - (nz - 1) * 0.5) * 20.0
			var y := -1e9
			for o in [Vector2(-10, -10), Vector2(10, -10), Vector2(-10, 10), Vector2(10, 10), Vector2.ZERO]:
				var q: Vector2 = p + b * o.x + f * o.y
				y = maxf(y, altura(q.x, q.y))
			var tom := cor.darkened(0.025) if (i + j) % 2 else cor
			caixa(Vector3(p.x, y - 0.55, p.y), Vector3(20.05, 1.2, 20.05), giro, tom, "fosco", false)

func _rua(a: Vector2, b: Vector2, larg: float, asf: Color, calc: Color) -> void:
	var dist := a.distance_to(b)
	var giro := atan2(b.x - a.x, b.y - a.y)
	var passos := maxi(int(dist / 10.0), 1)
	for i in passos:
		var p := a.lerp(b, (i + 0.5) / passos)
		var comp := dist / passos + 0.1
		var lado := Vector2(cos(giro), -sin(giro))
		var frente := Vector2(sin(giro), cos(giro))
		var y := -1e9
		for su in [-0.6, 0.0, 0.6]:
			for sv in [-0.5, 0.0, 0.5]:
				var q: Vector2 = p + lado * su * (larg + 6.0) + frente * sv * comp
				y = maxf(y, altura(q.x, q.y))
		y += 0.08
		caixa(Vector3(p.x, y - 0.5, p.y), Vector3(larg, 1.1, comp), giro, asf, "fosco", false)
		for s in [-1.0, 1.0]:
			var q = p + lado * s * (larg * 0.5 + 1.5)
			caixa(Vector3(q.x, y - 0.35, q.y), Vector3(3.0, 1.1, comp), giro, calc, "fosco", false)
		# faixa central tracejada
		if i % 2 == 0:
			caixa(Vector3(p.x, y + 0.06, p.y), Vector3(0.25, 0.02, comp * 0.5), giro, Color("eeeee6"), "fosco", false, false)

func _kamakura() -> void:
	var c := c_of("kamakura")
	# rua principal em curva com casas dos dois lados
	for k in 9:
		var t := float(k) / 8.0
		var p := c + Vector2(lerpf(-120.0, 120.0, t), sin(t * PI) * 30.0 - 15.0)
		for lado in [-1.0, 1.0]:
			var q := p + Vector2(0, lado * 24.0) + Vector2(rng.randf_range(-3, 3), rng.randf_range(-2, 2))
			peca("casa_tradicional", (k + int(lado > 0)) % 3, Vector3(q.x, -1000, q.y), olhar(q, p))
			lanterna_pedra(q.x + 7.0, q.y - lado * 9.0)
		if k % 2 == 0:
			peca("lanterna_papel", 0, Vector3(p.x + 4.0, -1000, p.y + 9.0), 0.0, 1.0, false)
	# Grande Buda sentado (marco da vila)
	var b := c + Vector2(0, -85.0)
	var y := altura(b.x, b.y)
	caixa(Vector3(b.x, y + 1.0, b.y), Vector3(16, 2.6, 16), 0.0, Color("a59f92"))
	var bronze := Color("6f8f7d")
	elipsoide(Vector3(b.x, y + 4.0, b.y), Vector3(6.2, 2.2, 5.0), bronze, "metal", 16)  # pernas cruzadas
	elipsoide(Vector3(b.x, y + 8.0, b.y - 0.6), Vector3(4.3, 5.0, 3.4), bronze, "metal", 16)  # tronco
	elipsoide(Vector3(b.x, y + 13.6, b.y - 0.3), Vector3(2.3, 2.6, 2.3), bronze, "metal", 16)  # cabeça
	elipsoide(Vector3(b.x, y + 15.9, b.y - 0.4), Vector3(1.1, 0.9, 1.1), bronze.darkened(0.1), "metal", 12)
	elipsoide(Vector3(b.x, y + 6.0, b.y + 2.6), Vector3(2.0, 0.8, 1.2), bronze.lightened(0.05), "metal", 12)  # mãos
	_col(Transform3D(Basis(), Vector3(b.x, y + 8.0, b.y)), Vector3(10, 14, 8))
	peca("torii", 0, Vector3(b.x, -1000, b.y + 30.0), 0.0)
	for k in 14:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(40.0, 140.0)
		arvore_decor("sakura", p.x, p.y, 1.1)
	for k in 8:
		var p := c + Vector2(rng.randf_range(-130, 130), rng.randf_range(50, 120))
		peca("cerca_bambu", 0, Vector3(p.x, -1000, p.y), rng.randf() * 180.0, 1.0, false)

func _templo_zen() -> void:
	var c := c_of("zen")
	var y := peca("templo_lago", 0, Vector3(c.x, -1000, c.y - 10.0), 200.0, 1.4)
	peca("pagode", 0, Vector3(c.x + 38.0, -1000, c.y - 20.0), 180.0, 1.3)
	peca("santuario", 0, Vector3(c.x - 34.0, -1000, c.y - 26.0), 160.0, 1.4)
	peca("casa_tradicional", 1, Vector3(c.x - 40.0, -1000, c.y + 30.0), 120.0)
	peca("casa_tradicional", 2, Vector3(c.x + 42.0, -1000, c.y + 28.0), -120.0)
	# caminho de torii (túnel vermelho) descendo para a estrada a sudoeste
	var estrada := L.px(Vector2(880, 250))
	var topo := c + Vector2(-6, 26)
	for k in 14:
		var p := topo.lerp(estrada, float(k) / 14.0)
		peca("torii", 1, Vector3(p.x, -1000, p.y), olhar(p, topo), 1.0, false)
	peca("torii", 0, Vector3(estrada.x, -1000, estrada.y), olhar(estrada, topo))
	for k in 8:
		var a := TAU * k / 8.0
		lanterna_pedra(c.x + cos(a) * 24.0, c.y + sin(a) * 24.0)
	for k in 18:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(55.0, 110.0)
		arvore_decor("sakura" if k % 2 else "pinheiro", p.x, p.y, 1.2)
	# muro baixo em volta do pátio
	var r := 58.0
	for i in 4:
		var a := c + Vector2(-r, -r).rotated(i * PI * 0.5)
		var b := c + Vector2(-r, -r).rotated((i + 1) * PI * 0.5)
		if i == 2:
			var m := a.lerp(b, 0.5)
			muro(a, m + (a - m).normalized() * 6.0, 2.2, 0.8, Color("efe8da"), MK.C.telha_escura)
			muro(m + (b - m).normalized() * 6.0, b, 2.2, 0.8, Color("efe8da"), MK.C.telha_escura)
		else:
			muro(a, b, 2.2, 0.8, Color("efe8da"), MK.C.telha_escura)

func _direcao_mar(c: Vector2) -> Vector2:
	var melhor := Vector2.RIGHT
	var mais_baixo := 1e9
	for k in 24:
		var d := Vector2(cos(TAU * k / 24.0), sin(TAU * k / 24.0))
		var s := 0.0
		for r in [120.0, 180.0, 240.0]:
			s += altura(c.x + d.x * r, c.y + d.y * r)
		if s < mais_baixo:
			mais_baixo = s
			melhor = d
	return melhor

func _porto() -> void:
	var c := c_of("aomori")
	var mar := _direcao_mar(c)
	var lado := mar.orthogonal()
	var giro_mar := olhar(Vector2.ZERO, mar)
	patio(c + mar * 20.0, Vector2(200, 160), deg_to_rad(giro_mar), Color("a7a59c"))
	# cais: guindastes de frente para a água, armazéns atrás, contêineres no meio
	var cais := c + mar * 70.0
	for k in [-1.0, 1.0]:
		var p = cais + lado * k * 38.0
		peca("guindaste_porto", 0, Vector3(p.x, -1000, p.y), giro_mar + 90.0)
		var pp = cais + mar * 26.0 + lado * k * 30.0
		peca("pier", 0, Vector3(pp.x, altura(cais.x, cais.y), pp.y), giro_mar, 1.4, false)
		var bb = cais + mar * 48.0 + lado * k * 30.0
		peca("barco", 0, Vector3(bb.x, 0.2, bb.y), giro_mar + 90.0, 1.2, false)
	for k in [-1.0, 0.0, 1.0]:
		var p = c - mar * 45.0 + lado * k * 48.0
		peca("armazem_porto", 0, Vector3(p.x, -1000, p.y), giro_mar)
	# pilhas de contêineres (até 3 de altura): cobertura para combate
	for i in 6:
		for j in 3:
			var p := c + mar * (10.0 + j * 15.0) + lado * (i - 2.5) * 9.0
			var altas := rng.randi_range(1, 3)
			var yb := altura(p.x, p.y)
			for k in altas:
				peca("conteiner", rng.randi() % 5, Vector3(p.x, yb + k * 2.7, p.y), giro_mar + 90.0, 1.0, false)
	peca("galpao_tecnico", 0, Vector3((c - mar * 90.0 + lado * 60.0).x, -1000, (c - mar * 90.0 + lado * 60.0).y), giro_mar)
	peca("torre_transmissao", 0, Vector3((c - lado * 95.0).x, -1000, (c - lado * 95.0).y), 0.0)

func _onsen() -> void:
	var c := c_of("onsen")
	# ryokan (hospedarias) em volta das termas
	var casas := [[Vector2(-45, -40), 0], [Vector2(40, -42), 1], [Vector2(-60, 25), 2], [Vector2(58, 30), 1],
		[Vector2(0, 62), 0], [Vector2(-25, -85), 2], [Vector2(30, -88), 0], [Vector2(90, -10), 2]]
	for cs in casas:
		var p: Vector2 = c + cs[0]
		peca("casa_tradicional", cs[1], Vector3(p.x, -1000, p.y), olhar(p, c))
	# piscinas termais: borda de pedras, água quente, vapor (o vapor é efeito em tempo real)
	for pc in [Vector2(-12, -6), Vector2(16, 8), Vector2(-4, 22)]:
		var p: Vector2 = c + pc
		var y := altura(p.x, p.y)
		var r := rng.randf_range(7.0, 9.5)
		for k in 16:
			var a := TAU * k / 16.0
			elipsoide(Vector3(p.x + cos(a) * r, y + 0.3, p.y + sin(a) * r), Vector3(1.4, 0.8, 1.2) * rng.randf_range(0.8, 1.2), Color("8d8a86"), "fosco", 8)
		elipsoide(Vector3(p.x, y + 0.12, p.y), Vector3(r * 0.95, 0.12, r * 0.95), Color("8fe3e8"), "brilho", 20)
		loot.append(Vector3(p.x + r + 2.0, y, p.y))
	for k in 10:
		var a := TAU * k / 10.0
		peca("lanterna_papel", 0, Vector3(c.x + cos(a) * 32.0, -1000, c.y + sin(a) * 32.0), rad_to_deg(-a), 1.0, false)
	for k in 6:
		var p := c + Vector2(rng.randf_range(-35, 35), rng.randf_range(-35, 35))
		peca("cerca_bambu", 0, Vector3(p.x, -1000, p.y), rng.randf() * 180.0, 1.0, false)
	for k in 16:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(70.0, 140.0)
		arvore_decor("sakura" if k % 3 == 0 else "pinheiro", p.x, p.y)
	peca("torii", 0, Vector3(c.x - 100.0, -1000, c.y + 5.0), -90.0, 0.8)

func _fazenda() -> void:
	var c := c_of("sakura")
	# arrozais: tabuleiros de água rasa com mudas, separados por diques de terra
	var agua := Color("7fc3b8")
	var dique := Color("9b7a52")
	for i in 4:
		for j in 3:
			var p := c + Vector2(-110.0 + i * 34.0, -70.0 + j * 34.0)
			var y := altura(p.x, p.y)
			caixa(Vector3(p.x, y - 0.25, p.y), Vector3(30, 0.6, 30), 0.0, agua, "brilho", false, true)
			for s in [-1.0, 1.0]:
				caixa(Vector3(p.x + s * 15.5, y + 0.05, p.y), Vector3(1.2, 0.5, 31.2), 0.0, dique, "fosco", false, false)
				caixa(Vector3(p.x, y + 0.05, p.y + s * 15.5), Vector3(31.2, 0.5, 1.2), 0.0, dique, "fosco", false, false)
			for r in 6:
				caixa(Vector3(p.x, y + 0.28, p.y - 12.0 + r * 4.8), Vector3(26, 0.35, 0.5), 0.0, Color("7dbb48"), "fosco", false, false)
	peca("celeiro", 0, Vector3(c.x + 60, -1000, c.y - 40), 200.0)
	peca("celeiro", 0, Vector3(c.x + 95, -1000, c.y + 20), 250.0)
	peca("casa_rural", 0, Vector3(c.x + 40, -1000, c.y + 70), 180.0)
	peca("casa_rural", 0, Vector3(c.x - 30, -1000, c.y + 90), 160.0)
	peca("casa_tradicional", 2, Vector3(c.x + 100, -1000, c.y + 85), 220.0)
	for k in 12:
		var p := c + Vector2(rng.randf_range(-140, 140), rng.randf_range(60, 150))
		peca("cerca_bambu", 0, Vector3(p.x, -1000, p.y), rng.randf() * 180.0, 1.0, false)
	for k in 22:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(130.0, 190.0)
		arvore_decor("sakura", p.x, p.y, 1.2)
	# fardos de feno
	for k in 10:
		var p := c + Vector2(rng.randf_range(40, 140), rng.randf_range(-120, -60))
		cilindro(Vector3(p.x, altura(p.x, p.y), p.y), 0.9, 1.3, Color("d9b86a"), "fosco", 10, true)

func _base() -> void:
	var c := c_of("base")
	var mar := _direcao_mar(c)
	var giro := olhar(Vector2.ZERO, mar)
	var lado := mar.orthogonal()
	patio(c, Vector2(180, 180), deg_to_rad(giro), Color("9d9e92"))
	for k in 4:
		var p := c - mar * 20.0 + lado * (k - 1.5) * 26.0
		peca("galpao_tecnico", 0, Vector3(p.x, -1000, p.y), giro + 180.0)
	for k in [-1.0, 1.0]:
		var p = c + mar * 55.0 + lado * k * 70.0
		peca("torre_pico", 0, Vector3(p.x, -1000, p.y), giro)
	var pa := c - mar * 75.0 + lado * 40.0
	peca("parabolica", 0, Vector3(pa.x, -1000, pa.y), giro)
	var pt := c - mar * 80.0 - lado * 45.0
	peca("torre_transmissao", 0, Vector3(pt.x, -1000, pt.y), 0.0)
	# contêineres verdes e bunkers de concreto
	for k in 6:
		var p := c + mar * 18.0 + lado * (k - 2.5) * 14.0
		peca("conteiner", 1, Vector3(p.x, -1000, p.y), giro + (90.0 if k % 2 else 0.0), 1.0, false)
	for k in [-1.0, 1.0]:
		var p = c + mar * 45.0 + lado * k * 25.0
		var y := altura(p.x, p.y)
		caixa(Vector3(p.x, y + 1.3, p.y), Vector3(10, 2.6, 7), deg_to_rad(giro), Color("9a9d92"))
		caixa(Vector3(p.x, y + 2.75, p.y), Vector3(11, 0.4, 8), deg_to_rad(giro), Color("7f8279"), "fosco", false)
	# sacos de areia em meia-lua
	for k in 8:
		var a := TAU * k / 8.0
		var p := c + Vector2(cos(a), sin(a)) * 38.0
		var y := altura(p.x, p.y)
		for s in 3:
			caixa(Vector3(p.x, y + 0.3 + s * 0.45, p.y), Vector3(4.0, 0.45, 1.0), a + PI * 0.5, Color("b8a77a"), "fosco", s == 0)
	# cerca de arame em volta
	cerca_anel(c, 120.0, mar, 0.6)

func _fabrica() -> void:
	var c := c_of("tanaka")
	patio(c + Vector2(0, 5), Vector2(240, 200), 0.0, Color("a3a39d"))
	var gs := [Vector2(-55, -40), Vector2(10, -45), Vector2(-50, 25), Vector2(15, 30)]
	for i in gs.size():
		var p: Vector2 = c + gs[i]
		peca("galpao_usina", 0, Vector3(p.x, -1000, p.y), 0.0 if i < 2 else 180.0)
	for p in [Vector2(70, -30), Vector2(70, 10)]:
		var q: Vector2 = c + p
		peca("chamine_usina", 0, Vector3(q.x, -1000, q.y), 0.0)
	for p in [Vector2(95, 50), Vector2(70, 55), Vector2(95, 80)]:
		var q: Vector2 = c + p
		peca("tanque_usina", 0, Vector3(q.x, -1000, q.y), rng.randf() * 360.0)
	for k in 6:
		var q := c + Vector2(40, -60 + k * 14.0)
		peca("tubulacao", 0, Vector3(q.x, -1000, q.y), 90.0, 1.0, false)
	for k in 8:
		var q := c + Vector2(-100 + (k % 4) * 9.0, 70 + (k / 4) * 15.0)
		peca("conteiner", k % 5, Vector3(q.x, -1000, q.y), 0.0, 1.0, false)
	peca("galpao_tecnico", 0, Vector3(c.x - 100, -1000, c.y - 70), 90.0)
	peca("galpao_tecnico", 0, Vector3(c.x + 110, -1000, c.y - 75), -90.0)
	cerca_anel(c, 150.0, Vector2.LEFT, 0.97)

func _santuario() -> void:
	var c := L.px(L.ISLETS[0][0])
	peca("templo_lago", 0, Vector3(c.x + 20.0, -1000, c.y), -90.0, 1.2)
	peca("pagode", 0, Vector3(c.x + 50.0, -1000, c.y - 40.0), -90.0, 1.1)
	peca("santuario", 0, Vector3(c.x - 10.0, -1000, c.y + 35.0), -60.0, 1.5)
	peca("torii", 0, Vector3(c.x - 45.0, -1000, c.y), -90.0)
	for k in 6:
		lanterna_pedra(c.x - 35.0 + k * 9.0, c.y - 7.0)
		lanterna_pedra(c.x - 35.0 + k * 9.0, c.y + 7.0)
	for k in 14:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(55.0, 150.0)
		if altura(p.x, p.y) > 2.0:
			arvore_decor("sakura" if k % 2 else "pinheiro", p.x, p.y, 1.1)
	# ponte até a ilha principal: procura o vão de água a oeste
	var y := 0.0
	var x0 := c.x - 60.0
	while altura(x0, c.y) > 1.0 and x0 > c.x - 400.0:
		x0 -= 2.0
	var x1 := x0
	while altura(x1, c.y) < 1.5 and x1 > c.x - 500.0:
		x1 -= 2.0
	var meio := (x0 + x1) * 0.5
	var vao := absf(x0 - x1) + 16.0
	y = maxf(altura(x0 + 6.0, c.y), altura(x1 - 6.0, c.y))
	var v := 2 if vao > 24.0 else 1
	var esc = vao / [12.0, 20.0, 30.0][v]
	peca("ponte_arqueada", v, Vector3(meio, y, c.y), 90.0, maxf(esc, 1.0), false)

func _fuji() -> void:
	var f := L.px(L.FUJI_PX)
	# trilha pela encosta sul: torii na base, cabanas em três estações, santuário no topo
	var estacoes := [0.82, 0.6, 0.38, 0.17]
	for i in estacoes.size():
		var r: float = L.FUJI_RADIUS * estacoes[i]
		var ang := PI * 0.5 + sin(i * 1.7) * 0.35
		var p := f + Vector2(cos(ang), sin(ang)) * r
		if i == 0:
			peca("torii", 0, Vector3(p.x, -1000, p.y), olhar(p, f) + 180.0)
		elif i < 3:
			peca("casa_rural", 0, Vector3(p.x, -1000, p.y), olhar(p, f) + 180.0)
			lanterna_pedra(p.x + 7.0, p.y + 5.0)
		else:
			peca("santuario", 0, Vector3(p.x, -1000, p.y), olhar(p, f) + 180.0, 1.4)
			peca("torii", 1, Vector3(p.x, -1000, p.y + 12.0), olhar(p, f) + 180.0)
	var t := f + Vector2(200, 260)
	peca("torre_transmissao", 0, Vector3(t.x, -1000, t.y), 0.0)

func _lago() -> void:
	var ilha := L.px(L.TORII_ISLET_PX)
	# grande torii vermelho na água, de frente para o sul
	peca("torii", 0, Vector3(ilha.x, L.LAKE_LEVEL - 0.8, ilha.y + 24.0), 0.0, 1.5, false)
	peca("santuario", 0, Vector3(ilha.x, -1000, ilha.y), 0.0, 1.2)
	# píer e barquinhos na margem sul
	var c := L.px(L.LAKE_PX)
	var margem := c + Vector2(-60, L.LAKE_RZ * 0.98)
	peca("pier", 0, Vector3(margem.x, L.LAKE_LEVEL + 0.4, margem.y - 8.0), 180.0, 1.0, false)
	peca("casa_tradicional", 0, Vector3(margem.x - 25.0, -1000, margem.y + 24.0), 180.0)
	for k in 10:
		var a := PI * 0.15 + k * 0.28
		var p := c + Vector2(cos(a) * L.LAKE_RX * 1.12, sin(a) * L.LAKE_RZ * 1.18)
		arvore_decor("sakura", p.x, p.y, 1.2)

func _pontes(pontes: Array) -> void:
	for p in pontes:
		var a: Vector3 = p.a
		var b: Vector3 = p.b
		var meio := (a + b) * 0.5
		var comp := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) + 26.0
		var giro := atan2(b.x - a.x, b.z - a.z)
		var y := maxf(altura(a.x, a.z), altura(b.x, b.z)) + 0.1
		var larg: float = p.width + 1.0
		caixa(Vector3(meio.x, y - 0.4, meio.z), Vector3(larg, 0.8, comp), giro, Color("9c9a94"))
		caixa(Vector3(meio.x, y + 0.02, meio.z), Vector3(larg - 1.2, 0.05, comp), giro, Color("4d5058"), "fosco", false, false)
		var lado := Vector3(cos(giro), 0, -sin(giro))
		for s in [-1.0, 1.0]:
			caixa(Vector3(meio.x, y + 0.55, meio.z) + lado * s * (larg * 0.5 - 0.25), Vector3(0.5, 1.1, comp), giro, MK.C.vermelho_jp)
		for k in 3:
			var q := Vector3(a.x, 0, a.z).lerp(Vector3(b.x, 0, b.z), 0.2 + k * 0.3)
			caixa(Vector3(q.x, y - 3.0, q.z), Vector3(larg * 0.6, 5.0, 1.2), giro, Color("8d8a86"), "fosco", false)
		stats["ponte"] = stats.get("ponte", 0) + 1

## Casas e galpões soltos à beira das estradas, longe dos pontos de interesse (loot espalhado).
func _casas_soltas(estradas: Array) -> void:
	var feitas := 0
	for tentativa in 900:
		if feitas >= 60:
			break
		var e: Dictionary = estradas[rng.randi() % estradas.size()]
		var pts: PackedVector3Array = e.pts
		var i := rng.randi_range(2, pts.size() - 3)
		var a := pts[i]
		var dirv := Vector2(pts[i + 1].x - a.x, pts[i + 1].z - a.z).normalized()
		var lado := dirv.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
		var p = Vector2(a.x, a.z) + lado * (e.width * 0.5 + 14.0)
		var ok := true
		for id in L.POIS:
			var poi: Dictionary = L.POIS[id]
			if p.distance_to(L.px(poi.px)) < poi.r + 90.0:
				ok = false
		var hh := altura(p.x, p.y)
		if hh < 3.0 or hh > 120.0:
			ok = false
		for r in pegadas:
			if r.grow(25.0).has_point(p):
				ok = false
		# terreno quase plano sob a casa
		var mx := -1e9
		var mn := 1e9
		for o in [Vector2(6, 6), Vector2(-6, 6), Vector2(6, -6), Vector2(-6, -6)]:
			var q := altura(p.x + o.x, p.y + o.y)
			mx = maxf(mx, q)
			mn = minf(mn, q)
		if mx - mn > 3.0:
			ok = false
		if not ok:
			continue
		var tipo = ["casa_tradicional", "casa_rural", "casa_tradicional", "galpao_tecnico", "celeiro"][feitas % 5]
		peca(tipo, feitas % 3 if tipo == "casa_tradicional" else 0, Vector3(p.x, -1000, p.y), olhar(p, Vector2(a.x, a.z)))
		arvore_decor("sakura", p.x + lado.x * 12.0 + dirv.x * 8.0, p.y + lado.y * 12.0 + dirv.y * 8.0)
		feitas += 1
	stats["casas soltas"] = feitas

# ============================================================ vilas dos biomas
## Casas do kit (interiores, loot e rotas de bot já vêm prontos) em volta de uma praça,
## com enfeites do estilo de cada bioma. Áreas abertas entre as casas para combate.
func _vila_anel(c: Vector2, n_casas: int, raio: float, tipos: Array, giro0 := 0.0) -> void:
	for k in n_casas:
		var a := giro0 + TAU * k / n_casas + rng.randf_range(-0.12, 0.12)
		var q := c + Vector2(cos(a), sin(a)) * (raio + rng.randf_range(-6.0, 6.0))
		var tipo: String = tipos[k % tipos.size()]
		peca(tipo, k % 3 if tipo == "casa_tradicional" else 0, Vector3(q.x, -1000, q.y), olhar(q, c))

func _vilas_biomas() -> void:
	# Vila Geada (neve): cabanas e celeiros em volta de uma fogueira, pinheiros nevados
	var c := c_of("geada")
	_vila_anel(c, 7, 48.0, ["casa_rural", "casa_tradicional", "casa_rural", "celeiro"])
	_vila_anel(c, 10, 88.0, ["casa_tradicional", "casa_rural", "galpao_tecnico"], 0.3)
	var y := altura(c.x, c.y)
	cilindro(Vector3(c.x, y, c.y), 2.2, 0.5, Color("6b6660"), "fosco", 10, true)
	elipsoide(Vector3(c.x, y + 0.8, c.y), Vector3(0.9, 0.9, 0.9), Color("ff9a3c"), "luz", 8)
	for k in 16:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(75.0, 120.0)
		arvore_decor("pinheiro_neve", p.x, p.y, 1.1)
	# Oásis Dourado (deserto): lagoa com palmeiras, casas de barro e barracas do mercado
	c = c_of("oasis")
	y = altura(c.x, c.y)
	cilindro(Vector3(c.x, y - 0.35, c.y), 16.0, 0.5, Color("3fb7c9"), "brilho", 24, false)
	cilindro(Vector3(c.x, y - 0.45, c.y), 17.5, 0.5, Color("e8cf8f"), "fosco", 24, false)
	for k in 10:
		var a := TAU * k / 10.0 + rng.randf() * 0.3
		arvore_decor("palmeira", c.x + cos(a) * 20.0, c.y + sin(a) * 20.0, 1.1)
	_vila_anel(c, 6, 52.0, ["casa_rural", "galpao_tecnico", "casa_rural"], 0.4)
	_vila_anel(c, 8, 85.0, ["casa_rural", "casa_tradicional"], 0.1)
	for k in 6:
		var a := TAU * k / 6.0 + 0.9
		var p := c + Vector2(cos(a), sin(a)) * 34.0
		var hp := altura(p.x, p.y)
		var cor: Color = [Color("d9534f"), Color("f0ad4e"), Color("5bc0de")][k % 3]
		caixa(Vector3(p.x, hp + 1.1, p.y), Vector3(3.0, 2.2, 2.4), a, Color("c9a26b"), "fosco", true)
		caixa(Vector3(p.x, hp + 2.4, p.y), Vector3(3.6, 0.15, 3.0), a, cor, "fosco", false)
	# Palafitas do Brejo: casas sobre estacas ligadas por passarelas
	c = c_of("palafitas")
	var casas: Array[Vector3] = []
	for k in 6:
		var a := TAU * k / 6.0 + 0.2
		var q := c + Vector2(cos(a), sin(a)) * 40.0
		var hq := altura(q.x, q.y) + 2.2
		peca(["casa_tradicional", "casa_rural"][k % 2], k % 3, Vector3(q.x, hq, q.y), olhar(q, c))
		for s in [Vector2(5, 5), Vector2(-5, 5), Vector2(5, -5), Vector2(-5, -5)]:
			var e: Vector2 = q + s
			cilindro(Vector3(e.x, altura(e.x, e.y) - 0.5, e.y), 0.22, hq - altura(e.x, e.y) + 0.5, Color("5a4630"), "fosco", 6, true)
		casas.append(Vector3(q.x, hq, q.y))
	for k in casas.size():
		var a := casas[k]
		var b := casas[(k + 1) % casas.size()]
		var meio := (a + b) * 0.5
		var comp := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) - 12.0
		caixa(Vector3(meio.x, minf(a.y, b.y) - 0.1, meio.z), Vector3(2.0, 0.2, comp), olhar(Vector2(a.x, a.z), Vector2(b.x, b.z)), Color("8a6a45"), "fosco", true)
	for k in 10:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(65.0, 100.0)
		arvore_decor("salgueiro", p.x, p.y, 1.1)
	# Vila Lúmen (bosque místico): pagode no centro, casas e lanternas de papel
	c = c_of("lumen")
	peca("pagode", 0, Vector3(c.x, -1000, c.y), 0.0)
	_vila_anel(c, 6, 50.0, ["casa_tradicional"], 0.3)
	_vila_anel(c, 9, 85.0, ["casa_tradicional", "casa_rural"], 0.0)
	for k in 8:
		var a := TAU * k / 8.0
		peca("lanterna_papel", 0, Vector3(c.x + cos(a) * 28.0, -1000, c.y + sin(a) * 28.0), 0.0, 1.0, false)
	for k in 14:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(70.0, 110.0)
		arvore_decor("arvore_mistica" if k % 3 else "cogumelo", p.x, p.y, 1.1)
	# Vila do Bosque (floresta): cabanas numa clareira
	c = c_of("bosque")
	_vila_anel(c, 7, 45.0, ["casa_rural", "casa_rural", "celeiro", "galpao_tecnico"], 0.7)
	_vila_anel(c, 9, 80.0, ["casa_rural", "casa_tradicional"], 0.2)
	for k in 6:
		var p := c + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
		cilindro(Vector3(p.x, altura(p.x, p.y), p.y), 0.5, 6.0 + rng.randf() * 3.0, Color("6b4a35"), "fosco", 8, false)
	# Sítio Girassol (planície): celeiros e plantação de girassóis em fileiras
	c = c_of("girassol")
	peca("celeiro", 0, Vector3(c.x - 35, -1000, c.y - 25), 30.0)
	peca("casa_rural", 0, Vector3(c.x - 45, -1000, c.y + 30), 100.0)
	peca("casa_rural", 0, Vector3(c.x + 5, -1000, c.y - 50), 200.0)
	peca("casa_tradicional", 1, Vector3(c.x - 70, -1000, c.y - 5), 90.0)
	peca("galpao_tecnico", 0, Vector3(c.x + 70, -1000, c.y + 45), 250.0)
	peca("casa_rural", 0, Vector3(c.x - 10, -1000, c.y + 70), 170.0)
	for fila in 7:
		for k in 9:
			var p := c + Vector2(10.0 + k * 6.0, -30.0 + fila * 8.0)
			var hp := altura(p.x, p.y)
			cilindro(Vector3(p.x, hp, p.y), 0.08, 2.2, Color("4f8f37"), "fosco", 5, false)
			elipsoide(Vector3(p.x, hp + 2.3, p.y), Vector3(0.55, 0.55, 0.2), Color("ffc928"), "fosco", 8)
	stats["vilas dos biomas"] = 6

# ============================================================ saída
func _salvar(dir: String) -> void:
	for t in _near:
		var m := ArrayMesh.new()
		for mat in _near[t]:
			var st: SurfaceTool = _near[t][mat]
			st.index()
			st.commit(m)
			m.surface_set_name(m.get_surface_count() - 1, mat)
		ResourceSaver.save(m, dir + "construcoes/n_%02d_%02d.res" % [t.x, t.y], ResourceSaver.FLAG_COMPRESS)
	for t in _far:
		var st: SurfaceTool = _far[t]
		st.index()
		var m := st.commit()
		m.surface_set_name(0, "fosco")
		ResourceSaver.save(m, dir + "construcoes/f_%02d_%02d.res" % [t.x, t.y], ResourceSaver.FLAG_COMPRESS)
	var tiles: Array[Vector2i] = []
	for t in _near:
		tiles.append(t)
	var f := FileAccess.open(dir + "construcoes.dat", FileAccess.WRITE)
	f.store_var({"tiles": tiles, "colisoes": _cols, "loot": loot, "decor": decor, "carros": carros, "far": _far.keys(), "bairro": bairro_info})
	# vidraças: o mesmo formato de tools/yamato/extrair_vidros.gd
	var fv := FileAccess.open(dir + "vidros.dat", FileAccess.WRITE)
	fv.store_var(_vidros)
	fv.close()
	f.close()
