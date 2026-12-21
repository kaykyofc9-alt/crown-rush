extends SceneTree
func _init() -> void:
	var r: Node3D = load("res://assets/ghost/ghost.fbx").instantiate()
	var mi: MeshInstance3D = r.get_child(0)
	var vs: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo := Vector3(INF, INF, INF); var hi := -lo
	for i in vs.size():
		vs[i] = mi.transform * vs[i]; lo = lo.min(vs[i]); hi = hi.max(vs[i])
	var H := hi.y - lo.y
	var cx := (lo.x + hi.x) * 0.5
	var ys := PackedFloat32Array(); var xmax := 0.0; var crotch := INF
	for p in vs:
		var x := (p.x - cx) / H; var y := (p.y - lo.y) / H
		if absf(x) > 0.25: ys.append(y)
		xmax = maxf(xmax, absf(x))
		if absf(x) < 0.012 and y > 0.35 and y < 0.6: crotch = minf(crotch, y)
	ys.sort()
	var ay := ys[ys.size() / 2]
	# largura da manga/braço ao longo de x: acha onde a espessura cai (punho)
	var perfil := {}
	for p in vs:
		var x := absf((p.x - cx) / H); var y := (p.y - lo.y) / H
		if x > 0.12 and absf(y - ay) < 0.08:
			var b := int(x * 100)
			if not perfil.has(b): perfil[b] = [INF, -INF]
			perfil[b][0] = minf(perfil[b][0], y); perfil[b][1] = maxf(perfil[b][1], y)
	var ks := perfil.keys(); ks.sort()
	var linha := ""
	for b in ks: linha += "%d:%.3f " % [b, (perfil[b][1] + perfil[b][0]) * 0.5]
	# linha do meio entre as pernas: menor y com malha em x=0 (abaixo disso é vão)
	var col := PackedFloat32Array()
	for p in vs:
		if absf((p.x - cx) / H) < 0.006 and absf(p.z) < 0.03: col.append((p.y - lo.y) / H)
	col.sort()
	print("coluna central: ", col.slice(0, 8))
	print("H=%.3f ay=%.3f xmax=%.3f virilha=%.3f" % [H, ay, xmax, crotch])
	print(linha)
	quit()
