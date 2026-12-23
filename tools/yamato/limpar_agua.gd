extends SceneTree
## Tira lajes/pisos de construção que ficaram dentro do rio (sobra das casas removidas).
## Uso: godot --headless --path . --script res://tools/yamato/limpar_agua.gd
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const TILE := 125.0
var n := L.GRID + 1
var h := PackedFloat32Array()
var rio := PackedFloat32Array()

func _initialize() -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	rio = FileAccess.get_file_as_bytes(DIR + "rio_nivel.bin").to_float32_array()
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var vols: Array = []
	for t in d.colisoes:
		var arr: PackedFloat32Array = d.colisoes[t]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 15):
			var xf := Transform3D(Basis(Vector3(arr[i], arr[i + 1], arr[i + 2]), Vector3(arr[i + 3], arr[i + 4], arr[i + 5]),
				Vector3(arr[i + 6], arr[i + 7], arr[i + 8])), Vector3(arr[i + 9], arr[i + 10], arr[i + 11]))
			var tam := Vector3(arr[i + 12], arr[i + 13], arr[i + 14])
			var o := xf.origin
			var perto_ponte := false
			for pt in e.pontes:
				var a := Vector2(pt.a.x, pt.a.z)
				var b := Vector2(pt.b.x, pt.b.z)
				if Geometry2D.get_closest_point_to_segment(Vector2(o.x, o.z), a, b).distance_to(Vector2(o.x, o.z)) < float(pt.width) * 0.5 + 4.0:
					perto_ponte = true
			var molhado := 0
			for sx in [-0.4, 0.0, 0.4]:
				for sz in [-0.4, 0.0, 0.4]:
					if agua(xf * Vector3(tam.x * sx, 0, tam.z * sz)):
						molhado += 1
			if not perto_ponte and molhado >= 7 and tam.y < 1.5:
				vols.append([xf, tam + Vector3(0.6, 0.6, 0.6)])
				print("laje na água em %s tamanho %s" % [str(o.snapped(Vector3.ONE)), str(tam.snapped(Vector3.ONE * 0.1))])
				continue
			out.append_array(arr.slice(i, i + 15))
		d.colisoes[t] = out
	var tri := 0
	# peças só visuais (alicerces) sobre a água do rio, longe das pontes
	for t: Vector2i in d.tiles:
		for pref in ["n", "f"]:
			var caminho := DIR + "construcoes/%s_%02d_%02d.res" % [pref, t.x, t.y]
			if not ResourceLoader.exists(caminho):
				continue
			var m: ArrayMesh = load(caminho)
			var r := _filtrar_agua(m, e.pontes)
			if r[1] > 0:
				tri += r[1]
				print("  %s: %d triângulos sobre o rio" % [caminho.get_file(), r[1]])
				ResourceSaver.save(r[0], caminho, ResourceSaver.FLAG_COMPRESS)
	for v in vols:
		var o: Vector3 = v[0].origin
		var t := Vector2i(floori((o.x + L.MAP_SIZE * 0.5) / TILE), floori((o.z + L.MAP_SIZE * 0.5) / TILE))
		for pref in ["n", "f"]:
			var caminho := DIR + "construcoes/%s_%02d_%02d.res" % [pref, t.x, t.y]
			if ResourceLoader.exists(caminho):
				var r := _filtrar(load(caminho), v)
				tri += r[1]
				if r[1] > 0:
					ResourceSaver.save(r[0], caminho, ResourceSaver.FLAG_COMPRESS)
	FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE).store_var(d)
	print("LIMPAR_FIM lajes=%d triângulos=%d" % [vols.size(), tri])
	quit()

func agua(p: Vector3) -> bool:
	var ix := clampi(roundi((p.x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((p.z + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var k := iz * n + ix
	return rio[k] > -100.0 and h[k] < rio[k] + 0.2

func _dentro(p: Vector3, v: Array) -> bool:
	var l: Vector3 = (v[0] as Transform3D).affine_inverse() * p
	var m: Vector3 = (v[1] as Vector3) * 0.5
	return absf(l.x) <= m.x and absf(l.y) <= m.y and absf(l.z) <= m.z

func _filtrar(m: ArrayMesh, v: Array) -> Array:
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
			if _dentro((vtx[ind[i]] + vtx[ind[i + 1]] + vtx[ind[i + 2]]) / 3.0, v):
				removidos += 1
				continue
			ok.append_array([ind[i], ind[i + 1], ind[i + 2]])
		if ok.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = ok
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		nova.surface_set_name(nova.get_surface_count() - 1, m.surface_get_name(s))
	return [nova, removidos]

func _filtrar_agua(m: ArrayMesh, pontes: Array) -> Array:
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
			var c := (vtx[ind[i]] + vtx[ind[i + 1]] + vtx[ind[i + 2]]) / 3.0
			if agua(c) and agua(vtx[ind[i]]) and agua(vtx[ind[i + 1]]) and agua(vtx[ind[i + 2]]) and not _na_ponte(c, pontes):
				removidos += 1
				continue
			ok.append_array([ind[i], ind[i + 1], ind[i + 2]])
		if ok.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = ok
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		nova.surface_set_name(nova.get_surface_count() - 1, m.surface_get_name(s))
	return [nova, removidos]

func _na_ponte(c: Vector3, pontes: Array) -> bool:
	for pt in pontes:
		var a := Vector2(pt.a.x, pt.a.z)
		var b := Vector2(pt.b.x, pt.b.z)
		if Geometry2D.get_closest_point_to_segment(Vector2(c.x, c.z), a, b).distance_to(Vector2(c.x, c.z)) < float(pt.width) * 0.5 + 5.0:
			return true
	return false
