extends Node
## Partida real: o jogador minera a torre de treino da sala de espera (picareta, ponto fraco,
## queda em cadeia) e conta as torres de vigia do mapa. Uso: -- <pasta>
var m: MatchController
func _ready() -> void:
	var pasta := ""
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	print("TORRES_MAPA=%d pecas_grade=%d" % [m.estruturas.get_child_count() / 19, BuildingGridManager.total_pecas()])
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var p := m.player
	var alvo := m.sala.centro + Vector3(-9.0 + 7.5, 1.0, 14.0)   # base da coluna B
	p.global_position = alvo + Vector3(0, -0.7, -2.6)
	p.yaw = 0.0
	p.inventory.select(-1) if p.inventory.has_method("select") else null
	p.input.switch_to = -1
	await get_tree().physics_frame
	await get_tree().physics_frame
	m.rig.yaw = PI
	var golpes := 0
	for i in 40:
		p.input.aim_origin = p.eye_position() - Vector3(0, 0, 3.0)
		p.input.aim_dir = (alvo + Vector3(0, 0.2 * sin(i), 0) - p.input.aim_origin).normalized()
		p.input.fire = true
		await get_tree().create_timer(0.1).timeout
		var b := BuildingGridManager.get_piece(DestructiblePiece.coords_de(alvo - Vector3(0, 1, 0)))
		if i == 8:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(pasta + "/pic_1.png")
		if b == null:
			print("BASE_B destruída após %.1f s" % (i * 0.1))
			break
	p.input.fire = false
	# derruba a base A também -> queda em cadeia
	var a := BuildingGridManager.get_piece(DestructiblePiece.coords_de(m.sala.centro + Vector3(-9.0, 0.1, 14.0)))
	var antes := BuildingGridManager.total_pecas()
	if a:
		a.destroy()
	await get_tree().create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta + "/pic_2.png")
	await get_tree().create_timer(1.0).timeout
	print("SALA pecas antes=%d depois=%d" % [antes, BuildingGridManager.total_pecas()])
	get_tree().quit()
