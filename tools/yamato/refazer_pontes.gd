extends SceneTree
## Troca as pontes do rio por pontes novas alinhadas com a estrada que as atravessa.
## As antigas eram uma caixa reta entre dois pontos da margem, fora do eixo da pista
## (a estrada chegava de lado) e num nível diferente da estrada.
##  - remove a ponte antiga (malhas perto/longe e caixas de colisão)
##  - acha o trecho da estrada sobre a água; a ponte vai de terra firme a terra firme
##  - endireita a estrada nesse trecho e põe o perfil no tabuleiro (rampas suaves fora)
##  - monta a ponte nova (pista de asfalto com faixas, calçadas, guarda-corpo vermelho com
##    remates dourados, vigas, pilares com quebra-mar, cabeceiras de pedra e lanternas)
## Depois: tools/yamato/corrigir_mapa.gd NÃO deve rodar de novo sem rever as rampas;
## rode tools/yamato/gerar_colisao_visual.gd (com janela).
## Uso: godot --headless --path . --script res://tools/yamato/refazer_pontes.gd
const L := preload("res://scripts/yamato/yamato_layout.gd")
const MK := preload("res://scripts/yamato/kit/materiais_kit.gd")
const Relevo := preload("res://tools/yamato/gerar_relevo.gd")
const DIR := "res://maps/yamato/"
const TILE := 125.0
const FOLGA_MARGEM := 7.0     # m de terra firme além da água em cada ponta

var n := L.GRID + 1
var h := PackedFloat32Array()
var rio := PackedFloat32Array()
var estradas: Array = []
var pontes: Array = []
var d: Dictionary
var st_perto := {}   # Vector2i -> {material: SurfaceTool}
var st_longe := {}   # Vector2i -> SurfaceTool
var tile_ponte := Vector2i.ZERO

func _initialize() -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	f.close()
	rio = FileAccess.get_file_as_bytes(DIR + "rio_nivel.bin").to_float32_array()
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	estradas = e.estradas
	pontes = e.pontes
	d = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var novas: Array = []
	for pt in pontes:
		_remover_antiga(pt)
		var nova := _nova(pt)
		if nova.is_empty():
			push_error("ponte sem estrada: %s" % str(pt))
			novas.append(pt)
			continue
		novas.append(nova)
	pontes = novas
	_salvar_malhas()
	var fd := FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE)
	fd.store_var(d)
	fd.close()
	var fe := FileAccess.open(DIR + "estradas.dat", FileAccess.WRITE)
	fe.store_var({"estradas": estradas, "pontes": pontes})
	fe.close()
	# pista: refazer as malhas de terreno/estradas com o perfil novo
	var r = Relevo.new()
	r.h = h
	r.river_level = rio
	r.splat = FileAccess.get_file_as_bytes(DIR + "splat.bin")
	r.road_mask = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	r.road_profiles = estradas
	r.bridges = pontes
	load("res://tools/yamato/gerar_malhas.gd").new().gerar(r, DIR)
	print("PONTES_FIM %d" % pontes.size())
	quit()

# ------------------------------------------------------------ utilidades
func altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(h[iz * n + ix], h[iz * n + ix + 1], tx), lerpf(h[(iz + 1) * n + ix], h[(iz + 1) * n + ix + 1], tx), tz)

