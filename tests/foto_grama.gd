extends Node3D
## Região piloto da grama: fotos em vários biomas e medidas com e sem grama.
## Uso: godot --path . res://tests/foto_grama.tscn -- <pasta> [qualidade 0..3] [x,z ...]
const L := preload("res://scripts/yamato/yamato_layout.gd")
var mapa: YamatoMap

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	var q := int(args[1]) if args.size() > 1 else 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	mapa = YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, q)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	cam.fov = 70
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, q)
	var grama: YamatoGrama = mapa._content.grama
	grama.auto = false
	grama.aplicar_qualidade(q)
	var pontos: Array = []
	if args.size() > 2:
		for a in args.slice(2):
			var v := a.split(",")
			pontos.append(["p_%s_%s" % [v[0], v[1]], Vector2(float(v[0]), float(v[1]))])
	else:
		pontos = [["planicie", Vector2(-330, 430)], ["flores", L.px(Vector2(300, 610)) + Vector2(40, 0)],
			["floresta", L.px(Vector2(178, 400))], ["neve_borda", L.px(Vector2(625, 125)) + Vector2(0, 560)],
			["deserto_borda", L.px(Vector2(790, 875)) + Vector2(-380, 0)], ["susuki", L.px(Vector2(265, 548)) + Vector2(0, 225)]]
	for pt in pontos:
		var p2: Vector2 = pt[1]
		var p := Vector3(p2.x, mapa.height_at(p2.x, p2.y), p2.y)
		var olho := p + Vector3(-3.0, 1.7, 3.0)
		mapa.preload_around(p)
		var t0 := Time.get_ticks_msec()
		for k in 400:
			mapa.update_streaming(olho)
			await get_tree().process_frame
			if k > 20 and grama.estatisticas().pendentes == 0 and not mapa._content.construcoes.pending():
				break
		var t_carga := Time.get_ticks_msec() - t0
		cam.global_position = olho
		cam.look_at(p + Vector3(4.0, 0.3, -4.0))
		for k in 10:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, pt[0]])
		var com := await _medir()
		grama.visible = false
		var sem := await _medir()
		grama.visible = true
		var st := grama.estatisticas()
		print("GRAMA %s q=%d carga=%dms chunks=%d inst=%d tris=%d chamadas=%d | com: %.1f fps %d draw %dk prim | sem: %.1f fps %d draw %dk prim" % [pt[0], q, t_carga,
			st.chunks, st.instancias, st.triangulos, st.chamadas, com[0], com[1], com[2] / 1000, sem[0], sem[1], sem[2] / 1000])
	get_tree().quit()

func _medir() -> Array:
	for k in 5:
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var quadros := 0
	var draw := 0
	var prim := 0
	while Time.get_ticks_usec() - t0 < 1500000:
		await get_tree().process_frame
		quadros += 1
		draw = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prim = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	return [quadros / ((Time.get_ticks_usec() - t0) / 1000000.0), draw, prim]
