extends SceneTree
## Tira tudo o que é construção dentro de um retângulo do mapa Yamatō: triângulos dos
## ladrilhos perto/longe (n_/f_), faces da colisão (s_), vidraças, loot, enfeites, carros
## e o registro em "locais". Uso (sobra de casa dentro do rio, por exemplo):
##   godot --headless --path . --script res://tools/yamato/remover_area.gd -- x0,z0,x1,z1 [y_min]
## Só o centro do triângulo conta, então peças vizinhas que encostam na borda ficam.

const DIR := "res://maps/yamato/"
const TILE := 125.0

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("uso: -- x0,z0,x1,z1 [y_min]")
		quit(1)
		return
	var v := args[0].split(",")
	var area := Rect2(Vector2(float(v[0]), float(v[1])), Vector2.ZERO).expand(Vector2(float(v[2]), float(v[3])))
	var y_min := float(args[1]) if args.size() > 1 else -INF
	var tiros := 0
	var t0 := Vector2i(int((area.position.x + 1500.0) / TILE), int((area.position.y + 1500.0) / TILE))
	var t1 := Vector2i(int((area.end.x + 1500.0) / TILE), int((area.end.y + 1500.0) / TILE))
	for tx in range(t0.x, t1.x + 1):
		for tz in range(t0.y, t1.y + 1):
			for prefixo in ["n_", "f_"]:
				var caminho := DIR + "construcoes/%s%02d_%02d.res" % [prefixo, tx, tz]
				if FileAccess.file_exists(caminho):
					tiros += _filtrar_malha(caminho, area, y_min)
			var col := DIR + "colisao/s_%02d_%02d.res" % [tx, tz]
			if FileAccess.file_exists(col):
				var forma: ConcavePolygonShape3D = load(col)
				var fc := forma.get_faces()
				var novo := PackedVector3Array()
				for t in range(0, fc.size(), 3):
					var m := (fc[t] + fc[t + 1] + fc[t + 2]) / 3.0
					if area.has_point(Vector2(m.x, m.z)) and m.y >= y_min:
						continue
					novo.append(fc[t]); novo.append(fc[t + 1]); novo.append(fc[t + 2])
				print("colisão %s: %d -> %d faces" % [col.get_file(), fc.size() / 3, novo.size() / 3])
				forma.set_faces(novo)
				ResourceSaver.save(forma, col, ResourceSaver.FLAG_COMPRESS)
	# dados soltos
	var f := FileAccess.open(DIR + "construcoes.dat", FileAccess.READ)
	var d: Dictionary = f.get_var()
	f.close()
	var loot := PackedVector3Array()
	for p in d.loot:
		if not area.has_point(Vector2(p.x, p.z)):
			loot.append(p)
	print("loot: %d -> %d" % [d.loot.size(), loot.size()])
	d.loot = loot
	for esp in d.decor:
		var a: PackedFloat32Array = d.decor[esp]
		var b := PackedFloat32Array()
		for i in range(0, a.size(), 6):
			if not area.has_point(Vector2(a[i], a[i + 2])):
				b.append_array(a.slice(i, i + 6))
		if b.size() != a.size():
			print("enfeite %s: %d -> %d" % [esp, a.size() / 6, b.size() / 6])
		d.decor[esp] = b
	var cs: PackedFloat32Array = d.carros
	var cs2 := PackedFloat32Array()
	for i in range(0, cs.size(), 7):
		if not area.has_point(Vector2(cs[i], cs[i + 2])):
			cs2.append_array(cs.slice(i, i + 7))
	d.carros = cs2
	if d.has("locais"):
		var ls: Array = []
		for l in d.locais:
			var c = l.get("centro", l.get("pos", null)) if l is Dictionary else null
			var c2 := Vector2.INF
			if c is Vector2:
				c2 = c
			elif c is Vector3:
				c2 = Vector2(c.x, c.z)
			if c2 != Vector2.INF and area.has_point(c2):
				print("local tirado: ", l.get("id", l.get("tipo", "?")))
				continue
			ls.append(l)
		d.locais = ls
	f = FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE)
	f.store_var(d)
	f.close()
	var vid := DIR + "vidros.dat"
	if FileAccess.file_exists(vid):
		var fv := FileAccess.open(vid, FileAccess.READ)
		var vd = fv.get_var()
		fv.close()
		if vd is Dictionary:
			var mudou := 0
			for k in vd:
				var a2 = vd[k]
				if not a2 is PackedFloat32Array:
					continue
				var b2 := PackedFloat32Array()
				for i in range(0, a2.size(), 14):
					var o := Vector3(a2[i + 9], a2[i + 10], a2[i + 11])
					if area.has_point(Vector2(o.x, o.z)) and o.y >= y_min:
						mudou += 1
						continue
					b2.append_array(a2.slice(i, i + 14))
				vd[k] = b2
			if mudou:
				fv = FileAccess.open(vid, FileAccess.WRITE)
				fv.store_var(vd)
				fv.close()
				print("vidraças tiradas: ", mudou)
	print("REMOVER_AREA_FIM triângulos=%d" % tiros)
	quit()

func _filtrar_malha(caminho: String, area: Rect2, y_min: float) -> int:
	var m: ArrayMesh = load(caminho)
	var nova := ArrayMesh.new()
	var tirados := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix = arr[Mesh.ARRAY_INDEX]
		var tem_ix: bool = ix != null and ix.size() > 0
		if not tem_ix:
			ix = PackedInt32Array(range(vs.size()))
		var novo := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			var c := (vs[ix[t]] + vs[ix[t + 1]] + vs[ix[t + 2]]) / 3.0
			if area.has_point(Vector2(c.x, c.z)) and c.y >= y_min:
				tirados += 1
				continue
			novo.append(ix[t]); novo.append(ix[t + 1]); novo.append(ix[t + 2])
		if novo.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = novo
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		nova.surface_set_name(nova.get_surface_count() - 1, m.surface_get_name(s))
	if tirados:
		ResourceSaver.save(nova, caminho, ResourceSaver.FLAG_COMPRESS)
		print("%s: %d triângulos tirados" % [caminho.get_file(), tirados])
	return tirados