func _k(x: float, z: float) -> int:
	var ix := clampi(roundi((x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((z + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	return iz * n + ix

## Água ou barranco do rio (terreno abaixo do nível + 1,2 m): a ponte cobre os dois.
func molhado(x: float, z: float) -> bool:
	var k := _k(x, z)
	return rio[k] > -100.0 and h[k] < rio[k] + 1.2

func nivel_agua(x: float, z: float) -> float:
	var melhor := -1000.0
	for oz in range(-4, 5):
		for ox in range(-4, 5):
			var k := _k(x + ox * L.CELL, z + oz * L.CELL)
			melhor = maxf(melhor, rio[k])
	return melhor

func _tile(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x + L.MAP_SIZE * 0.5) / TILE), floori((p.z + L.MAP_SIZE * 0.5) / TILE))

# ------------------------------------------------------------ ponte antiga
func _remover_antiga(pt: Dictionary) -> void:
	var a: Vector3 = pt.a
	var b: Vector3 = pt.b
	var meio := (a + b) * 0.5
	var comp := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) + 26.0
	var giro := atan2(b.x - a.x, b.z - a.z)
	var y := maxf(altura(a.x, a.z), altura(b.x, b.z)) + 0.1
	var larg: float = pt.width + 1.0
	meio.y = y - 2.4
	var vol := [Transform3D(Basis(Vector3.UP, giro), meio), Vector3(larg + 0.8, 8.2, comp + 0.6)]
	tile_ponte = _tile(meio)
	var tiles := {}
	for s in [-0.5, 0.5]:
		var q := meio + Basis(Vector3.UP, giro) * Vector3(0, 0, comp * s)
		tiles[_tile(q)] = true
	tiles[tile_ponte] = true
	var tri := 0
	for t: Vector2i in tiles:
		for pref in ["n", "f"]:
			var caminho := DIR + "construcoes/%s_%02d_%02d.res" % [pref, t.x, t.y]
			if not ResourceLoader.exists(caminho):
				continue
			var r := _filtrar(load(caminho), vol)
			tri += r[1]
			if r[1] > 0:
				ResourceSaver.save(r[0], caminho, ResourceSaver.FLAG_COMPRESS)
	var cx := 0
	for t in d.colisoes:
		var arr: PackedFloat32Array = d.colisoes[t]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 15):
			if _dentro(Vector3(arr[i + 9], arr[i + 10], arr[i + 11]), vol):
				cx += 1
				continue
			out.append_array(arr.slice(i, i + 15))
		d.colisoes[t] = out
	print("ponte antiga em %s: %d triângulos, %d caixas" % [str(meio.snapped(Vector3.ONE)), tri, cx])

func _dentro(p: Vector3, vol: Array) -> bool:
	var l: Vector3 = (vol[0] as Transform3D).affine_inverse() * p
	var m: Vector3 = (vol[1] as Vector3) * 0.5
	return absf(l.x) <= m.x and absf(l.y) <= m.y and absf(l.z) <= m.z

func _filtrar(m: ArrayMesh, vol: Array) -> Array:
	var nova := ArrayMesh.new()
	var removidos := 0
	for s in m.get_surface_count():
		var arrays := m.surface_get_arrays(s)
		var vtx: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ind: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ind.is_empty():
			ind.resize(vtx.size())
			for i in vtx.size():
				ind[i] = i
		var ok := PackedInt32Array()
		for i in range(0, ind.size(), 3):
			if _dentro((vtx[ind[i]] + vtx[ind[i + 1]] + vtx[ind[i + 2]]) / 3.0, vol):
				removidos += 1
				continue
			ok.append_array([ind[i], ind[i + 1], ind[i + 2]])
		if ok.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = ok
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		nova.surface_set_name(nova.get_surface_count() - 1, m.surface_get_name(s))
	return [nova, removidos]

# ------------------------------------------------------------ ponte nova
func _nova(pt: Dictionary) -> Dictionary:
	var meio := Vector2((pt.a.x + pt.b.x) * 0.5, (pt.a.z + pt.b.z) * 0.5)
	# estrada mais próxima do meio da ponte
	var ei := -1
	var ki := -1
	var melhor := INF
	for i in estradas.size():
		var pts: PackedVector3Array = estradas[i].pts
		for k in pts.size():
			var dd := meio.distance_to(Vector2(pts[k].x, pts[k].z))
			if dd < melhor:
				melhor = dd
				ei = i
				ki = k
	if melhor > 15.0:
		return {}
	var e: Dictionary = estradas[ei]
	var pts: PackedVector3Array = e.pts
	# do ponto mais próximo, andar até sair da água dos dois lados
	var i0 := ki
	while i0 > 0 and (molhado(pts[i0].x, pts[i0].z) or Vector2(pts[i0].x, pts[i0].z).distance_to(meio) < 4.0):
		i0 -= 1
	var i1 := ki
	while i1 < pts.size() - 1 and (molhado(pts[i1].x, pts[i1].z) or Vector2(pts[i1].x, pts[i1].z).distance_to(meio) < 4.0):
		i1 += 1
	# folga de terra firme
	var acum := 0.0
	while i0 > 0 and acum < FOLGA_MARGEM:
		acum += Vector2(pts[i0].x, pts[i0].z).distance_to(Vector2(pts[i0 - 1].x, pts[i0 - 1].z))
		i0 -= 1
	acum = 0.0
	while i1 < pts.size() - 1 and acum < FOLGA_MARGEM:
		acum += Vector2(pts[i1].x, pts[i1].z).distance_to(Vector2(pts[i1 + 1].x, pts[i1 + 1].z))
		i1 += 1
	var p0 := Vector3(pts[i0].x, 0, pts[i0].z)
	var p1 := Vector3(pts[i1].x, 0, pts[i1].z)
	p0.y = altura(p0.x, p0.z) + 0.2
	p1.y = altura(p1.x, p1.z) + 0.2
	# não deixar o tabuleiro baixo demais sobre a água
	var agua := nivel_agua(meio.x, meio.y)
	var minimo := agua + 2.2
	var comp := Vector2(p0.x, p0.z).distance_to(Vector2(p1.x, p1.z))
	# estrada: reta no trecho, perfil = tabuleiro; rampa de 10 m fora (terreno -> tabuleiro)
	var dir2 := Vector2(p1.x - p0.x, p1.z - p0.z).normalized()
	for k in pts.size():
		var q := Vector2(pts[k].x, pts[k].z)
		var s := (q - Vector2(p0.x, p0.z)).dot(dir2)
		var lat := absf((q - Vector2(p0.x, p0.z)).dot(dir2.orthogonal()))
		if lat > 14.0:
			continue
		if k > i0 and k < i1:
			var t := clampf(s / comp, 0.0, 1.0)
			var y := maxf(lerpf(p0.y, p1.y, t), minimo)
			var r := Vector2(p0.x, p0.z) + dir2 * s
			pts[k] = Vector3(r.x, y - 50.0, r.y)   # debaixo do tabuleiro: a pista some
		elif k == i0 or k == i1:
			pts[k].y = (p0.y if k == i0 else p1.y) + 0.23
		else:
			var fora := -s if s < 0.0 else s - comp
			if fora < 12.0:
				var base := altura(pts[k].x, pts[k].z)
				var ponta := (p0.y if s < 0.0 else p1.y) + 0.23
				pts[k].y = lerpf(ponta, base, smoothstep(0.0, 12.0, fora))
	e.pts = pts
	var w: float = e.width
	_montar(p0, p1, w, minimo, agua)
	print("ponte nova: estrada %d pts %d..%d, %.0f m, de %s a %s, água %.1f" % [ei, i0, i1, comp, str(p0.snapped(Vector3.ONE * 0.1)), str(p1.snapped(Vector3.ONE * 0.1)), agua])
	return {"a": p0, "b": p1, "width": w, "nova": true}

# ------------------------------------------------------------ geometria
func _st(mat: String) -> SurfaceTool:
	if not st_perto.has(tile_ponte):
		st_perto[tile_ponte] = {}
	if not st_perto[tile_ponte].has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_perto[tile_ponte][mat] = st
	return st_perto[tile_ponte][mat]

func _st_longe() -> SurfaceTool:
	if not st_longe.has(tile_ponte):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_longe[tile_ponte] = st
	return st_longe[tile_ponte]

func _face(st: SurfaceTool, p: Array, nrm: Vector3, cor: Color) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm)
		st.set_color(cor)
		st.add_vertex(p[k])

