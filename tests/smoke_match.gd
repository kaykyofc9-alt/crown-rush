extends Node
## Teste de fumaça: roda uma partida com o jogador em piloto automático,
## mede FPS e mostra o estado a cada 10 s. Uso:
## godot --path . res://tests/smoke_match.tscn -- --autopilot [--stress] [--seconds=120] [--shots=dir]

var _match: MatchController
var _t := 0.0
var _next_report := 10.0
var _seconds := 120.0
var _shots_dir := ""
var _shot_times := [6.0, 30.0, 70.0, 110.0, 140.0, 170.0]
var _frames := 0
var _min_fps := 9999.0
var _ultimo_aviso := -9.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			_seconds = float(a.split("=")[1])
		if a.begins_with("--shots="):
			_shots_dir = a.split("=")[1]
		if a.begins_with("--quality="):
			Settings.quality = int(a.split("=")[1])   # só nesta execução (não salva)
			Settings.apply()
		if a == "--touch":
			Settings.force_touch = true   # só nesta execução
		if a.begins_with("--speed="):
			Engine.time_scale = float(a.split("=")[1])
			Engine.max_physics_steps_per_frame = 16
	_match = load("res://scenes/match.tscn").instantiate()
	add_child(_match)
	_match.match_ended.connect(func(v: bool, place: int) -> void: print("FIM: vitoria=%s posicao=%d tempo=%.1f" % [v, place, _t]))

func _process(delta: float) -> void:
	_t += delta / Engine.time_scale * Engine.time_scale
	_frames += 1
	if _t > 5.0:
		var f := Engine.get_frames_per_second()
		if f < 45.0 and _t - _ultimo_aviso > 1.0:
			_ultimo_aviso = _t
			print("FPS_BAIXO t=%.1f fps=%d vivos=%d estado=%d" % [_t, f, _match.alive_count if is_instance_valid(_match) else -1, _match.player.state if is_instance_valid(_match) else -1])
		if f < _min_fps and f < 59.0 and is_instance_valid(_match):
			print("NOVO_MIN t=%.1f fps=%d pos=%s draw=%d" % [_t, f, _match.player.global_position, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		_min_fps = minf(_min_fps, f)
	if _shots_dir != "" and _shot_times.size() > 0 and _t >= _shot_times[0]:
		_shot_times.pop_front()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%03d.png" % [_shots_dir, int(_t)])
	if _t >= _next_report:
		_next_report += 10.0
		if is_instance_valid(_match):
			var p := _match.player
			print("t=%.0f vivos=%d estado=%d hp=%.0f esc=%.0f abates=%d fps=%d draw=%d zona=%s proc=%.0fms fis=%.0fms obj=%d nos=%d bots=%.1fms prim=%d vram=%dMB ram=%dMB" % [_t, _match.alive_count, p.state, p.health, p.shield, p.kills, Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), _match.zone.status_text(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), _match.prof_brains_us / 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	if _t >= _seconds:
		print("SMOKE_OK frames=%d min_fps=%.0f" % [_frames, _min_fps])
		get_tree().quit(0)
