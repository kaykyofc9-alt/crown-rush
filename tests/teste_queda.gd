extends Node
## Fotos da queda livre do jogador: de barriga, mergulhando e com o paraquedas.
## Uso: godot --path . res://tests/teste_queda.tscn -- --sem-espera <pasta>
var m: MatchController
func _ready() -> void:
	var pasta := ""
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(4.0).timeout
	m.eject(m.player)
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var p := m.player
	p.input.move = Vector2(0, 0.6)
	await get_tree().create_timer(3.0).timeout
	var vis := 0
	for n in m.efeito_queda._nuvens:
		if n.visible:
			vis += 1
	print("NUVENS vis=%d camada=%.0f jogador_y=%.0f nuvem0=%s" % [vis, m.efeito_queda._camada_y, p.global_position.y, m.efeito_queda._nuvens[0].global_position])
	await _foto(pasta + "/queda_barriga.png")
	p.input.dive = true
	p.input.move = Vector2(0, 1)
	await get_tree().create_timer(3.5).timeout
	print("QUEDA vel_y=%.1f mergulho=%.2f vel_frente=%.1f" % [p.velocity.y, p.mergulho, Vector2(p.velocity.x, p.velocity.z).length()])
	await _foto(pasta + "/queda_mergulho.png")
	for i in 600:
		await get_tree().physics_frame
		if p.state == Actor.State.PARACHUTE:
			break
	await get_tree().create_timer(1.0).timeout
	print("PARAQUEDAS vel_y=%.1f estado=%d" % [p.velocity.y, p.state])
	await _foto(pasta + "/queda_paraquedas.png")
	get_tree().quit()

func _foto(f: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(f)
