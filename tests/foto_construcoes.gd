extends SceneTree
## godot --path . --script res://tests/foto_construcoes.gd -- <pasta>
const VISTAS := {
	"biblioteca": [
		[Vector3(17,10,29),Vector3(0,4.05,0),39],
		[Vector3(-22,16,23),Vector3(0,4.1,0),41],
		[Vector3(1.6,1.77,6.36),Vector3(-3.7,1.44,-1.8),72]],
	"escola": [
		[Vector3(-18,12.2,39),Vector3(0,3.72,3.1),40],
		[Vector3(26,18,32),Vector3(0,3.28,3.35),43],
		[Vector3(-11.28,1.94,1.5),Vector3(-7.1,1.32,-4.12),71]],
	"castelo": [
		[Vector3(19,12,42),Vector3(0,7.1,1),40],
		[Vector3(-31,21,33),Vector3(0,6.9,1.65),42],
		[Vector3(1.16,3.6,7.6),Vector3(-3.8,3.07,-2.1),70]]
}

func _initialize() -> void:
	_fotografar.call_deferred()

func _fotografar() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Use uma janela gráfica e indique a pasta depois de --")
		quit(1)
		return
	var dir := ProjectSettings.globalize_path(args[0])
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		printerr("Não foi possível criar ",dir)
		quit(1)
		return
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	var mundo := Node3D.new()
	root.add_child(mundo)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var ceu := ProceduralSkyMaterial.new()
	ceu.sky_top_color = Color("2876cf")
	ceu.sky_horizon_color = Color("b5eafa")
	ceu.sky_curve = 0.21
	ceu.ground_horizon_color = ceu.sky_horizon_color
	ceu.ground_bottom_color = ceu.sky_horizon_color
	env.fog_enabled = true
	env.fog_light_color = Color("bde8ff")
	env.fog_density = 0.0016
	env.sky.sky_material = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff5f2")
	env.ambient_light_energy = 0.72
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var cam := Camera3D.new()
	cam.environment = env
	mundo.add_child(cam)
	cam.current = true
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-49,-32,0)
	sol.light_energy = 1.06
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 86
	sol.shadow_bias = 0.035
	mundo.add_child(sol)
	var solo := MeshInstance3D.new()
	var base := PlaneMesh.new()
	base.size = Vector2(550,550)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("72ac83")
	base.material = mat
	solo.mesh = base
	solo.position.y = -0.03
	mundo.add_child(solo)
	for nome in VISTAS:
		var cena: Node3D = load("res://scenes/buildings/%s.tscn" % nome).instantiate()
		mundo.add_child(cena)
		for i in 3:
			var vista: Array = VISTAS[nome][i]
			cam.position = vista[0]
			cam.look_at(vista[1])
			cam.fov = vista[2]
			cam.reset_physics_interpolation()
			env.ambient_light_energy = 0.87 if i==2 else 0.61
			for quadro in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var path := dir.path_join("%s_%s.png" % [nome,["fachada","lateral","interior"][i]])
			if root.get_texture().get_image().save_png(path) != OK:
				printerr("Erro ao gravar ",path)
				quit(1)
				return
			print("FOTO ",path)
		cena.queue_free()
		await process_frame
	# Desvincula a câmera e libera os recursos com a janela ainda ativa.
	mundo.queue_free()
	var som := root.get_node_or_null("Sfx")
	var limite := Time.get_ticks_msec()+5000
	while som and som.stream("espalhar") == null and Time.get_ticks_msec()<limite:
		await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	print("FOTOS_FIM")
	quit.call_deferred()
