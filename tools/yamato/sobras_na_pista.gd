extends SceneTree
## Acha (e, com --limpar, tira) pedaços soltos de construção em cima das pistas: triângulos
## entre 4 cm e 3 m acima do asfalto, fora das pontes. Só tira grupos pequenos (até 40
## triângulos, menores que 2,5 m, com até 1 m de altura); pisos planos e postes são só listados.
## Uso: godot --headless --path . -s res://tools/yamato/sobras_na_pista.gd [-- --limpar]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const ME := preload("res://tools/yamato/malha_estradas.gd")
const DIR := "res://maps/yamato/"

func _initialize() -> void:
	var limpar := "--limpar" in OS.get_cmdline_user_args()
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	var me = ME.new()
	me.preparar(e.estradas, func(_x, _z): return 0.0)
	var tiles := {}
	for est in e.estradas:
		for p in est.pts:
			tiles[Vector2i(floori((p.x + L.MAP_SIZE * 0.5) / 125.0), floori((p.z + L.MAP_SIZE * 0.5) / 125.0))] = true
	if "--so-19-11" in OS.get_cmdline_user_args():
		tiles = {Vector2i(19, 11): true}
	for t: Vector2i in tiles:
		for pref in ["construcoes/n_", "colisao/s_", "construcoes/f_"]:
			var arq: String = DIR + pref + "%02d_%02d.res" % [t.x, t.y]
			if ResourceLoader.exists(arq):
				_arquivo(arq, me, e.pontes, limpar)
	print("SOBRAS_FIM")
	quit()

func _na_pista(c: Vector3, me, pontes: Array) -> bool:
	for pt in pontes:
		if Geometry2D.get_closest_point_to_segment(Vector2(c.x, c.z), Vector2(pt.a.x, pt.a.z), Vector2(pt.b.x, pt.b.z)).distance_to(Vector2(c.x, c.z)) < float(pt.width) + 5.0:
			return false
	var t: float = me.teto(Vector2(c.x, c.z), -0.2)
	return t < INF and c.y > t + 0.04 and c.y < t + 3.0

func _arquivo(arq: String, me, pontes: Array, limpar: bool) -> void:
	var r: Resource = load(arq)
	var achados: Array = []       # [centro, chave]
	var malhas: Array = []
	if r is ConcavePolygonShape3D:
		malhas.append([r.get_faces(), PackedInt32Array()])
	else:
		for s in (r as ArrayMesh).get_surface_count():
			var a: Array = r.surface_get_arrays(s)
			malhas.append([a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()])
	for s in malhas.size():
		var v: PackedVector3Array = malhas[s][0]
		var ix: PackedInt32Array = malhas[s][1]
		var m := ix.size() if not ix.is_empty() else v.size()
		for i in range(0, m, 3):
			var c := (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0 if not ix.is_empty() else (v[i] + v[i + 1] + v[i + 2]) / 3.0
			if _na_pista(c, me, pontes):
				achados.append([c, s, i])
	var grupos: Array = []
	for a in achados:
		var g = null
		for q in grupos:
			if (q[0][0] as Vector3).distance_to(a[0]) < 2.5:
				g = q
		if g == null:
			grupos.append([a])
		else:
			g.append(a)
	var tirar := {}
	for g in grupos:
		var ab := AABB(g[0][0], Vector3.ZERO)
		for a in g:
			ab = ab.expand(a[0])
		var pequeno: bool = g.size() <= 40 and ab.get_longest_axis_size() < 2.5 and ab.size.y > 0.03 and ab.size.y < 1.0
		print("%s (%.1f, %.1f, %.1f) %d triângulos, %s %s" % [arq.get_file(), g[0][0].x, g[0][0].y, g[0][0].z, g.size(), str(ab.size.snappedf(0.1)), "" if pequeno else "(fica)"])
		if pequeno:
			for a in g:
				tirar[Vector2i(a[1], a[2])] = true
	if not limpar or tirar.is_empty():
		return
	if r is ConcavePolygonShape3D:
		var f: PackedVector3Array = r.get_faces()
		var out := PackedVector3Array()
		for i in range(0, f.size(), 3):
			if not tirar.has(Vector2i(0, i)):
				out.append_array([f[i], f[i + 1], f[i + 2]])
		r.set_faces(out)
		ResourceSaver.save(r, arq, ResourceSaver.FLAG_COMPRESS)
		return
	var nova := ArrayMesh.new()
	for s in (r as ArrayMesh).get_surface_count():
		var a: Array = r.surface_get_arrays(s)
		var ix: PackedInt32Array = malhas[s][1]
		if ix.is_empty():
			ix = PackedInt32Array(range((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
		var ok := PackedInt32Array()
		for i in range(0, ix.size(), 3):
			if not tirar.has(Vector2i(s, i)):
				ok.append_array([ix[i], ix[i + 1], ix[i + 2]])
		if ok.is_empty():
			continue
		a[Mesh.ARRAY_INDEX] = ok
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, r.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		nova.surface_set_name(nova.get_surface_count() - 1, r.surface_get_name(s))
		nova.surface_set_material(nova.get_surface_count() - 1, r.surface_get_material(s))
	ResourceSaver.save(nova, arq, ResourceSaver.FLAG_COMPRESS)
