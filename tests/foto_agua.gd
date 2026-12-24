extends "res://tests/teste_agua.gd"
## Fotos da água dentro da partida (câmera e HUD de verdade).
## Uso: godot --path . res://tests/foto_agua.tscn -- <pasta> --sem-espera [--so=nome,nome]
var _pasta := ""
var _so := ""
var _solta: Camera3D

func _ready() -> void:
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--so="):
			_so = "," + x.get_slice("=", 1) + ","
		elif not x.begins_with("--") and _pasta == "":
			_pasta = x
	DirAccess.make_dir_recursive_absolute(_pasta)
	for f in ARQS:
		_guardados[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.zone.process_mode = Node.PROCESS_MODE_DISABLED
	m.set_physics_process(false)
	m.touch.visible = true
	m.touch.in_ship = false
	p = m.player
	a = p.agua
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	p.inventory.medkits = 1
	p.drone = DroneElevacao.new(p)
	p.add_child(p.drone)
	p.inventory.drone_slot = 2
	m.rig.follow_actor(p)
	_solta = Camera3D.new()
	_solta.far = 2500.0
	add_child(_solta)
	await _cenas()
	for f in ARQS:
		if _guardados[f] != null:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(_guardados[f])
	print("FOTO_FIM")
	get_tree().quit()

func _quer(n: String) -> bool:
	return _so == "" or _so.contains("," + n + ",")

func _foto(n: String) -> void:
	m.touch.na_agua = a.molhado() and p.veiculo == null
	m.touch.nadando = a.nadando
	m.touch.tem_drone = true
	m.touch.tem_kit = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_pasta.path_join(n + ".jpg"), 0.9)
	print("foto ", n)

func _olhar(yaw: float, pitch: float) -> void:
	p.yaw = yaw
	m.rig.yaw = yaw
	m.rig.pitch = pitch

func _tempo(s: float) -> void:
	await get_tree().create_timer(s).timeout

## Direção para o mar aberto a partir de um ponto.
func _para_o_mar(q: Vector3) -> float:
	var melhor := 0.0
	var fundo := INF
	for i in 16:
		var ang := TAU * i / 16.0
		var h := 0.0
		for r: float in [15.0, 30.0, 60.0]:
			h += m.island.height_at(q.x - sin(ang) * r, q.z - cos(ang) * r)
		if h < fundo:
			fundo = h
			melhor = ang
	return melhor

func _cenas() -> void:
	var raso := _ponto(0, 0.3, 0.5)
	var fundo := _ponto(0, 6.0, 9.0)
	if _quer("praia"):
		_por(raso)
		var y := _para_o_mar(raso)
		_por(raso + Vector3(sin(y), 0, cos(y)) * 14.0 + Vector3.UP * 6.0)
		_olhar(y, -0.12)
		await _tempo(3.0)
		await _foto("praia")
	if _quer("rasa"):
		_por(raso)
		_olhar(_para_o_mar(raso) + 1.4, -0.25)
		p.input.move = Vector2(0, 1)
		p.input.sprint = true
		await _tempo(1.1)
		await _foto("rasa")
	if _quer("nado") or _quer("splash"):
		_por(fundo + Vector3.UP * 9.0)
		_olhar(_para_o_mar(fundo) + 0.6, -0.2)
		await _tempo(0.2)
		while a.corpo == null:
			await get_tree().physics_frame
		await _tempo(0.12)
		await _foto("splash")
		await _tempo(0.2)
		await _foto("splash2")
		print("gotas nascidas: ", m.agua.interacao.pool.nascidas, " y=", p.global_position.y)
		await _tempo(2.5)
		await _foto("boiando")
		p.input.move = Vector2(0, 1)
		p.input.sprint = true
		await _tempo(2.0)
		await _foto("nado")
		_olhar(p.yaw, -0.2)
		p.input.move = Vector2(1, 0)
		await _tempo(1.2)
		await _foto("nado_lado")
	if _quer("mergulho"):
		_por(fundo - Vector3.UP * 1.44)
		_olhar(_para_o_mar(fundo) + PI + 0.5, -0.1)
		await _tempo(1.0)
		p.input.mergulhar = true
		p.input.move = Vector2(0, 1)
		await _tempo(1.0)
		await _foto("mergulho")
		p.input.mergulhar = false
		_olhar(p.yaw, 0.45)
		await _tempo(1.2)
		await _foto("mergulho_cima")
		a.folego.valor = 26.0
		_olhar(p.yaw, -0.05)
		await _tempo(0.4)
		await _foto("folego_amarelo")
		a.folego.valor = 9.0
		a.mergulhado = true
		p.input.mergulhar = true
		await _tempo(0.6)
		await _foto("folego_vermelho")
		a.folego.reiniciar()
	if _quer("carro"):
		var v: Veiculo = m.veiculos[0]
		_por(fundo + Vector3.UP)
		v.global_position = fundo + Vector3.UP * 0.6
		v.rotation.y = _para_o_mar(fundo) + PI
		p._entrar_veiculo(v)
		_olhar(v.rotation.y, -0.2)
		await _tempo(1.9)
		await _foto("carro_afundando")
		await _tempo(3.4)
		await _foto("carro_submerso")
		p.swap_with_nearest()
		await _tempo(0.6)
		v.global_position.y = -40.0
		# passando rápido pela parte rasa
		var v2: Veiculo = m.veiculos[1]
		_por(raso + Vector3.UP * 3)
		v2.global_position = raso
		v2.rotation.y = _para_o_mar(raso) + PI * 0.5
		p._entrar_veiculo(v2)
		p.yaw = v2.rotation.y
		m.rig.yaw = v2.rotation.y + 0.6
		v2.velocidade = 15.0
		v2.velocity = -v2.global_basis.z * 15.0
		p.input.move = Vector2(0, 1)
		await _tempo(0.5)
		await _foto("carro_raso")
		p.swap_with_nearest()
	for par: Array in [["lago", 1, 2.0, 5.0], ["rio", 2, 0.8, 3.0], ["pantano", 3, 0.2, 0.7]]:
		if _quer(par[0]):
			var q := _ponto(par[1], par[2], par[3])
			_por(q)
			_olhar(0.9, -0.22)
			p.input.move = Vector2(0, 0.5)
			await _tempo(3.0)
			await _foto(par[0])
			_solta.global_position = q + Vector3(18, 7, 18)
			_solta.look_at(q + Vector3(-12, 0, -12))
			_solta.make_current()
			await _tempo(1.0)
			await _foto(par[0] + "_alto")
			m.rig.camera.make_current()
