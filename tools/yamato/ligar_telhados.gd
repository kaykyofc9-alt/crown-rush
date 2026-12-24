extends SceneTree
## Liga dois telhados que ficaram soltos no ar em construir_expansao.gd: as 5 chapas do hangar
## do aeroporto passam a formar um arco apoiado nas paredes e o telhadinho do mirante da Vila
## Tropical ganha colunas. Só mexe nessas peças (malha de perto, de longe e colisão).
## Rodar uma vez: godot --headless --path . --script res://tools/yamato/ligar_telhados.gd
const DIR := "res://maps/yamato/"
const HANGAR := AABB(Vector3(-626, 40.5, 498), Vector3(38, 6, 46))
const MIRANTE := Vector3(-797, 32, -342)

var troca := {}     # posição antiga -> nova (vértices das chapas)
var giro := {}      # posição antiga -> base que gira a normal

func _init() -> void:
	var chapas := {}
	var arqs: Array[String] = []
	for t in [Vector2i(6, 16), Vector2i(7, 16), Vector2i(7, 15), Vector2i(6, 15)]:
		arqs.append("%02d_%02d.res" % [t.x, t.y])
	for a in arqs:
		if ResourceLoader.exists(DIR + "construcoes/n_" + a):
			_achar(load(DIR + "construcoes/n_" + a), chapas)
	print("chapas do hangar: ", chapas.size())
	if chapas.size() != 5:
		print("TELHADOS_FIM falha: esperava 5 chapas (já foi rodado?)")
		quit(1)
		return
	var cx: Array = chapas.values()
	cx.sort_custom(func(p: Array, q: Array) -> bool: return p[0].x < q[0].x)
	var meio: Vector3 = cx[2][0]
	var parede := meio.y - 5.0          # topo das paredes (o arco sobe 5 m)
	for k in 5:
		var a0 := PI * k / 5.0
		var a1 := PI * (k + 1) / 5.0
		var p0 := Vector3(meio.x - cos(a0) * 13.3, parede + sin(a0) * 5.0, meio.z)
		var p1 := Vector3(meio.x - cos(a1) * 13.3, parede + sin(a1) * 5.0, meio.z)
		var tang := (p1 - p0).normalized()
		var norm := Vector3(-tang.y, tang.x, 0)
		var c: Vector3 = cx[k][0]
		var esc := (p0.distance_to(p1) + 0.5) / 8.4
		for v: Vector3 in cx[k][1]:
			var r := v - c
			troca[_k(v)] = (p0 + p1) * 0.5 + tang * r.x * esc + norm * r.y + Vector3(0, 0, r.z)
			giro[_k(v)] = Basis(tang, norm, Vector3(0, 0, 1))
	for a in arqs:
		for pre in ["n_", "f_"]:
			var cam: String = DIR + "construcoes/" + pre + a
			if ResourceLoader.exists(cam):
				_mover_malha(cam)
		_mover_colisao(DIR + "colisao/s_" + a)
	_mirante()
	print("TELHADOS_FIM ok")
	quit()

static func _k(v: Vector3) -> Vector3i:
	return Vector3i((v * 50.0).round())

## Peças do hangar que são chapa do teto: 41 m de comprimento, 0,5 de espessura, acima da parede.
func _achar(m: Mesh, saida: Dictionary) -> void:
	# agrupamento pelas próprias caixas: cada chapa é um conjunto de triângulos ligados
	for s in m.get_surface_count():
		var ar := m.surface_get_arrays(s)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
		var pai := {}
		for i in range(0, ix.size(), 3):
			var ks := [_k(vs[ix[i]]), _k(vs[ix[i + 1]]), _k(vs[ix[i + 2]])]
			if not (HANGAR.has_point(vs[ix[i]]) and HANGAR.has_point(vs[ix[i + 1]]) and HANGAR.has_point(vs[ix[i + 2]])):
				continue
			for q in ks:
				if not pai.has(q):
					pai[q] = q
			for j in [1, 2]:
				pai[_raiz(pai, ks[j])] = _raiz(pai, ks[0])
		var gr := {}
		for q in pai:
			var r = _raiz(pai, q)
			if not gr.has(r):
				gr[r] = []
			gr[r].append(Vector3(q) / 50.0)
		for r in gr:
			var ab := AABB(gr[r][0], Vector3.ZERO)
			for v in gr[r]:
				ab = ab.expand(v)
			if absf(ab.size.z - 41.0) < 0.3 and absf(ab.size.y - 0.5) < 0.1 and absf(ab.size.x - 8.4) < 0.3:
				saida[r] = [ab.get_center(), gr[r]]

