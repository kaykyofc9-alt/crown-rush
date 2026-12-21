extends Node3D
## Vistas de frente/lado/costas de um modelo (eixo Z para cima convertido).
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.5, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 25, 0)
	add_child(sol)
	var m: Node3D = load(a[1]).instantiate()
	add_child(m)
	if a.size() > 2 and a[2] == "zup":
		m.rotation.x = -PI * 0.5
	var cam := Camera3D.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var img := Image.create(1200, 400, false, Image.FORMAT_RGBA8)
	var i := 0
	for ang in [0.0, 90.0, 180.0]:
		cam.size = 1.2
		var d := Vector3(sin(deg_to_rad(ang)), 0, cos(deg_to_rad(ang)))
		cam.position = Vector3(0, 0.5, 0) + d * 5.0
		cam.look_at(Vector3(0, 0.5, 0))
		for k in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var sh := get_viewport().get_texture().get_image()
		sh.resize(400, 400)
		sh.convert(Image.FORMAT_RGBA8)
		img.blit_rect(sh, Rect2i(0, 0, 400, 400), Vector2i(i * 400, 0))
		i += 1
	img.save_png(a[0])
	get_tree().quit()
