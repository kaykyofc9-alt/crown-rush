extends Node
## Mede a partida com N participantes (diagnóstico; não aparece no jogo).
## Uso: godot --path . --resolution 1280x640 res://tests/bench_partida.tscn -- --sem-espera
##   --participantes=100 --cena=mapa|bairro|junto|salto [--seg=20] [--quality=1] [--semente=7] [--csv=arquivo]
## mapa: todos armados e espalhados; bairro: 30 num bairro e o resto no mapa;
## junto: todos em 45 m (extremo); salto: a partida começa do balão.
var m: MatchController

## Dois destes (um roda antes de todo mundo, outro depois) dizem quanto custam os scripts.
class Marco extends Node:
	var ini: Marco
	var fis := 0
	var pro := 0
	var tf := 0
	var tp := 0
	func _physics_process(_d: float) -> void:
		tf = Time.get_ticks_usec()
		if ini:
			fis += tf - ini.tf
	func _process(_d: float) -> void:
		tp = Time.get_ticks_usec()
		if ini:
			pro += tp - ini.tp

var _fim: Marco
var arg := {"participantes": "50", "cena": "mapa", "seg": "20", "quality": "1", "semente": "7", "csv": ""}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var k := a.trim_prefix("--").get_slice("=", 0)
		if arg.has(k):
			arg[k] = a.get_slice("=", 1)
	Settings.quality = int(arg.quality)
	Settings.apply()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var a0 := Marco.new()
	a0.process_priority = -9999
	a0.process_physics_priority = -9999
	add_child(a0)
	_fim = Marco.new()
	_fim.ini = a0
	_fim.process_priority = 9999
	_fim.process_physics_priority = 9999
	add_child(_fim)
	seed(int(arg.semente))
	var t0 := Time.get_ticks_msec()
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	var carga := Time.get_ticks_msec() - t0
	await get_tree().create_timer(1.0).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	if arg.cena != "salto":
		_espalhar()
	await get_tree().create_timer(5.0).timeout
	await _medir(carga)
	get_tree().quit()

func _espalhar() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(arg.semente)
	var vila: Vector3 = m.island.village_info[0].pos
	var i := 0
	for a in m.actors:
		var p: Vector3
		if a == m.player:
			p = vila
		elif arg.cena == "junto" or (arg.cena == "bairro" and i < 30):
			var ang := rng.randf() * TAU
			p = vila + Vector3(cos(ang), 0, sin(ang)) * sqrt(rng.randf()) * (45.0 if arg.cena == "junto" else 80.0)
		else:
			p = m.pick_landing(rng)
		i += 1
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 260, p.z), Vector3(p.x, -20, p.z), Actor.LAYER_WORLD)
		var h := m.get_world_3d().direct_space_state.intersect_ray(q)
		a.global_position = (h.position if h else Vector3(p.x, m.island.height_at(p.x, p.z), p.z)) + Vector3.UP * 0.1
		a.reset_physics_interpolation()
		a._peak_y = a.global_position.y
		a.state = Actor.State.GROUND
		a.visible = true
		a.collision_layer = Actor.LAYER_ACTORS
		var w := m.weapons[i % m.weapons.size()]
		a.inventory.slots[0] = WeaponInstance.new(w)
		a.inventory.ammo[w.ammo_type] = 300
		a.inventory.current = 0
		a.visual.set_weapon(w)
	m.player.health = 1.0e6
	m.player.max_health = 1.0e6
	for b in m.brains:
		b.mode = BotBrain.Mode.ROAM
	m.rig.follow_actor(m.player)
	m.touch.in_ship = false

func _medir(carga: int) -> void:
	var seg := float(arg.seg)
	var vp := get_viewport().get_viewport_rid()
	var t: Array[float] = []
	var s := {"fis": 0.0, "proc": 0.0, "gpu": 0.0, "rcpu": 0.0, "draw": 0.0, "tri": 0.0, "ia": 0.0}
	var vivos0 := m.alive_count
	var ini := Time.get_ticks_usec()
	var ant := ini
	Medidor.zerar()
	_fim.fis = 0
	_fim.pro = 0
	var iaf := Engine.get_physics_frames()
	if true:
		Medidor.t.clear()
	var fq0 := Engine.get_physics_frames()
	var ia_n := 0
	while ant - ini < seg * 1.0e6:
		await get_tree().process_frame
		var g := Time.get_ticks_usec()
		t.append((g - ant) / 1000.0)
		ant = g
		m.player.health = 1.0e6
		s.fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		s.proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		s.gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		s.rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		s.draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		s.tri += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		s.ia += m.prof_brains_us / 1000.0
		ia_n += 1
	var n := t.size()
	t.sort()
	var pior1 := 0.0
	var k1 := maxi(n / 100, 1)
	for i in k1:
		pior1 += t[n - 1 - i]
	var k01 := maxi(n / 1000, 1)
	var pior01 := 0.0
	for i in k01:
		pior01 += t[n - 1 - i]
	var r := {"participantes": m.actors.size(), "cena": arg.cena, "quality": arg.quality, "fps": n / seg, "low1": 1000.0 * k1 / pior1, "low01": 1000.0 * k01 / pior01,
		"quadro_max_ms": t[-1], "passos_s": (Engine.get_physics_frames() - iaf) / seg, "passo_script_ms": _fim.fis / 1000.0 / maxf(Engine.get_physics_frames() - iaf, 1.0), "ia_ms": s.ia / ia_n, "process_script_ms": _fim.pro / 1000.0 / n, "render_cpu_ms": s.rcpu / n, "gpu_ms": s.gpu / n,
		"draw": s.draw / n, "tri_mil": s.tri / n / 1000.0, "raios_s": Medidor.raios / seg, "decisoes_s": Medidor.decisoes / seg, "poses_s": Medidor.poses / seg,
		"rotas_s": Medidor.rotas / seg, "vivos_ini": vivos0, "vivos_fim": m.alive_count, "nos": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"ram_mb": OS.get_static_memory_usage() / 1048576.0, "vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, "carga_ms": carga}
	var linha := ""
	for k: String in r:
		linha += "%s=%s " % [k, ("%.1f" % r[k]) if r[k] is float else str(r[k])]
	print("BENCH ", linha)
	var fq := float(Engine.get_physics_frames() - fq0)
	print("PERFIL passos/s=%.1f" % (fq / seg))
	if true:
		for k: String in Medidor.t:
			if not k.ends_with("#"):
				print("PERFIL %-14s %.2f ms por passo, %.0f chamadas/passo, %.0f us cada" % [k, Medidor.t[k] / 1000.0 / fq, Medidor.t[k + "#"] / fq, float(Medidor.t[k]) / Medidor.t[k + "#"]])
	if arg.csv != "":
		var novo := not FileAccess.file_exists(arg.csv)
		var f := FileAccess.open(arg.csv, FileAccess.WRITE if novo else FileAccess.READ_WRITE)
		f.seek_end()
		if novo:
			f.store_line(",".join(PackedStringArray(r.keys())))
		var v := PackedStringArray()
		for k in r:
			v.append(("%.2f" % r[k]) if r[k] is float else str(r[k]))
		f.store_line(",".join(v))
