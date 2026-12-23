extends Node
## Mede o peso do desenho na sala de espera: total e quanto cada grupo de nós custa
## (esconde um por vez e lê triângulos/draw calls). Uso: medir_sala.tscn -- [--quality=N]
var _m: MatchController

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			Settings.quality = int(a.split("=")[1])
			Settings.apply()
	Settings.force_touch = true
	_m = load("res://scenes/match.tscn").instantiate()
	add_child(_m)
	_rodar()

func _process(_d: float) -> void:
	if _m and _m.get("sala") != null and not "--chao" in OS.get_cmdline_user_args():
		_m.espera_restante = 999.0

func _ler() -> Vector2:
	for i in 4:
		await RenderingServer.frame_post_draw
	return Vector2(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func _rodar() -> void:
	while _m.get("sala") == null:
		await get_tree().process_frame
	if "--chao" in OS.get_cmdline_user_args():
		while _m.sala != null or _m.player.state != 3:
			await get_tree().process_frame
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--ponto="):
				var xz := a.split("=")[1].split(",")
				var x := float(xz[0])
				var z := float(xz[1])
				_m.autopilot = false
				_m.player.global_position = Vector3(x, _m.island.height_at(x, z) + 1.0, z)
				_m.player.reset_physics_interpolation()
		await get_tree().create_timer(20.0).timeout
		get_tree().paused = false
		_m.process_mode = Node.PROCESS_MODE_DISABLED   # congela a cena para medir
	else:
		await get_tree().create_timer(8.0).timeout
	var base: Vector2 = await _ler()
	print("SALA total prim=%dk draw=%d cam=%s far=%.0f" % [base.x / 1000, base.y, _m.rig.camera.global_position, _m.rig.camera.far])
	var grupos: Array[Node] = []
	for c in _m.get_children():
		grupos.append(c)
	var fila: Array[Node] = [_m.island, _m.island._content]
	while not fila.is_empty():
		var n: Node = fila.pop_front()
		for c in n.get_children():
			if c.get_child_count() > 0 and grupos.size() < 400 and c.get_child_count() < 40:
				fila.append(c)
			grupos.append(c)
	for g in (grupos if not "--so-veg" in OS.get_cmdline_user_args() else []):
		if not (g is Node3D) or not (g as Node3D).visible:
			continue
		var antes: Vector2 = await _ler()
		(g as Node3D).visible = false
		var v: Vector2 = await _ler()
		(g as Node3D).visible = true
		var dp := antes.x - v.x
		if dp > 5000 or antes.y - v.y > 8:
			var nome := str(_m.get_path_to(g))
			if g.get_script():
				nome += " [" + (g.get_script() as Script).resource_path.get_file() + "]"
			print("  %-70s prim=%5dk draw=%3d filhos=%d" % [nome, dp / 1000, antes.y - v.y, g.get_child_count()])
	var veg: Node = _m.island._content.vegetacao
	for pref in ["Longe_", "Cel_"]:
		var antes: Vector2 = await _ler()
		var lista: Array[Node3D] = []
		for c in veg.get_children():
			if c.name.begins_with(pref) and (c as Node3D).visible:
				lista.append(c)
				(c as Node3D).visible = false
		var v: Vector2 = await _ler()
		for c in lista:
			c.visible = true
		print("  VEG %s n=%d prim=%dk draw=%d" % [pref, lista.size(), (antes.x - v.x) / 1000, antes.y - v.y])
	for c in veg.get_children():
		if c.name.begins_with("Longe_") and c is MultiMeshInstance3D:
			var mm: MultiMesh = c.multimesh
			var tri := 0
			for si in mm.mesh.get_surface_count():
				var arr := mm.mesh.surface_get_arrays(si)
				tri += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
			print("  LONGE %s inst=%d tri=%d total=%dk" % [c.name, mm.instance_count, tri, mm.instance_count * tri / 1000])
	# malhas do jogador (triângulos por malha)
	for mi in _m.player.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null or not (mi as MeshInstance3D).is_visible_in_tree():
			continue
		var t := 0
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			t += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
		print("  JOGADOR %s tri=%d sombra=%d" % [_m.player.get_path_to(mi), t, (mi as MeshInstance3D).cast_shadow])
	print("MEDIR_SALA_FIM")
	get_tree().quit(0)
