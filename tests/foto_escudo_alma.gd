extends Node3D
## Os três escudos (inteiro, atingido, quase quebrando) e o drone da alma, de perto.
## Uso: godot --path . res://tests/foto_escudo_alma.tscn -- <pasta>
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.42, 0.34)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.88, 0.95)
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 30, 0)
	add_child(sol)
	var cam := Camera3D.new()
	cam.fov = 32
	cam.position = Vector3(0, 1.9, 8.2)
	add_child(cam)
	cam.look_at(Vector3(0, 1.0, 0))
	get_window().size = Vector2i(1500, 700)
	var fora := []
	for i in 4:
		var x := i * 2.5 - 3.75
		var cv := CharacterVisual.new()
		add_child(cv)
		cv.position = Vector3(x, 0, 0)
		cv.rotation.y = 0.5 if i < 2 else 0.0
		cv.build(Color.WHITE, Color.WHITE, ["ghost", "feminina", "benny", "aurora"][i])
		for p in 30:
			cv.update_pose(1.0 / 60.0, 0.0, true, 3, 0, 0.0, false, false, true)
		var mi := MeshInstance3D.new()
		mi.mesh = EscudoEnergia._malha([1, 2, 3, 3][i])
		var mt := ShaderMaterial.new()
		mt.shader = load("res://scripts/combat/escudo.gdshader")
		mt.set_shader_parameter("integridade", 0.3 if i == 3 else 1.0)
		var t := Time.get_ticks_msec() / 1000.0
		var im: Array[Vector4] = [Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9)]
		if i == 2:
			im[0] = Vector4(0.5, 1.4, 1.15, t + 1.0)
		mt.set_shader_parameter("impactos", im)
		mt.set_shader_parameter("aparecer", 1.0)
		mi.material_override = mt
		mi.position = Vector3(x, 0, 0)
		mi.rotation.y = PI + cv.rotation.y
		add_child(mi)
		fora += [cv, mi]
	await get_tree().create_timer(1.0).timeout
	var t0 := Time.get_ticks_msec() / 1000.0
	var im2: Array[Vector4] = [Vector4(0.5, 1.4, -1.15, t0 - 0.12), Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9)]
	((fora[5] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("impactos", im2)
	await _foto(out + "/escudos_perto.jpg")
	for n in fora:
		n.queue_free()
	var corpo := Node3D.new()
	add_child(corpo)
	cam.position = Vector3(1.6, 1.5, 5.0)
	cam.look_at(Vector3(0, 1.75, 0))
	var d := DroneAlma.new()
	add_child(d)
	d.iniciar(corpo, Vector3.ZERO, Color(0.42, 0.18, 0.62))
	while d._t < 2.5:
		await get_tree().process_frame
	await _foto(out + "/alma_perto.jpg")
	print("ESCUDO_ALMA_FIM")
	get_tree().quit()

func _foto(f: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(f, 0.93)
