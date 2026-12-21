extends Node
## Pulo de obstáculo/janela numa área de teste no alto do mapa: muro de 1 m e parede com janela
## (peitoril 0,94 m, verga 2,45 m — as medidas das casas). Jogador e bot. Uso: -- <pasta>
var m: MatchController
var falhas := 0
var pasta := ""
const BASE := Vector3(0, 600, 0)
var _cam: Camera3D
var _cerebro: BotBrain

func _ok(c: bool, t: String) -> void:
	print(("OK    " if c else "FALHA ") + t)
	if not c:
		falhas += 1

func _caixa(pai: Node, centro: Vector3, tam: Vector3, cor: Color) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = tam
	cs.shape = bx
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	mi.material_override = mat
	b.add_child(mi)
	pai.add_child(b)
	b.global_position = centro

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	var area := Node3D.new()
	m.add_child(area)
	_caixa(area, BASE + Vector3(0, -0.5, 0), Vector3(40, 1, 40), Color(0.5, 0.55, 0.5))
	# muro baixo (x = -6) e parede com janela (x = +6), ambos atravessando em z = 0
	_caixa(area, BASE + Vector3(-6, 0.5, 0), Vector3(3, 1.0, 0.3), Color(0.7, 0.6, 0.45))
	var cor := Color(0.85, 0.82, 0.75)
	_caixa(area, BASE + Vector3(6, 0.47, 0), Vector3(4, 0.94, 0.22), cor)            # peitoril
	_caixa(area, BASE + Vector3(6, 2.45 + 0.4, 0), Vector3(4, 0.8, 0.22), cor)        # verga
	_caixa(area, BASE + Vector3(4.55, 1.7, 0), Vector3(1.1, 1.51, 0.22), cor)    # laterais
	_caixa(area, BASE + Vector3(7.45, 1.7, 0), Vector3(1.1, 1.51, 0.22), cor)
	_caixa(area, BASE + Vector3(6, 4, 3), Vector3(0.1, 0.1, 0.1), cor)
	# Piso projetado para fora, com o peitoril a 1,84 m do terreno.
	_caixa(area, BASE + Vector3(12, 0.78, -1.625), Vector3(4, 0.24, 4), cor)
	_caixa(area, BASE + Vector3(12, 1.37, 0), Vector3(4, 0.94, 0.22), cor)
	_caixa(area, BASE + Vector3(12, 3.75, 0), Vector3(4, 0.8, 0.22), cor)
	# Segundo andar, sem laje externa.
	_caixa(area, BASE + Vector3(0, 2.88, 2), Vector3(4, 0.24, 4), cor)
	_caixa(area, BASE + Vector3(0, 3.47, 0), Vector3(4, 0.94, 0.22), cor)
	_caixa(area, BASE + Vector3(0, 5.85, 0), Vector3(4, 0.8, 0.22), cor)
	_caixa(area, BASE + Vector3(-12, 0.2, 0), Vector3(3, 0.4, 0.5), cor)
	for i in 5:
		var altura := 0.18 * (i + 1)
		_caixa(area, BASE + Vector3(-16, altura * 0.5, -i * 0.30), Vector3(3, altura, 0.30), cor)
	await get_tree().physics_frame
	await get_tree().physics_frame
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.espera_restante = 999.0       # o teste é longo: não deixa a partida começar
	_cerebro = m.brains[0]
	m.brains.clear()
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = BASE + Vector3(-12, 1.6, 0)
	cam.look_at(BASE + Vector3(0, 1.0, 0))
	cam.fov = 60
	cam.current = true
	_cam = cam
	var p := m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	await _pular(p, Vector3(-6, 0, 1.6), "muro de 1 m", "muro")
	await _pular(p, Vector3(6, 0, 1.6), "janela (vão de 1,51 m)", "janela")
	await _pular(p, Vector3(6, 0, 3.0), "janela automática sem apertar pular", "", true)
	p._set_stance(Actor.Stance.CROUCH)
	await _pular(p, Vector3(6, 0, 3.0), "janela automática agachado", "", true)
	p._set_stance(Actor.Stance.STAND)
	await _pular(p, Vector3(12, 0, 3.0), "janela com piso elevado", "", true)
	_ok(absf(p.global_position.y - BASE.y - 0.90) < 0.05, "pousou sobre o piso interno")
	await _pular(p, Vector3(0, 3, 1.6), "saída do segundo andar", "")
	_ok(absf(p._vault_fim.y - BASE.y - 3.96) < 0.05 and p._vault_fim.z < BASE.z - 0.4, "saiu no ar à altura do peitoril")
	await get_tree().create_timer(0.5).timeout
	_ok(p.is_on_floor() and absf(p.global_position.y - BASE.y) < 0.05, "caiu até o chão externo")
	_caixa(area, BASE + Vector3(0, 4.5, -0.68), Vector3(3, 3, 0.2), cor)
	await _sem_vault(p, Vector3(0, 3, 1.6), "janela alta com saída bloqueada")
	await _sem_vault(p, Vector3(-12, 0, 2), "degrau de 40 cm")
	await _sem_vault(p, Vector3(-16, 0, 2), "escada de cinco degraus")
	await _sem_vault(p, Vector3(6, 0, 2), "mirando", true)
	await _sem_vault(p, Vector3(-6, 0, 1.6), "aproximação a 45 graus", false, PI / 4.0)
	# parede inteira: não pode pular (sem vão)
	_caixa(area, BASE + Vector3(0, 1.5, -8), Vector3(4, 3, 0.3), cor)
	await get_tree().physics_frame
	await _sem_vault(p, Vector3(0, 0, -6), "parede sem vão")
	p.global_position = BASE + Vector3(0, 0.05, -6.4)
	p.reset_physics_interpolation()
	await get_tree().create_timer(0.3).timeout
	p.yaw = 0.0
	p.input.jump_pressed = true
	await get_tree().physics_frame
	_ok(not p.is_vaulting(), "parede alta sem vão: não atravessa")
	# bot pula a janela pelo próprio cérebro (anda até ela e pula)
	# bot: usa o próprio cérebro (_go_to + desvio de obstáculo) para chegar do outro lado da janela
	var bot: Actor = _cerebro.actor
	m.actors.erase(bot)
	bot.state = Actor.State.GROUND
	bot.visible = true
	bot.collision_layer = Actor.LAYER_ACTORS
	bot.input.move = Vector2.ZERO
	bot.input.sprint = false
	bot.velocity = Vector3.ZERO
	bot.global_position = BASE + Vector3(6, 0.05, 4.0)
	bot.reset_physics_interpolation()
	await get_tree().create_timer(0.4).timeout
	var pulou := false
	for i in 300:
		_cerebro._go_to(BASE + Vector3(6, 0, -6), get_physics_process_delta_time(), false)
		await get_tree().physics_frame
		pulou = pulou or bot.is_vaulting()
		if bot.global_position.z - BASE.z < -3.0:
			break
	bot.input.move = Vector2.ZERO
	await get_tree().create_timer(0.3).timeout
	var z := bot.global_position.z - BASE.z
	_ok(pulou and z < -0.5 and absf(bot.global_position.x - BASE.x - 6) < 1.0, "bot (cérebro) pula a janela sozinho (z=%.2f x=%.2f pulou=%s)" % [z, bot.global_position.x - BASE.x, pulou])
	await _deslizes(p)
	print("JANELA_FIM falhas=%d" % falhas)
	get_tree().quit()