## Caixa com base qualquer (ortonormal, destra). solido: vira caixa de colisão.
func caixa(c: Vector3, s: Vector3, b: Basis, cor: Color, mat := "fosco", solido := true, longe := false) -> void:
	var st := _st(mat)
	var e := [b.x * s.x * 0.5, b.y * s.y * 0.5, b.z * s.z * 0.5]
	for i in 3:
		var u: Vector3 = e[(i + 1) % 3]
		var v: Vector3 = e[(i + 2) % 3]
		for sg in [1.0, -1.0]:
			var q: Vector3 = c + e[i] * sg
			var nrm: Vector3 = e[i].normalized() * sg
			var pts := [q - u - v, q + u - v, q + u + v, q - u + v] if sg < 0 else [q - u - v, q - u + v, q + u + v, q + u - v]
			_face(st, pts, nrm, cor.darkened(0.15) if nrm.y < -0.5 else cor)
			if longe:
				_face(_st_longe(), pts, nrm, cor)
	if solido:
		colisao(c, s, b)

func colisao(c: Vector3, s: Vector3, b: Basis) -> void:
	var t := _tile(c)
	if not d.colisoes.has(t):
		d.colisoes[t] = PackedFloat32Array()
	(d.colisoes[t] as PackedFloat32Array).append_array([b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, c.x, c.y, c.z, s.x, s.y, s.z])

