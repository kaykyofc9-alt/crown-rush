extends Node
## Teste do buggy: entra, acelera, esterça, atropela um bot, bate, sai. Fotos + números.
## Uso: godot --path . res://tests/foto_carro.tscn -- <pasta> --sem-espera
var m: MatchController
var p: Actor
var pasta := ""
var falhas := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	p = m.player
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	print("CARRO veiculos=%d" % m.veiculos.size())
	_checar(m.veiculos.size() > 3, "buggies no mapa")
	var v: Veiculo = m.veiculos[0]
	p.state = Actor.State.GROUND
	p.visible = true
	m.rig.follow_actor(p)
	m.hud.visible = false
	p.global_position = v.global_transform * Vector3(-1.8, 0.4, 0)
	p.velocity = Vector3.ZERO
	await _esperar(1.5)
	print("CARRO pousado y=%.2f chao=%.2f no_chao=%s" % [v.global_position.y, m.island.height_at(v.global_position.x, v.global_position.z), v._no_chao])
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	_cam(cam, v, Vector3(-4.5, 2.2, -4.5))
	await _foto("1_parado")
	_cam(cam, v, Vector3(-5.5, 1.0, 0.0))
	await _foto("2_lado")
	_checar(p.veiculo_perto() == v, "perto para entrar")
	p.swap_with_nearest()
	_checar(p.veiculo == v, "entrou")
	await _esperar(0.5)
	_cam(cam, v, Vector3(-2.6, 1.6, -1.2))
	await _foto("3_ao_volante")
	cam.current = false
	m.rig.camera.current = true
	var z0 := v.global_position
	var t := 0.0
	while t < 3.0:
		p.input.move = Vector2(0, 1)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	var dist := z0.distance_to(v.global_position)
	print("CARRO acelerou 3s: vel=%.1f m/s dist=%.1f m giro=%.1f rad" % [v.velocidade, dist, v._giros[0].rotation.x])
	_checar(v.velocidade > 8.0 and dist > 10.0, "acelera")
	_checar(absf(v._giros[0].rotation.x) > 5.0, "roda gira")
	await _foto("4_correndo_camera")
	var y0 := v.global_rotation.y
	t = 0.0
	while t < 1.0:
		p.input.move = Vector2(1, 1)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	print("CARRO curva direita: yaw %.2f -> %.2f ester=%.2f dir=%.2f" % [y0, v.global_rotation.y, v.ester, v._direcoes[0].rotation.y])
	_checar(angle_difference(y0, v.global_rotation.y) < -0.2, "vira à direita")
	cam.current = true
	_cam(cam, v, Vector3(-3.2, 1.2, -3.6))
	await _foto("5_esterco")
	cam.current = false
	m.rig.camera.current = true
	# atropelamento: um bot parado à frente
	var bot: Actor = null
	for a in m.actors:
		if a != p and a.alive:
			bot = a
			break
	bot.state = Actor.State.GROUND
	bot.global_position = v.global_transform * Vector3(0, 0.3, -9.0)
	var vida0 := bot.health + bot.shield
	var y_bot0 := bot.global_position.y
	var y_max := y_bot0
	var vel_antes := v.velocidade
	var vel_min := 99.0
	t = 0.0
	var foto_voo := false
	while t < 1.4:
		p.input.move = Vector2(0, 1)
		bot.input.move = Vector2.ZERO
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		y_max = maxf(y_max, bot.global_position.y)
		vel_min = minf(vel_min, v.velocidade)
		if not foto_voo and bot.global_position.y - y_bot0 > 1.2:
			foto_voo = true
			cam.current = true
			_cam(cam, v, Vector3(-5.0, 2.0, -6.0))
			await _foto("6_atropelo_voando")
			cam.current = false
			m.rig.camera.current = true
	print("CARRO arremesso: subiu %.2f m, carro %.1f -> min %.1f m/s" % [y_max - y_bot0, vel_antes, vel_min])
	_checar(y_max - y_bot0 > 1.0, "atropelado voa")
	_checar(vel_min > vel_antes * 0.75, "carro atravessa sem parar")
	print("CARRO atropelo: vida %.0f -> %.0f (vivo=%s)" % [vida0, bot.health + bot.shield, bot.alive])
	_checar(bot.health + bot.shield < vida0 or not bot.alive, "atropelo dá dano")
	var vida_c := v.vida
	v._bater(14.0)
	print("CARRO batida: vida carro %.0f -> %.0f, motorista %.0f" % [vida_c, v.vida, p.health])
	_checar(v.vida < vida_c, "batida dá dano")
	# freio e saída
	t = 0.0
	while t < 2.5:
		p.input.move = Vector2.ZERO
		p.input.jump_held = true
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	p.input.jump_held = false
	print("CARRO freio: vel=%.2f" % v.velocidade)
	_checar(absf(v.velocidade) < 0.5, "freia")
	p.swap_with_nearest()
	await _esperar(0.6)
	print("CARRO saiu: veiculo=%s dist=%.2f no_chao=%s" % [p.veiculo, p.global_position.distance_to(v.global_position), p.is_on_floor()])
	_checar(p.veiculo == null and p.global_position.distance_to(v.global_position) < 4.0, "sai ao lado")
	_checar(_dentro_do_carro(p, v) == false, "saiu sem ficar dentro do carro")
	# andar contra o buggy (lateral, na altura da gaiola) não atravessa
	for lado in [-1.0, 1.0]:
		p.global_position = v.global_transform * Vector3(2.0 * lado, 0.2, -0.6)
		p.velocity = Vector3.ZERO
		var alvo := v.global_position
		t = 0.0
		while t < 1.2:
			var d := (alvo - p.global_position)
			p.yaw = atan2(-d.x, -d.z)
			p.input.move = Vector2(0, 1)
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		p.input.move = Vector2.ZERO
		var l := v.global_transform.affine_inverse() * p.global_position
		print("CARRO empurrando lado %+.0f: x local %.2f y %.2f" % [lado, l.x, l.y])
		_checar(absf(l.x) > 1.2 or l.y > 1.0, "não atravessa a lateral do buggy")
		_checar(_dentro_do_carro(p, v) == false, "corpo fora do buggy")
	print("CARRO_FIM falhas=%d fps=%d" % [falhas, Engine.get_frames_per_second()])
	get_tree().quit()

func _dentro_do_carro(a: Actor, v: Veiculo) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = a.movement.capsule_radius * 0.9
	cap.height = a.movement.stand_height * 0.9
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = Actor.MASCARA_CORPO
	q.transform = Transform3D(Basis(), a.global_position + Vector3.UP * a.movement.stand_height * 0.5)
	for r in get_viewport().world_3d.direct_space_state.intersect_shape(q, 8):
		if r.collider == v or r.collider == v._gaiola:
			return true
	return false

func _cam(cam: Camera3D, v: Veiculo, off: Vector3) -> void:
	cam.global_position = v.global_transform * off
	cam.look_at(v.global_position + Vector3.UP * 0.8)

func _checar(ok: bool, nome: String) -> void:
	if not ok:
		falhas += 1
		print("FALHA ", nome)

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, nome])
