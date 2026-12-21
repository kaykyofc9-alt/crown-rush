extends SceneTree
## Foto da cena TestDestruction: torre inteira, com golpes (ponto fraco) e após derrubar.
func _initialize() -> void:
	var cena: Node = load("res://scenes/teste/TestDestruction.tscn").instantiate()
	root.add_child(cena)
	var dir: String = OS.get_cmdline_user_args()[0]
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir + "/dest_1.png")
	# 3 golpes no centro da tela
	var c := root.get_viewport().get_visible_rect().size * 0.5
	var cam: Camera3D = cena.get_node("Camera3D")
	var p := cam.unproject_position(Vector3(7.5, 1.0, 1.25))
	cena.golpear(p)
	await process_frame
	cena.golpear(p + Vector2(4, 0))
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir + "/dest_2.png")
	cena._destruir(Vector3i(0, 0, 0))
	cena._destruir(Vector3i(3, 0, 0))
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(dir + "/dest_3.png")
	quit()
