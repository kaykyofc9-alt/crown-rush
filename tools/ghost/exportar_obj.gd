extends SceneTree
## Exporta o Ghost do Tripo como OBJ em pé (1,8 m) + MTL + PNG para o Auto-Rigger do Mixamo.
## Uso: godot --headless --path . --script res://tools/ghost/exportar_obj.gd -- <pasta_saida>
func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var r: Node3D = load("res://assets/ghost/ghost.fbx").instantiate()
	var mi: MeshInstance3D = r.get_child(0)
	var a := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	# opcional: simplifica (2º argumento = máximo de triângulos) usando os LODs do Godot
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
		im.generate_lods(60.0, 180.0, [])
		for l in im.get_surface_lod_count(0):
			var li := im.get_surface_lod_indices(0, l)
			print("lod %d: %d tris" % [l, li.size() / 3])
			if li.size() / 3 <= int(args[1]):
				ix = li
				break
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in vs.size():
		vs[i] = mi.transform * vs[i]
		lo = lo.min(vs[i]); hi = hi.max(vs[i])
	var k := 180.0 / (hi.y - lo.y)   # centímetros, como o Mixamo espera
	# solda vértices pela posição (o Tripo duplica nas emendas de UV): o Auto-Rigger
	# precisa da malha contínua. UV e normal continuam por canto (índices separados no OBJ).
	var idx_pos := PackedInt32Array()
	idx_pos.resize(vs.size())
	var mapa := {}
	var unicos := PackedVector3Array()
	for i in vs.size():
		var q := Vector3i(roundi(vs[i].x * 20000.0), roundi(vs[i].y * 20000.0), roundi(vs[i].z * 20000.0))
		if not mapa.has(q):
			mapa[q] = unicos.size()
			unicos.append(vs[i])
		idx_pos[i] = mapa[q]
	var f := FileAccess.open(out + "/ghost.obj", FileAccess.WRITE)
	f.store_line("mtllib ghost.mtl")
	for p in unicos:
		f.store_line("v %.5f %.5f %.5f" % [(p.x - (lo.x + hi.x) * 0.5) * k, (p.y - lo.y) * k, p.z * k])
	for t in uv:
		f.store_line("vt %.6f %.6f" % [t.x, 1.0 - t.y])
	for n in ns:
		var m := (mi.transform.basis * n).normalized()
		f.store_line("vn %.5f %.5f %.5f" % [m.x, m.y, m.z])
	f.store_line("usemtl ghost")
	for i in range(0, ix.size(), 3):
		# Godot usa ordem horária; OBJ anti-horária
		var c := [ix[i], ix[i + 2], ix[i + 1]]
		f.store_line("f %d/%d/%d %d/%d/%d %d/%d/%d" % [idx_pos[c[0]] + 1, c[0] + 1, c[0] + 1, idx_pos[c[1]] + 1, c[1] + 1, c[1] + 1, idx_pos[c[2]] + 1, c[2] + 1, c[2] + 1])
	f.close()
	print("soldados: %d -> %d vértices" % [vs.size(), unicos.size()])
	var m := FileAccess.open(out + "/ghost.mtl", FileAccess.WRITE)
	m.store_line("newmtl ghost\nKd 1 1 1\nmap_Kd ghost.png")
	m.close()
	var mat: StandardMaterial3D = mi.mesh.surface_get_material(0)
	var img: Image = mat.albedo_texture.get_image()
	if img.is_compressed():
		img.decompress()
	img.save_png(out + "/ghost.png")
	print("OBJ_OK ", vs.size(), " ", ix.size() / 3)
	quit()
