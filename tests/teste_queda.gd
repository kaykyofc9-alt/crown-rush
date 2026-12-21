extends Node
## godot --path . res://tests/teste_queda.tscn -- --sem-espera [pasta_fotos]
## A plataforma sem malha isola a altura AGL de telhados, árvores e relevo aleatório.
const PISO := 190.0
var m: MatchController
var p: Actor
var pasta := ""
var falhas := 0
var aberturas := 0
var pousos := 0
var erro_bot := INF
var abriu_bot := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--") and DisplayServer.get_name() != "headless":
			pasta = a
			DirAccess.make_dir_recursive_absolute(pasta)
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	var piso := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(850, 1, 850)
	forma.shape = caixa
	piso.position.y = PISO - 0.5
	piso.add_child(forma)
	add_child(piso)
	await get_tree().physics_frame
	p = m.player
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	p.parachute_opened.connect(func() -> void: aberturas += 1)
	p.landed_from_sky.connect(func() -> void: pousos += 1)
	await _espaco()
	_ok(p.state == Actor.State.SKYDIVE and not p.input.jump_pressed, "Espaço sai do balão sem abrir")
	if p.state == Actor.State.IN_SHIP:
		m.eject(p)
	p.global_position = Vector3(0, PISO + 151.0, 80)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.reset_physics_interpolation()
	m.rig.follow_actor(p)
	m.rig.yaw = 0.0
	m.rig.pitch = -0.38
	p.input.move = Vector2(0, 1)
	await _passos(120)
	_medir("queda livre", 18.0, 16.0, 1.1)
	_ok(p.state == Actor.State.SKYDIVE and aberturas == 0, "sem abertura antecipada")
	p.input.sprint = true
	await _passos(60)
	_ok(p.velocity.y < -24.0 and _horizontal() > 23.0, "mergulho livre avança e acelera")
	for i in 180:
		await get_tree().physics_frame
		if p.state == Actor.State.PARACHUTE:
			break
	var altura := p.global_position.y - PISO
	_ok(aberturas == 1 and altura <= 90.01 and altura >= 89.3, "abertura automática a %.2f m" % altura)
	p.input.sprint = false
	p.input.move = Vector2.ZERO
	await _passos(10)
	_ok(p.visual.abertura > 0.3 and p.visual.abertura < 0.65, "desdobrando a asa")
	await _foto("planador_abrindo", 2.47, -0.14)
	await _passos(48)
	_medir("cruzeiro", 17.0, 5.0)
	_ok(is_equal_approx(p.visual.abertura, 1.0), "asa aberta")
	await _foto("planador_aberto", 0.47, -0.55)
	await _foto("planador_barra", 2.48, -0.20)
	p.input.move = Vector2.RIGHT
	await _passos(42)
	_ok(p.velocity.x > 8.0 and p.visual.banco_asa > 0.3, "curva com inclinação")
	await _foto("planador_curva", -0.12, -0.29, true)
	p.input.move = Vector2(0, 1)
	await _passos(48)
	_medir("acelerado", 21.0, 6.5)
	p.input.move = Vector2(0, -1)
	await _passos(60)
	_medir("freio", 2.0, 4.0)
	p.input.move = Vector2.ZERO
	p.input.sprint = true
	await _passos(78)
	_medir("mergulho com asa", 28.0, 15.0)
	p.input.sprint = false
	await _espaco()
	await _passos(9)
	_ok(p.state == Actor.State.SKYDIVE and p.visual.abertura < 1.0 and p.visual.abertura > 0.0, "Espaço recolhe a asa")
	p.input.jump_pressed = true
	await _passos(26)
	_ok(p.state == Actor.State.SKYDIVE and aberturas == 1 and p.visual.abertura == 0.0, "recarga e queda sem reabertura automática")
	await _passos(2)
	_toque_pular()
	await _passos(40)
	_ok(p.state == Actor.State.PARACHUTE and aberturas == 2, "botão touch reabre após 0,6 s")
	_medir("reaberto", 17.0, 5.0)
	p.input.jump_pressed = true
	await _passos(38)
	p.input.jump_pressed = true
	await _passos(40)
	_ok(aberturas == 3 and p.state == Actor.State.PARACHUTE, "segundo ciclo completo")
	p.position.y = PISO + 11.8
	p.input.jump_pressed = true
	await _passos(2)
	_ok(p.state == Actor.State.PARACHUTE, "asa aberta permanece abaixo de 12 m")
	await _pousar()
	_ok(pousos == 1 and p.state == Actor.State.GROUND, "pouso de planador em GROUND")
	# Novo salto curto, sem passagem anterior pela marca automática.
	p.state = Actor.State.SKYDIVE
	p.position.y = PISO + 11.7
	p.velocity = Vector3.DOWN * 8.0
	p.input.jump_pressed = true
	await _passos(3)
	_ok(aberturas == 3 and p.state == Actor.State.SKYDIVE, "bloqueio automático e manual abaixo de 12 m")
	await _pousar()
	_ok(pousos == 2 and p.state == Actor.State.GROUND, "pouso em queda livre")
	p.state = Actor.State.SKYDIVE
	p.position.y = PISO + 110.0
	p.input.jump_pressed = true
	await _passos(2)
	_ok(aberturas == 4 and p.state == Actor.State.PARACHUTE, "abertura manual acima dos 90 m")
	await _teste_bot()
	print("QUEDA_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)

func _espaco() -> void:
	# O controle lê is_action_just_pressed no quadro de renderização.
	var tecla := InputEventKey.new()
	tecla.physical_keycode = KEY_SPACE
	tecla.keycode = KEY_SPACE
	tecla.pressed = true
	Input.parse_input_event(tecla)
	Input.flush_buffered_events()
	await get_tree().process_frame
	m.controller._process(1.0 / 60.0)
	var soltar := tecla.duplicate() as InputEventKey
	soltar.pressed = false
	Input.parse_input_event(soltar)
	Input.flush_buffered_events()
	await get_tree().physics_frame

func _toque_pular() -> void:
	var anterior := Settings.force_touch
	Settings.force_touch = true
	m.touch.visible = true
	var toque := InputEventScreenTouch.new()
	var tela := get_viewport().get_visible_rect().size
	var botao: Dictionary = m.touch._buttons.jump
	toque.position = tela * botao.anchor + botao.pos * (tela.y / TouchControls.REF_H)
	toque.pressed = true
	m.touch._input(toque)
	_ok(m.touch.is_down("jump"), "toque no botão de pular")
	m.controller._process(1.0 / 60.0)
	toque.pressed = false
	m.touch._input(toque)
	Settings.force_touch = anterior
	m.touch.visible = Settings.is_touch()

func _teste_bot() -> void:
	var b: BotBrain = m.brains[0]
	var bot := b.actor
	b.mode = BotBrain.Mode.SKY
	b._atalho_queda = false
	b._avaliou_pouso = false
	b.landing = Vector3(60, PISO, -60)
	bot.global_position = b.landing + Vector3(0, 98, 84)
	bot.velocity = Vector3.DOWN * 16.0
	bot.yaw = 0.0
	bot.state = Actor.State.SKYDIVE
	bot.visible = true
	bot.parachute_opened.connect(func() -> void: abriu_bot = true)
	bot.landed_from_sky.connect(func() -> void: erro_bot = bot.global_position.distance_to(b.landing))
	for i in 1500:
		await get_tree().physics_frame
		if is_finite(erro_bot):
			break
	_ok(abriu_bot and erro_bot < 6.0, "bot pousou a %.2f m do alvo" % erro_bot)

func _pousar() -> void:
	for i in 210:
		await get_tree().physics_frame
		if p.state == Actor.State.GROUND:
			return

func _horizontal() -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()

func _medir(nome: String, frente: float, desce: float, tolerancia := 0.2) -> void:
	var ok := absf(_horizontal() - frente) <= tolerancia and absf(-p.velocity.y - desce) <= tolerancia
	_ok(ok, "%s horizontal=%.2f descida=%.2f m/s" % [nome, _horizontal(), -p.velocity.y])

func _ok(cond: bool, nome: String) -> void:
	print(("OK    " if cond else "FALHA ") + nome)
	if not cond:
		falhas += 1

func _passos(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _foto(nome: String, angulo: float, elevacao: float, hud := false) -> void:
	if pasta.is_empty():
		return
	p.set_physics_process(false)
	m.hud.visible = hud
	m.touch.visible = false
	m.rig.yaw = p.rotation.y + angulo
	m.rig.pitch = elevacao
	var fov := m.camera_cfg.fov
	if not hud:
		m.camera_cfg.fov = 54.0 if nome == "planador_aberto" else 47.0
		m.rig.camera.fov = m.camera_cfg.fov
	await _passos(5)
	await RenderingServer.frame_post_draw
	m.camera_cfg.fov = fov
	m.rig.camera.fov = fov
	var caminho := pasta.path_join(nome + ".png")
	_ok(get_viewport().get_texture().get_image().save_png(caminho) == OK, caminho)
	p.set_physics_process(true)