func _sem_vault(a: Actor, pos: Vector3, nome: String, mirar := false, angulo := 0.0) -> void:
	a.global_position = BASE + pos + Vector3.UP * 0.05
	a.reset_physics_interpolation()
	a.velocity = Vector3.ZERO
	a.yaw = angulo
	a.input.aim = mirar
	a.input.move = Vector2.ZERO
	await get_tree().create_timer(0.2).timeout
	var pulou := false
	for i in 45:
		a.input.move = Vector2(0, 1)
		await get_tree().physics_frame
		pulou = pulou or a.is_vaulting()
	a.input.move = Vector2.ZERO
	a.input.aim = false
	_ok(not pulou, "sem vault automático: " + nome)

func _pular(a: Actor, pos: Vector3, nome: String, foto: String, automatico := false) -> void:
	a.global_position = BASE + pos + Vector3(0, 0.05, 0)
	a.reset_physics_interpolation()
	a.velocity = Vector3.ZERO
	a.yaw = 0.0
	a.input.jump_pressed = false
	a.input.move = Vector2.ZERO
	a.input.sprint = false
	await get_tree().create_timer(0.4).timeout
	var vez := 0
	var pulou := false
	var apertou := false
	for i in 120:
		a.input.move = Vector2(0, 1)
		a.yaw = 0.0
		# Nos casos manuais, aperta antes de entrar no raio do automático.
		if not automatico and not apertou and a.global_position.z - BASE.z < 1.34:
			a.input.jump_pressed = true
			apertou = true
		await get_tree().physics_frame
		if a.is_vaulting():
			pulou = true
			if pasta != "" and foto != "" and vez < 3:
				var u: float = a._vault_t
				if (vez == 0 and u > 0.2) or (vez == 1 and u > 0.45) or (vez == 2 and u > 0.75):
					var lado := Vector3(-3.4, 0.6, -0.2) if foto == "muro" else Vector3(-1.6, 0.9, -3.0)
					_cam.global_position = Vector3(BASE.x + (6.0 if foto == "janela" else -6.0), BASE.y, BASE.z) + Vector3(0, 0.6, 0) + lado
					_cam.look_at(Vector3(a.global_position.x, BASE.y + 1.0, a.global_position.z))
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [pasta, foto, vez])
					vez += 1
		elif pulou:
			break
	a.input.move = Vector2.ZERO
	for k in 6:
		await get_tree().create_timer(0.1).timeout
		print("  %s t=%.1f pos=%s vel=%s chao=%s mask=%d" % [a.name, k * 0.1, a.global_position - BASE, a.velocity, a.is_on_floor(), a.collision_mask])
	var z := a.global_position.z - BASE.z
	_ok(pulou and apertou != automatico and z < -0.5 and a.global_position.y > BASE.y - 0.3, "%s: passou para o outro lado (z=%.2f, y=%.2f)" % [nome, z, a.global_position.y - BASE.y])


