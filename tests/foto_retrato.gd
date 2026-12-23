extends Node3D
## Busto e corpo inteiro de cada personagem (referência para os retratos da interface).
## Uso: godot --path . res://tests/foto_retrato.tscn -- <pasta>
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.35, 0.36, 0.42)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.95, 0.95, 1.0)
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-30, 25, 0)
	add_child(sol)
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	cam.fov = 25.0
	get_window().size = Vector2i(900, 900)
	for quem: String in ["ghost", "feminina", "benny", "aurora"]:
		var cv := CharacterVisual.new()
		cv.lobby = true
		add_child(cv)
		cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, quem)
		cv.set_weapon(null)
		cv.rotation.y = 0.35
		for p in 60:
			cv.update_pose(1.0 / 60.0, 0.0, true, 3, 0, 0.0, false, false, true)
		for v: Array in [["busto", 1.5, 1.7], ["corpo", 0.92, 4.8]]:
			cam.position = Vector3(0, v[1], v[2])
			for k in 4:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, quem, v[0]])
		cv.queue_free()
	print("RETRATO_FIM")
	get_tree().quit()
