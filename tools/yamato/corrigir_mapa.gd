extends SceneTree
## Correção cirúrgica do mapa Yamatō, sem regerar as construções (o gerador sorteia outra
## cidade). Tudo vem dos arquivos já gerados em maps/yamato:
##  1) Estradas: o perfil (altura) de cada estrada passa a seguir o relevo ATUAL. O rio foi
##     escavado depois do traçado e as estradas ficaram flutuando até 17 m acima do vale,
##     cortadas no ar antes das pontes. Nas pontes o perfil encosta no tabuleiro.
##  2) Construções em cima da estrada ou dentro da água: casas/galpões pequenos saem
##     inteiros; em objetos grandes (muros, conjuntos) sai só a peça que invade a estrada.
##     Remove triângulos dos ladrilhos (perto/longe), caixas de colisão, vidraças e loot.
##  3) Refaz as malhas do terreno/estradas (tools/yamato/gerar_malhas.gd) com o relevo atual.
## Depois rode (com janela) tools/yamato/gerar_colisao_visual.gd.
## Uso: godot --headless --path . --script res://tools/yamato/corrigir_mapa.gd [-- --seco]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const Relevo := preload("res://tools/yamato/gerar_relevo.gd")
const DIR := "res://maps/yamato/"
const TILE := 125.0
const OBJ_PEQUENO := 34.0     # maior lado (m) de um objeto que sai inteiro

var n := L.GRID + 1
var h := PackedFloat32Array()
var rio := PackedFloat32Array()
var estradas: Array = []
var pontes: Array = []
var seco := false
var caixas: Array = []        # [tile, índice, Transform3D, tamanho]
var relatorio: Array = []

func _initialize() -> void:
	seco = "--seco" in OS.get_cmdline_user_args()
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	f.close()
	rio = FileAccess.get_file_as_bytes(DIR + "rio_nivel.bin").to_float32_array()
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	estradas = e.estradas
	pontes = e.pontes
	_perfis()
	_remover_construcoes()
	if not seco:
		var fe := FileAccess.open(DIR + "estradas.dat", FileAccess.WRITE)
		fe.store_var({"estradas": estradas, "pontes": pontes})
		fe.close()
		_malhas()
	for r in relatorio:
		print(r)
	print("CORRIGIR_FIM seco=%s" % seco)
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

