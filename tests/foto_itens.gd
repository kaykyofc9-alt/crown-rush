extends Node3D
## Folha dos itens do chão e dos drones, de perto. Uso: godot --path . res://tests/foto_itens.tscn -- <pasta>
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.5, 0.44)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.8
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-42, 35, 0)
	sol.light_energy = 1.2
	add_child(sol)
	var cam := Camera3D.new()
	cam.fov = 27
	add_child(cam)
	cam.position = Vector3(0, 2.2, 5.2)
	cam.look_at(Vector3(0, 0.12, 0))
	get_window().size = Vector2i(1400, 1000)
	var itens := ["kit", "municao_1", "municao_2", "municao_3", "municao_4", "capsula", "bandagem", "nucleo", "drone_item", "drone", "drone_alma"]
	for i in itens.size():
		var mi := MeshInstance3D.new()
		mi.mesh = load("res://assets/itens/%s.res" % itens[i])
		mi.material_override = LootPickup.material_realista()
		mi.position = Vector3((i % 4) * 0.92 - 1.38, 0.62 - (i / 4) * 0.75, 0)
		if i >= 8:
			mi.position += Vector3([0.0, 0.35, 0.75][i - 8], [0.0, 0.42, 0.32][i - 8], 0)
		mi.rotation.y = 0.5
		mi.lod_bias = 100.0 if OS.get_cmdline_user_args().size() < 2 else 1.0
		add_child(mi)
		if i >= 9:
			for k in 4:
				var a := PI * 0.25 + PI * 0.5 * k
				var h := MeshInstance3D.new()
				h.mesh = load("res://assets/itens/%s.res" % ("helice" if i == 9 else "helice_alma"))
				h.material_override = mi.material_override
				h.position = Vector3(cos(a), 0, sin(a)) * (0.47 if i == 9 else 0.44) + Vector3(0, 0.07 if i == 9 else 0.025, 0)
				mi.add_child(h)
	for k in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out + "/itens.jpg", 0.93)
	print("ITENS_FOTO_FIM")
	get_tree().quit()
