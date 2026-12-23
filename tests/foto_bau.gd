extends Node3D
## Fotos do baú no mapa (fechado e aberto, dois ângulos).
## Uso: godot --path . res://tests/foto_bau.tscn -- <pasta>
func _ready() -> void:
	var pasta: String = OS.get_cmdline_user_args()[0]
	var mapa := YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 2)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	cam.fov = 40
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 2)
	var p := Vector3(-330, 0, 420)
	p.y = mapa.height_at(p.x, p.z) if mapa.has_method("height_at") else 0.0
	mapa.preload_around(p)
	for k in 10:
		mapa.update_streaming(p)
		await get_tree().process_frame
	var b := Bau.new()
	add_child(b)
	b.global_position = p
	var b2 := Bau.new()
	add_child(b2)
	b2.global_position = p + Vector3(1.6, 0, 0.3)
	b2.rotation.y = -0.5
	for v in 2:
		var ang := 1.0 + v * 0.9
		cam.global_position = p + Vector3(0.8 + cos(ang) * 2.6, 1.3, sin(ang) * 2.6)
		cam.look_at(p + Vector3(0.8, 0.35, 0))
		for k in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/bau_%d.png" % [pasta, v])
		if v == 0:
			b2.abrir()
			for k in 50:
				await get_tree().process_frame
	print("FOTO_BAU")
	get_tree().quit()
