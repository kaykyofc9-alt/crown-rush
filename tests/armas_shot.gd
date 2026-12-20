extends Node3D
## Foto de todas as armas lado a lado (conferência visual).
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-40, 30, 0)
	add_child(sol)
	var i := 0
	for f in ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao", "martelo"]:
		var d: WeaponData = load("res://resources/weapons/%s.tres" % f)
		var m := WeaponModels.build(d)
		add_child(m)
		m.rotation.y = -PI * 0.5
		m.position = Vector3(-0.5 + (i % 2) * 1.5, 1.1 - (i / 2) * 0.75, 0)
		if f == "martelo":
			m.rotation = Vector3(0, -PI * 0.5, 0)
		i += 1
	var cam := Camera3D.new()
	cam.position = Vector3(0.25, 0.35, 2.6)
	cam.fov = 50
	add_child(cam)
	for k in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
