extends Node
## Benchmark de render em pontos fixos: põe o jogador no chão, câmera do jogo olhando ao
## longo do lugar, espera carregar e mede FPS, draw calls e primitivas (sombras incluídas).
## Uso: godot --path . res://tests/bench_render.tscn -- --sem-espera [--quality=1]
const L := preload("res://scripts/yamato/yamato_layout.gd")
var m: MatchController

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			Settings.quality = int(a.split("=")[1])
			Settings.apply()
	if "--livre" in OS.get_cmdline_user_args():      # sem trava de FPS: mostra a folga de verdade
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var p := m.player
	var b := L.BAIRRO_RECT
	var k := L.poi_position("kyoto")
	var pontos := [
		["hanami_centro", Vector2(b.get_center().x, b.get_center().y), 0.3],
		["hanami_avenida", Vector2(b.position.x + 40.0, b.get_center().y), -PI * 0.5],
		["kyoto", k, 0.8],
		["campo", L.poi_position("kyoto") + Vector2(-420, 60), 2.0],
	]
	var soma_fps := 0.0
	for pt in pontos:
		var xz: Vector2 = pt[1]
		p.state = Actor.State.GROUND
		p.visible = true
		p.global_position = Vector3(xz.x, m.island.height_at(xz.x, xz.y) + 1.0, xz.y)
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		m.rig.follow_actor(p)
		m.rig.yaw = pt[2]
		m.rig.pitch = -0.12
		await get_tree().create_timer(4.0).timeout   # carrega o detalhe perto
		var quadros := 0
		var prim := 0.0
		var draw := 0.0
		var gpu := 0.0
		var ts: Array[float] = []
		var ant := Time.get_ticks_usec()
		var t0 := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t0 < 2000000:
			await get_tree().process_frame
			quadros += 1
			ts.append((Time.get_ticks_usec() - ant) / 1000.0)
			ant = Time.get_ticks_usec()
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
			prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var fps := quadros / 2.0
		soma_fps += fps
		ts.sort()
		var pior := ts.slice(int(ts.size() * 0.99))
		print("BENCH %-15s fps=%5.1f 1%%baixo=%5.1f gpu=%5.2f draw=%4.0f prim=%7.0f" % [pt[0], fps, 1000.0 / (pior.reduce(func(a, b): return a + b, 0.0) / pior.size()), gpu / quadros, draw / quadros, prim / quadros])
		if "--exclusao" in OS.get_cmdline_user_args() and pt[0] == "hanami_centro":
			await _exclusao()
	print("BENCH_FIM fps_medio=%.1f" % (soma_fps / pontos.size()))
	get_tree().quit()

func _prim() -> float:
	var t := 0.0
	for i in 6:
		await get_tree().process_frame
		if i >= 2:
			t += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	return t / 4.0

## Esconde cada grupo (filhos do mapa e das construções) e mede quanto as primitivas caem.
func _exclusao() -> void:
	var base := await _prim()
	var nos: Array[Node] = []
	for c in m.island.get_children():
		nos.append(c)
		if c.get_child_count() > 0 and c.get_child_count() < 400:
			for cc in c.get_children():
				if cc is Node3D and cc.get_child_count() > 0:
					nos.append(cc)
	for c in m.get_children():
		if c != m.island and c is Node3D:
			nos.append(c)
	var res := []
	for n in nos:
		if not is_instance_valid(n) or not (n is Node3D) or not (n as Node3D).visible:
			continue
		(n as Node3D).visible = false
		var p := await _prim()
		if not is_instance_valid(n):
			continue
		(n as Node3D).visible = true
		if base - p > 15000:
			res.append([base - p, str(n.get_path()).replace(str(m.get_path()), "")])
	res.sort_custom(func(a, b): return a[0] > b[0])
	print("EXCL base=%.0f" % base)
	for r in res.slice(0, 25):
		print("EXCL %8.0f  %s" % r)