func _montar(p0: Vector3, p1: Vector3, w: float, minimo: float, agua: float) -> void:
	var a := p0
	var b := p1
	a.y = maxf(a.y, minimo - 0.6)
	b.y = maxf(b.y, minimo - 0.6)
	var comp := a.distance_to(b)
	var f := (b - a).normalized()
	var x := Vector3.UP.cross(f).normalized()
	var u := f.cross(x)
	var bas := Basis(x, u, f)                       # tabuleiro (inclinado)
	var plano := Basis(x, Vector3.UP, x.cross(Vector3.UP))  # pilares (verticais)
	if plano.z.dot(f) < 0.0:
		plano = Basis(-x, Vector3.UP, -x.cross(Vector3.UP))
	var cal := 1.3                                   # calçada
	var W := w + cal * 2.0
	var meio := (a + b) * 0.5
	var ext := comp + 1.2
	var asfalto := MK.C.asfalto
	var pedra := Color("a3a19a")
	var pedra_cal := Color("bdb9ae")
	var verm := MK.C.vermelho_jp
	var verm_esc := MK.C.vermelho_escuro
	var ouro := MK.C.dourado
	# laje e pista
	caixa(meio - u * 0.42, Vector3(W, 0.8, ext), bas, pedra, "fosco", true, true)
	caixa(meio + u * 0.0, Vector3(w, 0.06, ext), bas, asfalto, "chao", false, true)
	# faixas: borda contínua e eixo tracejado
	for sg in [-1.0, 1.0]:
		caixa(meio + x * sg * (w * 0.5 - 0.35) + u * 0.035, Vector3(0.15, 0.02, ext), bas, MK.C.faixa, "fosco", false)
	var tr := 0.0
	while tr < comp - 2.0:
		caixa(a + f * (tr + 1.5) + u * 0.035, Vector3(0.16, 0.02, 2.2), bas, MK.C.faixa, "fosco", false)
		tr += 5.0
	# calçadas com meio-fio
	for sg in [-1.0, 1.0]:
		caixa(meio + x * sg * (w * 0.5 + cal * 0.5) + u * 0.11, Vector3(cal, 0.22, ext), bas, pedra_cal, "fosco", true, true)
		caixa(meio + x * sg * (w * 0.5 + 0.06) + u * 0.12, Vector3(0.12, 0.24, ext), bas, pedra.darkened(0.1), "fosco", false)
	# vigas por baixo
	for sg in [-1.0, 1.0]:
		caixa(meio + x * sg * W * 0.3 - u * 1.15, Vector3(0.6, 0.8, ext), bas, verm_esc, "fosco", false)
	# guarda-corpo: postes vermelhos com remate dourado (giboshi), corrimão e travessa
	var lado := W * 0.5 - 0.15
	var npostes := maxi(2, int(comp / 3.2) + 1)
	for sg in [-1.0, 1.0]:
		for i in npostes:
			var q: Vector3 = a + f * (comp * float(i) / float(npostes - 1)) + x * sg * lado
			var alto := 1.25 if i == 0 or i == npostes - 1 else 1.05
			caixa(q + Vector3.UP * (0.22 + alto * 0.5), Vector3(0.24, alto, 0.24), plano, verm, "fosco", false)
			caixa(q + Vector3.UP * (0.22 + alto + 0.08), Vector3(0.3, 0.16, 0.3), plano, ouro, "dourado", false)
			caixa(q + Vector3.UP * (0.22 + alto + 0.22), Vector3(0.16, 0.14, 0.16), plano, ouro, "dourado", false)
		caixa(meio + x * sg * lado + u * 1.2, Vector3(0.18, 0.12, comp), bas, verm, "fosco", false, true)
		caixa(meio + x * sg * lado + u * 0.72, Vector3(0.1, 0.1, comp), bas, verm, "fosco", false)
		caixa(meio + x * sg * lado + u * 0.36, Vector3(0.1, 0.1, comp), bas, verm, "fosco", false)
		# colisão única do guarda-corpo (não deixa cair nem passar de carro)
		colisao(meio + x * sg * lado + u * 0.9, Vector3(0.3, 1.4, comp), bas)
	# pilares com quebra-mar até o leito
	var npil := maxi(1, int(comp / 15.0))
	for i in npil:
		var t := float(i + 1) / float(npil + 1)
		var q := a.lerp(b, t)
		var topo := q.y - 1.45
		var fundo := minf(altura(q.x, q.z), agua - 1.5) - 1.0
		var alto := topo - fundo
		if alto < 0.5:
			continue
		var c := Vector3(q.x, (topo + fundo) * 0.5, q.z)
		caixa(c, Vector3(W * 0.62, alto, 1.6), plano, pedra.darkened(0.08), "fosco", true, true)
		for sg in [-1.0, 1.0]:
			var bico := Basis(Vector3.UP, PI * 0.25) * plano
			caixa(c + plano.x * sg * W * 0.31, Vector3(1.13, alto, 1.13), bico, pedra.darkened(0.08), "fosco", true)
		# capitel
		caixa(Vector3(q.x, topo + 0.12, q.z), Vector3(W * 0.7, 0.3, 2.0), plano, pedra.darkened(0.15), "fosco", false)
	# cabeceiras de pedra e lanternas de pedra (tōrō) nos quatro cantos
	for ponta in [[a, -1.0], [b, 1.0]]:
		var q: Vector3 = ponta[0]
		var sentido: float = ponta[1]
		var chao := altura(q.x, q.z)
		var alto := q.y - chao + 2.2
		caixa(Vector3(q.x, q.y - 0.05 - alto * 0.5, q.z) - plano.z * sentido * 0.2, Vector3(W + 0.8, alto, 2.6), plano, pedra.darkened(0.05), "fosco", true, true)
		for sg in [-1.0, 1.0]:
			var l: Vector3 = q + x * sg * (W * 0.5 + 0.5) + f * sentido * 0.6
			var base := maxf(altura(l.x, l.z), q.y - 0.3)
			caixa(Vector3(l.x, base + 0.15, l.z), Vector3(0.75, 0.3, 0.75), plano, pedra.darkened(0.1), "fosco", true)
			caixa(Vector3(l.x, base + 0.75, l.z), Vector3(0.28, 0.9, 0.28), plano, pedra, "fosco", false)
			caixa(Vector3(l.x, base + 1.35, l.z), Vector3(0.6, 0.12, 0.6), plano, pedra.darkened(0.1), "fosco", false)
			caixa(Vector3(l.x, base + 1.62, l.z), Vector3(0.42, 0.42, 0.42), plano, Color("ffd27a"), "luz", false)
			caixa(Vector3(l.x, base + 1.92, l.z), Vector3(0.85, 0.16, 0.85), plano, pedra.darkened(0.2), "fosco", false)
			caixa(Vector3(l.x, base + 2.08, l.z), Vector3(0.36, 0.18, 0.36), plano, pedra.darkened(0.2), "fosco", false)
			colisao(Vector3(l.x, base + 1.1, l.z), Vector3(0.6, 2.2, 0.6), plano)

