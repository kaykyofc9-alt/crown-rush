extends SceneTree
## Lobby → JOGAR → tela de carregamento → partida (sala de espera). Mede o tempo.
## Uso: godot --path . --script res://tests/teste_fluxo.gd -- <pasta>
func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await create_timer(1.5).timeout
	var t0 := Time.get_ticks_msec()
	current_scene._jogar()
	var viu_tela := false
	for i in 900:
		await process_frame
		for c in root.get_children():
			if c.get_class() == "CanvasLayer" and c.has_method("_barra_dummy") or (c.get_script() != null and str(c.get_script().resource_path).ends_with("tela_carregando.gd")):
				viu_tela = true
		var cena := current_scene
		if cena != null and cena.get("aquecendo") == true:
			print("FLUXO_PARTIDA_MS=", Time.get_ticks_msec() - t0)
			break
	print("FLUXO_TELA_CARREGANDO=", viu_tela)
	await create_timer(1.5).timeout
	var resto := false
	for c in root.get_children():
		if c.get_class() == "CanvasLayer" and c.has_method("_barra_dummy") or (c.get_script() != null and str(c.get_script().resource_path).ends_with("tela_carregando.gd")):
			resto = true
	print("FLUXO_TELA_SUMIU=", not resto)
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/sala.png")
	quit()
