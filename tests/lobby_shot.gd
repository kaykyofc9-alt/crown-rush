extends Node
## Foto do lobby e das abas. Uso: godot --path . res://tests/lobby_shot.tscn -- pasta
func _ready() -> void:
	var pasta: String = OS.get_cmdline_user_args()[0]
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	for k in 40:
		await get_tree().process_frame
	await _foto(pasta + "/lobby.png")
	for aba in [["inventario", ""], ["loja", ""], ["loja", "skins"], ["personagens", ""], ["passe", ""], ["passe", "missoes"], ["config", ""], ["config", "graficos"], ["config", "hud"], ["ranking", ""], ["eventos", ""]]:
		menu.abrir(aba[0], aba[1])
		for k in 25:
			await get_tree().process_frame
		await _foto("%s/%s_%s.png" % [pasta, aba[0], aba[1]])
	menu.fechar_tela()
	get_tree().quit()

func _foto(caminho: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(caminho)
