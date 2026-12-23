extends Node
## Fotos da abertura (logo RK, arte), do lobby com o retrato, das telas com retratos e do
## carregamento da partida. Uso: godot --path . res://tests/foto_abertura.tscn -- <pasta>
var _out: String
func _ready() -> void:
	_out = OS.get_cmdline_user_args()[0]
	get_window().size = Vector2i(1560, 720)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rodar.call_deferred()

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/ab_%s.jpg" % [_out, nome], 0.9)

func _rodar() -> void:
	get_tree().current_scene = null
	Diagnostico.crash_texto = ""
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	await get_tree().create_timer(0.9).timeout
	await _foto("1_logo")
	await get_tree().create_timer(2.0).timeout
	await _foto("2_arte")
	await get_tree().create_timer(2.0).timeout
	var menu := get_tree().current_scene
	print("ABERTURA sumiu=", menu.find_children("*", "Abertura", true, false).is_empty())
	await _foto("3_lobby")
	for t: String in ["personagens", "inventario", "loja"]:
		menu.abrir(t, "skins" if t != "personagens" else "")
		await get_tree().create_timer(0.8).timeout
		await _foto("4_" + t)
		menu.fechar_tela()
		await get_tree().create_timer(0.2).timeout
	var c := CanvasLayer.new()
	c.layer = 100
	get_tree().root.add_child(c)
	var r := Control.new()
	c.add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := TelaCarregando.montar(r, 2, "Carregando a ilha...")
	await get_tree().process_frame
	p[1].size.x = p[0].size.x * 0.6
	await _foto("5_partida")
	print("ABERTURA_FIM")
	get_tree().quit()
