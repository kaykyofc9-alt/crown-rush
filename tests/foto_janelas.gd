extends Node
## Fotos de janelas do mapa. Uso: godot --path . res://tests/foto_janelas.tscn -- pasta x,y,z,nx,nz[,dist] ...
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var m: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.espera_restante = 9999.0
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.brains.clear()
	m.player.visible = false
	m.player.process_mode = Node.PROCESS_MODE_DISABLED
	var cam := Camera3D.new()
	cam.far = 600.0
	cam.fov = 60.0
	add_child(cam)
	for i in range(1, args.size()):
		var v := args[i].split_floats(",")
		var c := Vector3(v[0], v[1], v[2])
		var n := Vector3(v[3], 0, v[4])
		var d := v[5] if v.size() > 5 else 7.0
		m.player.global_position = c + n * 3.0
		m.rig.process_mode = Node.PROCESS_MODE_DISABLED
		m.island.preload_around(c)
		for k in 70:
			m.island.update_streaming(c)
			cam.global_position = c + n * d + n.cross(Vector3.UP) * d * 0.45 + Vector3.UP * 0.6
			cam.look_at(c - Vector3.UP * 0.8)
			cam.make_current()
			await get_tree().process_frame
			if k > 25 and not m.island._content.construcoes.pending():
				break
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.resize(640, 360)
		im.save_png("%s/janela_%d.png" % [args[0], i])
	print("FOTO_JANELAS_FIM")
	get_tree().quit()