func na_agua(x: float, z: float) -> bool:
	var ix := clampi(roundi((x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((z + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var k := iz * n + ix
	if rio[k] > -100.0 and h[k] < rio[k] + 0.2:
		return true
	return h[k] < 0.4   # mar / lago fundo

func deck_y(pt: Dictionary) -> float:
	return maxf(altura(pt.a.x, pt.a.z), altura(pt.b.x, pt.b.z)) + 0.1

## Projeção do ponto no eixo da ponte: [distância lateral, posição ao longo (m, 0 em a)].
func na_ponte(p: Vector2, pt: Dictionary) -> Vector2:
	var a := Vector2(pt.a.x, pt.a.z)
	var b := Vector2(pt.b.x, pt.b.z)
	var d := (b - a).normalized()
	var s := (p - a).dot(d)
	var lat := absf((p - a).dot(d.orthogonal()))
	return Vector2(lat, s)

# ------------------------------------------------------------ 1) perfis das estradas
func _perfis() -> void:
	var mudou := 0
	var pior := 0.0
	for e in estradas:
		var pts: PackedVector3Array = e.pts
		var raw := PackedFloat32Array()
		for p in pts:
			raw.append(altura(p.x, p.z))
		var novo := PackedFloat32Array()
		novo.resize(pts.size())
		for i in pts.size():
			# média curta (±8 m) só para tirar o serrilhado do relevo; nunca acima de +0,3
			var acc := 0.0
			var cnt := 0
			for j in range(maxi(i - 2, 0), mini(i + 3, pts.size())):
				if not na_agua(pts[j].x, pts[j].z):
					acc += raw[j]
					cnt += 1
			var y := acc / cnt if cnt > 0 else raw[i]
			novo[i] = clampf(y, raw[i] - 0.25, raw[i] + 0.3)
		# pontes: o perfil encosta no tabuleiro (rampas de 18 m de cada lado)
		for pt in pontes:
			var comp := Vector2(pt.a.x, pt.a.z).distance_to(Vector2(pt.b.x, pt.b.z))
			var dy := deck_y(pt) + 0.25
			for i in pts.size():
				var q := na_ponte(Vector2(pts[i].x, pts[i].z), pt)
				if q.x > float(pt.width) * 0.5 + 2.0:
					continue
				var fora := maxf(-13.0 - q.y, q.y - comp - 13.0)   # >0: além da ponta
				if fora <= 0.0:
					novo[i] = dy
				elif fora < 18.0:
					novo[i] = lerpf(dy, novo[i], smoothstep(0.0, 18.0, fora))
		for i in pts.size():
			var dif := absf(novo[i] - pts[i].y)
			if dif > 0.5:
				mudou += 1
			pior = maxf(pior, dif)
			pts[i].y = novo[i]
		e.pts = pts
	relatorio.append("ESTRADAS pontos alterados >0,5 m: %d (maior diferença %.1f m)" % [mudou, pior])

# ------------------------------------------------------------ 2) construções
func estrada_perto(p: Vector2) -> Array:
	var melhor := [INF, -1, 0.0, 0.0]
	for i in estradas.size():
		var pts: PackedVector3Array = estradas[i].pts
		for k in pts.size() - 1:
			var a := Vector2(pts[k].x, pts[k].z)
			if p.distance_squared_to(a) > 3600.0:
				continue
			var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := p.distance_to(q)
			if d < melhor[0]:
				var t := 0.0 if a.distance_squared_to(b) < 0.01 else clampf((q - a).dot(b - a) / a.distance_squared_to(b), 0.0, 1.0)
				melhor = [d, i, float(estradas[i].width), lerpf(pts[k].y, pts[k + 1].y, t)]
	return melhor

func _aabb(xf: Transform3D, tam: Vector3) -> AABB:
	var ab := AABB(xf.origin, Vector3.ZERO)
	for sx in [-0.5, 0.5]:
		for sy in [-0.5, 0.5]:
			for sz in [-0.5, 0.5]:
				ab = ab.expand(xf * Vector3(tam.x * sx, tam.y * sy, tam.z * sz))
	return ab

## Caixa sólida (alta) que invade a pista: algum ponto da base dentro da faixa de rodagem.
func invade(xf: Transform3D, tam: Vector3) -> bool:
	var ab := _aabb(xf, tam)
	if ab.size.y < 1.0 or tam.x * tam.z < 0.3 and ab.size.y < 2.5:
		return false
	# peças da própria ponte (guarda-corpo, pilares) ficam
	for pt in pontes:
		var comp := Vector2(pt.a.x, pt.a.z).distance_to(Vector2(pt.b.x, pt.b.z))
		var q := na_ponte(Vector2(xf.origin.x, xf.origin.z), pt)
		if q.x < float(pt.width) * 0.5 + 2.0 and q.y > -15.0 and q.y < comp + 15.0:
			return false
	var o := Vector2(xf.origin.x, xf.origin.z)
	var ex := Vector2(xf.basis.x.x, xf.basis.x.z) * tam.x * 0.5
	var ez := Vector2(xf.basis.z.x, xf.basis.z.z) * tam.z * 0.5
	for c in [o, o + ex + ez, o + ex - ez, o - ex + ez, o - ex - ez, o + ex, o - ex, o + ez, o - ez]:
		var r := estrada_perto(c)
		if r[1] < 0:
			continue
		if float(r[0]) < float(r[2]) * 0.5 - 0.8 and ab.end.y > float(r[3]) + 0.4 and ab.position.y < float(r[3]) + 2.0:
			return true
	return false

func _remover_construcoes() -> void:
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var cols: Dictionary = d.colisoes
	for t in cols:
		var arr: PackedFloat32Array = cols[t]
		for i in range(0, arr.size(), 15):
			var xf := Transform3D(Basis(Vector3(arr[i], arr[i + 1], arr[i + 2]), Vector3(arr[i + 3], arr[i + 4], arr[i + 5]),
				Vector3(arr[i + 6], arr[i + 7], arr[i + 8])), Vector3(arr[i + 9], arr[i + 10], arr[i + 11]))
			caixas.append([t, i / 15, xf, Vector3(arr[i + 12], arr[i + 13], arr[i + 14])])
	# objetos: caixas encostadas (pisos grandes e baixos não ligam objetos)
	var pai := PackedInt32Array()
	pai.resize(caixas.size())
	var abs_: Array[AABB] = []
	var grade := {}
	for i in caixas.size():
		pai[i] = i
		var ab := _aabb(caixas[i][2], caixas[i][3])
		abs_.append(ab)
		if _piso(i, ab):
			continue
		var c0 := Vector2i(floori(ab.position.x / 8.0), floori(ab.position.z / 8.0))
		var c1 := Vector2i(floori(ab.end.x / 8.0), floori(ab.end.z / 8.0))
		for gx in range(c0.x, c1.x + 1):
			for gz in range(c0.y, c1.y + 1):
				var k := Vector2i(gx, gz)
				if not grade.has(k):
					grade[k] = []
				for j: int in grade[k]:
					if abs_[j].grow(0.15).intersects(ab):
						_unir(pai, i, j)
				grade[k].append(i)
	var objetos := {}
	for i in caixas.size():
		if _piso(i, abs_[i]):
			continue
		var r := _raiz(pai, i)
		if not objetos.has(r):
			objetos[r] = []
		objetos[r].append(i)
	# o que sai
	var volumes: Array = []    # [Transform3D, tamanho, motivo] (OBB em espaço do mundo)
	var tirar := {}            # índice da caixa -> true
	for r in objetos:
		var lista: Array = objetos[r]
		var ab: AABB = abs_[lista[0]]
		for i: int in lista:
			ab = ab.merge(abs_[i])
		var pequeno := maxf(ab.size.x, ab.size.z) < OBJ_PEQUENO
		var centro := ab.get_center()
		var molhado := 0
		for fx in [0.15, 0.5, 0.85]:
			for fz in [0.15, 0.5, 0.85]:
				if na_agua(lerpf(ab.position.x, ab.end.x, fx), lerpf(ab.position.z, ab.end.z, fz)):
					molhado += 1
		var agua := pequeno and molhado >= 4
		var invasoras: Array = []
		for i: int in lista:
			if invade(caixas[i][2], caixas[i][3]):
				invasoras.append(i)
		if invasoras.is_empty() and not agua:
			continue
		var motivo := "na água" if agua else "na estrada"
		if pequeno:
			# casa/galpão/portal inteiro: OBB do objeto (orientação da maior caixa), com beiral
			var maior: int = lista[0]
			for i: int in lista:
				if (caixas[i][3] as Vector3).x * (caixas[i][3] as Vector3).z > (caixas[maior][3] as Vector3).x * (caixas[maior][3] as Vector3).z:
					maior = i
			var giro := atan2((caixas[maior][2] as Transform3D).basis.x.z, (caixas[maior][2] as Transform3D).basis.x.x)
			var b := Basis(Vector3.UP, -giro)
			var mn := Vector3(INF, INF, INF)
			var mx := -mn
			for i: int in lista:
				var xf: Transform3D = caixas[i][2]
				var tam: Vector3 = caixas[i][3]
				for sx in [-0.5, 0.5]:
					for sy in [-0.5, 0.5]:
						for sz in [-0.5, 0.5]:
							var p := b.inverse() * (xf * Vector3(tam.x * sx, tam.y * sy, tam.z * sz))
							mn = mn.min(p)
							mx = mx.max(p)
			# beiral e telhado (o telhado não tem caixa): +1,4 m de lado, +7 m em cima;
			# embaixo para 12 cm acima da base (o piso/chão fica)
			mn += Vector3(-1.4, 0.12, -1.4)
			mx += Vector3(1.4, 7.0, 1.4)
			volumes.append([Transform3D(b, b * ((mn + mx) * 0.5)), mx - mn, motivo])
			for i: int in lista:
				tirar[i] = true
			relatorio.append("  SAI objeto %s em %s (%d caixas, %.0f×%.0f m)" % [motivo, str(Vector2(centro.x, centro.z).snapped(Vector2.ONE)), lista.size(), ab.size.x, ab.size.z])
		else:
			for i: int in invasoras:
				var tam: Vector3 = caixas[i][3]
				volumes.append([caixas[i][2], tam + Vector3(0.5, 0.3, 0.5), "peça na estrada"])
				tirar[i] = true
				var o: Vector3 = (caixas[i][2] as Transform3D).origin
				relatorio.append("  SAI peça (de objeto grande) em %s tamanho %s" % [str(Vector2(o.x, o.z).snapped(Vector2.ONE)), str(tam.snapped(Vector3.ONE * 0.1))])
	relatorio.append("CONSTRUCOES objetos=%d volumes a remover=%d caixas=%d" % [objetos.size(), volumes.size(), tirar.size()])
	if seco or volumes.is_empty():
		return
	# caixas de colisão
	var novos := {}
	for t in cols:
		var arr: PackedFloat32Array = cols[t]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 15):
			pass
		novos[t] = out
	var idx_por_tile := {}
	for i in caixas.size():
		if tirar.has(i):
			continue
		var t = caixas[i][0]
		var k: int = caixas[i][1] * 15
		# PackedFloat32Array é copiado por valor: sem devolver ao dicionário as caixas sumiam todas
		var out: PackedFloat32Array = novos[t]
		out.append_array((cols[t] as PackedFloat32Array).slice(k, k + 15))
		novos[t] = out
	d.colisoes = novos
	# loot e vidraças dentro dos volumes
	var loot := PackedVector3Array()
	for p: Vector3 in d.loot:
		if not _dentro(p, volumes):
			loot.append(p)
	relatorio.append("  loot removido: %d" % (d.loot.size() - loot.size()))
	d.loot = loot
	var fv := FileAccess.open(DIR + "vidros.dat", FileAccess.READ)
	var vidros: Dictionary = fv.get_var()
	fv.close()
	var vt := 0
	for t in vidros:
		var arr: PackedFloat32Array = vidros[t]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 14):
			if _dentro(Vector3(arr[i + 9], arr[i + 10], arr[i + 11]), volumes):
				vt += 1
				continue
			out.append_array(arr.slice(i, i + 14))
		vidros[t] = out
	relatorio.append("  vidraças removidas: %d" % vt)
	# enfeites (árvores decorativas) dentro dos volumes
	for esp in d.decor:
		var arr: PackedFloat32Array = d.decor[esp]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 6):
			if not _dentro(Vector3(arr[i], arr[i + 1] + 1.0, arr[i + 2]), volumes):
				out.append_array(arr.slice(i, i + 6))
		d.decor[esp] = out
	# ladrilhos: perto (n_) e longe (f_)
	var tiles := {}
	for v in volumes:
		var ab := _aabb(v[0], v[1])
		for tx in range(floori((ab.position.x + L.MAP_SIZE * 0.5) / TILE), floori((ab.end.x + L.MAP_SIZE * 0.5) / TILE) + 1):
			for tz in range(floori((ab.position.z + L.MAP_SIZE * 0.5) / TILE), floori((ab.end.z + L.MAP_SIZE * 0.5) / TILE) + 1):
				tiles[Vector2i(tx, tz)] = true
	var tri := 0
	for t: Vector2i in tiles:
		for pref in ["n", "f"]:
			var caminho := DIR + "construcoes/%s_%02d_%02d.res" % [pref, t.x, t.y]
			if not ResourceLoader.exists(caminho):
				continue
			var m: ArrayMesh = load(caminho)
			var r := _filtrar_malha(m, volumes)
			if r[1] > 0:
				tri += r[1]
				ResourceSaver.save(r[0], caminho, ResourceSaver.FLAG_COMPRESS)
	relatorio.append("  triângulos removidos dos ladrilhos: %d" % tri)
	var fd := FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE)
	fd.store_var(d)
	fd.close()
	fv = FileAccess.open(DIR + "vidros.dat", FileAccess.WRITE)
	fv.store_var(vidros)
	fv.close()

func _piso(i: int, ab: AABB) -> bool:
	if ab.size.y < 0.7 and ab.size.x * ab.size.z > 40.0:
		return true
	# tabuleiro, guarda-corpo e pilares das pontes não ligam as casas vizinhas
	var c := ab.get_center()
	for pt in pontes:
		var comp := Vector2(pt.a.x, pt.a.z).distance_to(Vector2(pt.b.x, pt.b.z))
		var q := na_ponte(Vector2(c.x, c.z), pt)
		if q.x < float(pt.width) * 0.5 + 1.0 and q.y > -14.0 and q.y < comp + 14.0 and ab.end.y < deck_y(pt) + 1.3:
			return true
	return false

func _raiz(pai: PackedInt32Array, i: int) -> int:
	while pai[i] != i:
		pai[i] = pai[pai[i]]
		i = pai[i]
	return i

func _unir(pai: PackedInt32Array, a: int, b: int) -> void:
	var ra := _raiz(pai, a)
	var rb := _raiz(pai, b)
	if ra != rb:
		pai[ra] = rb

func _dentro(p: Vector3, volumes: Array) -> bool:
	for v in volumes:
		var l: Vector3 = (v[0] as Transform3D).affine_inverse() * p
		var m: Vector3 = (v[1] as Vector3) * 0.5
		if absf(l.x) <= m.x and absf(l.y) <= m.y and absf(l.z) <= m.z:
			return true
	return false

## Tira os triângulos com o centro dentro de algum volume. Devolve [malha nova, removidos].
func _filtrar_malha(m: ArrayMesh, volumes: Array) -> Array:
	var nova := ArrayMesh.new()
	var removidos := 0
	for s in m.get_surface_count():
		var arrays := m.surface_get_arrays(s)
		var fmt := m.surface_get_format(s)
		var vtx: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ind: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ind.is_empty():
			ind.resize(vtx.size())
			for i in vtx.size():
				ind[i] = i
		var ok := PackedInt32Array()
		for i in range(0, ind.size(), 3):
			var c := (vtx[ind[i]] + vtx[ind[i + 1]] + vtx[ind[i + 2]]) / 3.0
			if _dentro(c, volumes):
				removidos += 1
				continue
			ok.append(ind[i])
			ok.append(ind[i + 1])
			ok.append(ind[i + 2])
		if ok.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = ok
		var flags := fmt & ~(Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_INDEX)
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		nova.surface_set_name(nova.get_surface_count() - 1, m.surface_get_name(s))
	return [nova, removidos]

# ------------------------------------------------------------ 3) malhas do terreno/estradas
func _malhas() -> void:
	var r = Relevo.new()
	r.h = h
	r.river_level = rio
	r.splat = FileAccess.get_file_as_bytes(DIR + "splat.bin")
	r.road_mask = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	r.road_profiles = estradas
	r.bridges = pontes
	load("res://tools/yamato/gerar_malhas.gd").new().gerar(r, DIR)
	relatorio.append("MALHAS refeitas")
