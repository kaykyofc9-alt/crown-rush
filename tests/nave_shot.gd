extends Node3D
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.72, 0.95)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.55
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-45, 35, 0)
	add_child(sol)
	var s := DropShip.new()
	add_child(s)
	s.setup(Vector3.ZERO, Vector3(0, 0, -100), 0.0)
	s.running = false
	var cam := Camera3D.new()
	cam.position = Vector3(20, 4, 24)
	add_child(cam)
	cam.look_at(Vector3(0, -1, 5))
	for k in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
