extends SceneTree
## Tira as vidraças das malhas dos ladrilhos (superfície "vidro" de construcoes/n_X_Z.res) e
## grava cada uma como painel em maps/yamato/vidros.dat: o jogo as monta como vidro de verdade
## (colisão, quebra com tiro, golpe ou ao atravessar — scripts/destruicao/vidracas.gd).
## Cada painel vem em dois retângulos (frente e verso): fica um só.
## Uso: godot --headless --path . --script res://tools/yamato/extrair_vidros.gd [-- seco]
const DIR := "res://maps/yamato/"

func _init() -> void:
	var seco := "seco" in OS.get_cmdline_user_args()
	var saida := {}
	var total := 0
	var fora := 0
	# só os ladrilhos em uso: a pasta ainda tem arquivos do mapa antigo de 4 km
	var usados: Array = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var().tiles
	var d := DirAccess.open(DIR + "construcoes")
	for f in d.get_files():
		if not f.begins_with("n_") or not f.ends_with(".res"):
			continue
		if not Vector2i(f.substr(2, 2).to_int(), f.substr(5, 2).to_int()) in usados:
			continue
		var m: ArrayMesh = load(DIR + "construcoes/" + f)
		var sv := -1
		for s in m.get_surface_count():
			if m.surface_get_name(s) == "vidro":
				sv = s
		if sv < 0:
			continue
		var a := m.surface_get_arrays(sv)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var vistos := {}
		var lista := PackedFloat32Array()
		var resto := PackedInt32Array()   # triângulos que não formam retângulo: ficam na malha
		for q in range(0, idx.size(), 6):
			var ok := q + 5 < idx.size() and idx[q + 3] == idx[q] and idx[q + 4] == idx[q + 2]
			var p0 := v[idx[q]]
			var p1 := v[idx[q + 1]] if ok else Vector3.ZERO
			var p2 := v[idx[q + 2]] if ok else Vector3.ZERO
			var p3 := v[idx[q + 5]] if ok else Vector3.ZERO
			var ex := p1 - p0
			var ey := p3 - p0
			if ok:
				ok = ex.length() > 0.05 and ey.length() > 0.05 and absf(ex.normalized().dot(ey.normalized())) < 0.02 \
					and (p0 + p2).distance_to(p1 + p3) < 0.02
			if not ok:
				for k in range(q, mini(q + 6, idx.size())):
					resto.append(idx[k])
				fora += 1
				continue
			var centro := (p0 + p2) * 0.5
			var chave := centro.snapped(Vector3.ONE * 0.02)
			if vistos.has(chave):
				continue
			vistos[chave] = true
			var bx := ex.normalized()
			var by := ey.normalized()
			var bz := bx.cross(by).normalized()
			lista.append_array([bx.x, bx.y, bx.z, by.x, by.y, by.z, bz.x, bz.y, bz.z,
				centro.x, centro.y, centro.z, ex.length(), ey.length()])
		var t := Vector2i(f.substr(2, 2).to_int(), f.substr(5, 2).to_int())
		saida[t] = lista
		total += lista.size() / 14
		if seco:
			continue
		# regrava o ladrilho sem os painéis (as outras superfícies são copiadas como estão)
		var nova := ArrayMesh.new()
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			if s == sv:
				if resto.is_empty():
					continue
				arr[Mesh.ARRAY_INDEX] = resto
			nova.add_surface_from_arrays(m.surface_get_primitive_type(s), arr)
			nova.surface_set_name(nova.get_surface_count() - 1, m.surface_get_name(s))
		ResourceSaver.save(nova, DIR + "construcoes/" + f, ResourceSaver.FLAG_COMPRESS)
	print("VIDROS ladrilhos=%d paineis=%d quads_fora=%d" % [saida.size(), total, fora])
	if not seco:
		var fa := FileAccess.open(DIR + "vidros.dat", FileAccess.WRITE)
		fa.store_var(saida)
		fa.close()
	quit()
