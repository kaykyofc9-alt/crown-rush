extends SceneTree
## Casas japonesas de dois andares (escada de 1,65 m): as vigas do teto do térreo cruzavam o
## vão da escada e a cabeça batia no meio da subida. Encurta as vigas até a borda do vão nas
## malhas já prontas (o gerador arquitetura_japonesa.gd já faz certo). Pode rodar de novo.
## Depois: gerar_colisao_visual.gd -- --ladrilhos=i/n
## Uso: godot --headless --path . --script res://tools/yamato/cortar_vigas_escada.gd
const DIR := "res://maps/yamato/"

func _init() -> void:
	var lances := []
	var cols: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var().colisoes
	for t in cols:
		var a: PackedFloat32Array = cols[t]
		for i in range(0, a.size(), 15):
			if absf(a[i + 12] - 1.65) > 0.01 or absf(a[i + 13] - 0.22) > 0.01 or a[i + 4] > 0.93:
				continue
			var b := Basis(Vector3(a[i], a[i + 1], a[i + 2]), Vector3(a[i + 3], a[i + 4], a[i + 5]), Vector3(a[i + 6], a[i + 7], a[i + 8]))
			var c := Vector3(a[i + 9], a[i + 10], a[i + 11]) + b.y * 0.11
			var u := b.z * a[i + 14] * 0.5
			if u.y < 0.0:
				u = -u
			lances.append([c - u, c + u])
	var total := 0
	for arq in DirAccess.get_files_at(DIR + "construcoes"):
		if not arq.begins_with("n_") or not arq.ends_with(".res"):
			continue
		var m: ArrayMesh = load(DIR + "construcoes/" + arq)
		var ab := m.get_aabb().grow(1.0)
		var perto := lances.filter(func(e: Array) -> bool: return ab.has_point(e[0]))
		if perto.is_empty():
			continue
		var nova := ArrayMesh.new()
		var mexeu := 0
		for s in m.get_surface_count():
			var ar := m.surface_get_arrays(s)
			if m.surface_get_name(s) == "madeira":
				var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
				for i in v.size():
					for e: Array in perto:
						var r: Vector3 = v[i] - e[0]
						if r.y < 2.8 or r.y > 3.08 or r.length_squared() > 80.0:
							continue
						var d: Vector3 = e[1] - e[0]
						var h := Vector3(d.x, 0, d.z)
						var comp := h.length()
						h /= comp
						var lat := Vector3(-h.z, 0, h.x)
						var t := r.dot(h) / comp
						if absf(r.dot(lat) - 1.45) < 0.03 and (absf(t - 0.5) < 0.04 or absf(t - 0.947) < 0.04 or absf(t - 0.053) < 0.04):
							v[i] -= lat * (r.dot(lat) + 0.9)
							mexeu += 1
				ar[Mesh.ARRAY_VERTEX] = v
			nova.add_surface_from_arrays(m.surface_get_primitive_type(s), ar, [], {}, m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			nova.surface_set_name(s, m.surface_get_name(s))
			nova.surface_set_material(s, m.surface_get_material(s))
		if mexeu > 0:
			total += mexeu
			print("VIGAS %s: %d vértices, erro=%d" % [arq, mexeu, ResourceSaver.save(nova, DIR + "construcoes/" + arq, ResourceSaver.FLAG_COMPRESS)])
	print("VIGAS_FIM lances=%d vértices=%d" % [lances.size(), total])
	quit()
