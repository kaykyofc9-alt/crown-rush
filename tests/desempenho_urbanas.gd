extends Node
## Complemento à partida aleatória. Com -- --sem-espera --autopilot, só
## a câmera sai do piloto automático. Visita as oito fachadas e entra no hall.
func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	Settings.map_id = "yamato"
	Settings.quality = 1
	Settings.force_touch = true
	Settings.apply()
	var partida: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(partida)
	partida.rig.process_mode = Node.PROCESS_MODE_DISABLED
	var cam := partida.rig.camera
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 68
	var visitas := 0
	var quadros := 0
	var minimo := 999
	var pico := 0
	var ram := 0
	var inicio := 0
	for cena in partida.island._content.construcoes.locais:
		if not cena.dados.has("meia_planta"):
			continue
		if visitas==0:
			cam.global_position = cena.to_global(Vector3(0,1.8,24))
			cam.look_at(cena.to_global(Vector3(0,4,0)))
			await get_tree().create_timer(5.0).timeout
			inicio = Time.get_ticks_msec()
		var t := 0.0
		var fps := 999
		var draw := 0
		while t < 6.0:
			var z := lerpf(24,1.4,t/6)
			cam.global_position = cena.to_global(Vector3(0,1.8,z))
			var alvo := Vector3(0,4,0).lerp(Vector3(-5,1.4,-0.5),smoothstep(0.55,1,t/6))
			cam.look_at(cena.to_global(alvo))
			await get_tree().process_frame
			t += get_process_delta_time()
			quadros += 1
			fps = mini(fps,Engine.get_frames_per_second())
			draw = maxi(draw,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			ram = maxi(ram,int(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576))
		visitas += 1
		minimo = mini(minimo,fps)
		pico = maxi(pico,draw)
		print("%s min_fps=%d draw_max=%d" % [cena.tipo,fps,draw])
	var tempo := (Time.get_ticks_msec()-inicio)/1000.0
	print("URBANAS visitas=%d media=%.2f min_fps=%d draw_max=%d ram_max=%dMB" %
		[visitas,quadros/tempo,minimo,pico,ram])
	get_tree().quit(int(visitas!=8))