static func _raiz(pai: Dictionary, q: Variant) -> Variant:
	while pai[q] != q:
		q = pai[q]
	return q

func _regravar(m: ArrayMesh, novos: Dictionary, cam: String) -> void:
	var nova := ArrayMesh.new()
	for s in m.get_surface_count():
		nova.add_surface_from_arrays(m.surface_get_primitive_type(s), novos.get(s, m.surface_get_arrays(s)), [], {}, m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		nova.surface_set_name(s, m.surface_get_name(s))
		nova.surface_set_material(s, m.surface_get_material(s))
	print("gravou %s: %d" % [cam.get_file(), ResourceSaver.save(nova, cam, ResourceSaver.FLAG_COMPRESS)])

func _mover_malha(cam: String) -> void:
	var m: ArrayMesh = load(cam)
	var novos := {}
	for s in m.get_surface_count():
		var ar := m.surface_get_arrays(s)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		var n := 0
		for i in vs.size():
			var q := _k(vs[i])
			if troca.has(q):
				ns[i] = (giro[q] as Basis) * ns[i]
				vs[i] = troca[q]
				n += 1
		if n > 0:
			ar[Mesh.ARRAY_VERTEX] = vs
			ar[Mesh.ARRAY_NORMAL] = ns
			novos[s] = ar
			print("  %s superfície %d: %d vértices" % [cam.get_file(), s, n])
	if not novos.is_empty():
		_regravar(m, novos, cam)

func _mover_colisao(cam: String) -> void:
	if not ResourceLoader.exists(cam):
		return
	var f := load(cam) as ConcavePolygonShape3D
	if f == null:
		return
	var fs := f.get_faces()
	var n := 0
	for i in fs.size():
		var q := _k(fs[i])
		if troca.has(q):
			fs[i] = troca[q]
			n += 1
	if n > 0:
		f.set_faces(fs)
		print("  %s: %d vértices, gravou %d" % [cam.get_file(), n, ResourceSaver.save(f, cam, ResourceSaver.FLAG_COMPRESS)])

func _mirante() -> void:
	var t := Vector2i(((Vector2(MIRANTE.x, MIRANTE.z) + Vector2.ONE * 1500.0) / 125.0).floor())
	var cam := DIR + "construcoes/n_%02d_%02d.res" % [t.x, t.y]
	var m: ArrayMesh = load(cam)
	for s in m.get_surface_count():
		if m.surface_get_name(s) != "madeira":
			continue
		var ar := m.surface_get_arrays(s)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
		# o telhado: 4 triângulos com a ponta no centro
		var ponta := Vector3.INF
		var cantos := {}
		for i in range(0, ix.size(), 3):
			var c := (vs[ix[i]] + vs[ix[i + 1]] + vs[ix[i + 2]]) / 3.0
			if Vector2(c.x - MIRANTE.x, c.z - MIRANTE.z).length() < 6.0 and c.y > MIRANTE.y - 0.3:
				for j in 3:
					var v := vs[ix[i + j]]
					if v.y > MIRANTE.y + 1.5:
						ponta = v
					else:
						cantos[_k(v)] = v
		print("mirante: ponta ", ponta, " cantos ", cantos.values())
		if cantos.size() != 4:
			print("mirante não encontrado")
			return
		var cs: Array = cantos.values()
		var base: float = cs[0].y
		var centro := Vector3(ponta.x, 0, ponta.z)
		cs.sort_custom(func(p: Vector3, q: Vector3) -> bool: return atan2(p.z - centro.z, p.x - centro.x) < atan2(q.z - centro.z, q.x - centro.x))
		var modelo := -1
		for i in vs.size():
			if vs[i].distance_to(centro + Vector3.UP * (base - 2.2)) < 6.0 and vs[i].y < base - 3.0:
				modelo = i        # cor da madeira das colunas de baixo
		var novas := []       # [a, b, c, normal, vértice de quem copiar cor/uv]
		var telha := -1
		for i in vs.size():
			if vs[i].is_equal_approx(ponta):
				telha = i
		for k in 4:
			# forro: o telhado só tinha a face de cima, de baixo ele sumia
			var a: Vector3 = cs[k]
			var b: Vector3 = cs[(k + 1) % 4]
			var nb := -((b - a).cross(ponta - a)).normalized()
			if nb.y > 0.0:
				nb = -nb
			novas.append([a, b, ponta, nb, telha])
			# coluna no meio de cada lado do quadrado, em cima das colunas de baixo
			var u := ((a + b) * 0.5 - Vector3(centro.x, base, centro.z)).normalized()
			var p := centro + Vector3(u.x, 0, u.z) * 2.2 * sqrt(2.0)
			var e1 := (b - a).normalized().rotated(Vector3.UP, PI / 4.0) * 0.12
			var e2 := e1.rotated(Vector3.UP, PI / 2.0)
			var y0 := base - 2.25
			var y1 := base + 0.3
			var qd := [p + e1 + e2, p + e1 - e2, p - e1 - e2, p - e1 + e2]
			for j in 4:
				var g: Vector3 = qd[j]
				var h: Vector3 = qd[(j + 1) % 4]
				var no := ((g + h) * 0.5 - p).normalized()
				var gb := Vector3(g.x, y0, g.z)
				var gt := Vector3(g.x, y1, g.z)
				var hb := Vector3(h.x, y0, h.z)
				var ht := Vector3(h.x, y1, h.z)
				novas.append([gb, hb, ht, no, modelo])
				novas.append([gb, ht, gt, no, modelo])
		var faces := PackedVector3Array()
		for f in novas:
			var tri := [f[0], f[1], f[2]]
			# Godot: frente = sentido horário visto de fora
			if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).dot(f[3]) > 0.0:
				tri = [f[0], f[2], f[1]]
			for v: Vector3 in tri:
				ix.append((ar[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
				faces.append(v)
				_copiar(ar, f[4], v, f[3])
		ar[Mesh.ARRAY_INDEX] = ix
		_regravar(m, {s: ar}, cam)
		var cc := DIR + "colisao/s_%02d_%02d.res" % [t.x, t.y]
		var fo := load(cc) as ConcavePolygonShape3D
		var fs := fo.get_faces()
		fs.append_array(faces.slice(0))
		fo.set_faces(fs)
		print("colisão do mirante: %d" % ResourceSaver.save(fo, cc, ResourceSaver.FLAG_COMPRESS))
		return

## Acrescenta um vértice copiando cor/uv de outro.
func _copiar(ar: Array, de: int, v: Vector3, n: Vector3) -> void:
	var total: int = ar[Mesh.ARRAY_VERTEX].size()
	for c in ar.size():
		if ar[c] == null or c == Mesh.ARRAY_INDEX:
			continue
		var a = ar[c]
		if c == Mesh.ARRAY_VERTEX:
			a.append(v)
		elif c == Mesh.ARRAY_NORMAL:
			a.append(n)
		else:
			var por: int = a.size() / total
			for j in por:
				a.append(a[de * por + j])
		ar[c] = a
