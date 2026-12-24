extends Node
## Foto do lobby com a escolha 50/100 e teste do toque nos cartões. Uso: ... -- pasta
func _ready() -> void:
	var pasta: String = OS.get_cmdline_user_args()[0]
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	for n in [100, 50, 100]:
		menu._cartoes_br.get_node("BR%d" % n).pressed.emit()
		for k in 30:
			await get_tree().process_frame
		var bots := MatchController.participantes()
		print("LOBBY toque em %d -> %d %s" % [n, bots, "OK" if bots == n else "FALHA"])
	await get_tree().create_timer(6.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta + "/lobby100.png")
	menu.abrir("config", "")
	await get_tree().create_timer(1.0).timeout
	for sc in menu.find_children("*", "ScrollContainer", true, false):
		sc.scroll_vertical = 60
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta + "/config_mira.png")
	menu._cartoes_br.get_node("BR50").pressed.emit()
	get_tree().quit()