## Soma num ladrilho só se ele já faz parte do mapa: na pasta há arquivos do mapa antigo de
## 4 km (outra origem), e somar neles punha casas no céu.
func _salvar_malhas() -> void:
	for t: Vector2i in st_perto:
		var caminho := DIR + "construcoes/n_%02d_%02d.res" % [t.x, t.y]
		var m: ArrayMesh = load(caminho) if t in d.tiles and ResourceLoader.exists(caminho) else ArrayMesh.new()
		for mat in st_perto[t]:
			var st: SurfaceTool = st_perto[t][mat]
			st.index()
			st.commit(m, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			m.surface_set_name(m.get_surface_count() - 1, mat)
		if ResourceSaver.save(m, caminho, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("não gravou " + caminho)   # não registra: o arquivo do disco pode ser o antigo
			continue
		if not t in d.tiles:
			d.tiles.append(t)
	for t: Vector2i in st_longe:
		var caminho := DIR + "construcoes/f_%02d_%02d.res" % [t.x, t.y]
		var m: ArrayMesh = load(caminho) if t in d.far and ResourceLoader.exists(caminho) else ArrayMesh.new()
		var st: SurfaceTool = st_longe[t]
		st.index()
		st.commit(m, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		m.surface_set_name(m.get_surface_count() - 1, "fosco")
		if ResourceSaver.save(m, caminho, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("não gravou " + caminho)   # não registra: o arquivo do disco pode ser o antigo
			continue
		if not t in d.far:
			d.far.append(t)