## Deslize: termina na postura de antes (em pé correndo segue correndo; agachado segue agachado).
func _deslizes(p: Actor) -> void:
	for caso in ["correndo", "solta", "agachado"]:
		p.global_position = BASE + Vector3(-14, 0.05, 12)
		p.reset_physics_interpolation()
		p.velocity = Vector3.ZERO
		p.yaw = 0.0
		p._set_stance(Actor.Stance.CROUCH if caso == "agachado" else Actor.Stance.STAND)
		await get_tree().create_timer(0.2).timeout
		for i in 50:
			p.input.move = Vector2(0, 1)
			p.input.sprint = caso != "agachado"
			await get_tree().physics_frame
		p.input.slide_pressed = true
		await get_tree().physics_frame
		var deslizou := p.is_sliding()
		var fim := 0
		while p.is_sliding() and fim < 200:
			p.input.move = Vector2(0, 1) if caso != "solta" else Vector2.ZERO
			p.input.sprint = caso == "correndo"
			await get_tree().physics_frame
			fim += 1
		if caso == "solta":
			p.input.move = Vector2.ZERO
		for i in 30:
			p.input.move = Vector2(0, 1) if caso != "solta" else Vector2.ZERO
			p.input.sprint = caso == "correndo"
			await get_tree().physics_frame
		var vel := Vector2(p.velocity.x, p.velocity.z).length()
		match caso:
			"correndo":
				_ok(deslizou and p.stance == Actor.Stance.STAND and p.is_sprinting() and vel > p.movement.run_speed, "deslize correndo: volta em pé correndo (vel %.1f)" % vel)
			"solta":
				_ok(deslizou and p.stance == Actor.Stance.STAND and vel < 0.5, "deslize e solta: volta em pé parado (vel %.1f)" % vel)
			"agachado":
				_ok(deslizou and p.stance == Actor.Stance.CROUCH, "deslize agachado: termina agachado (deslizou=%s)" % deslizou)
	p.input.move = Vector2.ZERO
	p.input.sprint = false
	p._set_stance(Actor.Stance.STAND)
