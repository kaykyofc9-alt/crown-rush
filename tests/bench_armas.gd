extends Node3D
## Custo das armas, V1 contra V2, sem trava de FPS. N personagens armados + armas no chão.
## Uso: godot --path . res://tests/bench_armas.tscn -- --armas=1|2 [--quality=1]
const IDS := ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"]
var vis: Array[CharacterVisual] = []
var q := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			Settings.quality = int(a.get_slice("=", 1))
			Settings.apply()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-48, -35, 0)
	sol.shadow_enabled = true
	add_child(sol)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 3.2, 9)
	cam.rotation_degrees.x = -12
	add_child(cam)
	cam.make_current()
	var armas: Array[WeaponData] = []
	for i in IDS:
		armas.append(load("res://resources/weapons/%s.tres" % i))
	for i in 5:
		await get_tree().process_frame
	var v0 := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var r0 := OS.get_static_memory_usage()
	var t := Time.get_ticks_usec()
	WeaponModels.preparar(armas)
	for a in armas:
		WeaponModels.build(a).free()
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	print("ARMAS v%d carga=%.1f ms ram=%.1f MB vram=%.1f MB" % [WeaponModels.versao, ms, (OS.get_static_memory_usage() - r0) / 1048576.0,
		(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) - v0) / 1048576.0])
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for n in [1, 10, 25, 50]:
		while vis.size() < n:
			var i := vis.size()
			var cv := CharacterVisual.new()
			add_child(cv)
			cv.position = Vector3((i % 10 - 4.5) * 1.3, 0, -float(i / 10) * 3.0) if i > 0 else Vector3(0.6, 0, 4)
			cv.detalhe_arma = 8.0 if i == 0 else 1.0
			cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, "ghost" if i == 0 else "ghost_bot")
			cv.set_weapon(armas[i % 5])
			vis.append(cv)
		await medir("%d personagens" % n)
	for i in 60:
		var a := WeaponModels.build(armas[i % 5], 0.6)
		a.position = Vector3((i % 12 - 5.5) * 0.9, 0.3, 5.0 - float(i / 12) * 1.6)
		add_child(a)
	await medir("50 + 60 no chão")
	await medir("50 atirando", 1)
	await medir("troca a cada 6 quadros", 2)
	print("ARMAS_FIM")
	get_tree().quit()

func medir(nome: String, modo := 0) -> void:
	for i in 25:
		await get_tree().process_frame
	var ts: Array[float] = []
	var gpu := 0.0
	var cpu := 0.0
	var ini := Time.get_ticks_usec()
	var ult := ini
	while ult - ini < 2500000:
		q += 1
		for cv in vis:
			if modo == 1 and q % 6 == 0:
				cv.kick()
			cv.update_pose(1.0 / 60.0, 0.0, true, 3, 0, 0.0, true, true, true)
		if modo == 2 and q % 6 == 0:
			for i in vis.size():
				vis[i].set_weapon(load("res://resources/weapons/%s.tres" % IDS[(i + q / 6) % 5]))
		await get_tree().process_frame
		var a := Time.get_ticks_usec()
		ts.append((a - ult) / 1000.0)
		ult = a
		var vp := get_viewport().get_viewport_rid()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	ts.sort()
	var pior := ts.slice(int(ts.size() * 0.99))
	var sp := 0.0
	for x in pior:
		sp += x
	print("  %-24s fps=%6.1f  1%%baixo=%6.1f  cpu=%5.2f gpu=%5.2f ms  draw=%4d tri=%7d" % [nome, ts.size() * 1000000.0 / (ult - ini), 1000.0 * pior.size() / sp,
		cpu / ts.size(), gpu / ts.size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
