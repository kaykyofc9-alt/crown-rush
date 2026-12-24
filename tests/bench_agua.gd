extends Node
## FPS olhando para a água, em lugares fixos. Serve em versões antigas do jogo também
## (não usa nada do sistema novo), para comparar antes e depois.
## Com --nadadores=N põe N personagens nadando na frente da câmera (só versão nova).
## Uso: godot --path . res://tests/bench_agua.tscn -- --sem-espera --quality=1 --livre --ciclo=0
var m: MatchController

func _ready() -> void:
	var nad := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			Settings.quality = int(a.split("=")[1])
			Settings.apply()
		if a.begins_with("--nadadores="):
			nad = Array(a.split("=")[1].split(","))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.set_physics_process(false)
	var cam := Camera3D.new()
	cam.far = 2500.0
	add_child(cam)
	if nad.is_empty():
		for c: Array in [["mar", Vector3(1300, 4, -63), Vector3(1500, 0, 100)], ["costa", Vector3(1330, 9, -63), Vector3(1000, 0, 0)],
				["lago", Vector3(-62, 8, 95), Vector3(-200, 3, 160)], ["pantano", Vector3(-538, 7, 1010), Vector3(-600, 3, 960)]]:
			await _medir(cam, c[0], c[1], c[2])
	else:
		var o := Vector3(1337, -1.44, -63)
		for n: String in nad:
			for i in int(n):
				var x: Actor = m.actors[i]
				x.state = Actor.State.GROUND
				x.visible = true
				x.process_mode = Node.PROCESS_MODE_INHERIT
				x.global_position = o + Vector3((i % 8) * 2.2, 0, (i / 8) * 2.2)
				x.input.move = Vector2(0, 1)
				x.input.sprint = true
				x.yaw = i * 0.7
			await _medir(cam, "nadadores_" + n, o + Vector3(-9, 7, -6), o + Vector3(8, 0, 7))
	print("BENCH_FIM")
	get_tree().quit()

func _medir(cam: Camera3D, nome: String, de: Vector3, para: Vector3) -> void:
	cam.global_position = de
	cam.look_at(para)
	cam.make_current()
	await get_tree().create_timer(2.5).timeout
	var t: Array[float] = []
	var ini := Time.get_ticks_usec()
	var ant := ini
	while ant - ini < 5000000:
		await get_tree().process_frame
		var g := Time.get_ticks_usec()
		t.append((g - ant) / 1000.0)
		ant = g
	t.sort()
	print("BENCH %s fps=%.1f p99=%.1f ms draw=%d tri=%d" % [nome, t.size() / 5.0, t[int(t.size() * 0.99)],
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
