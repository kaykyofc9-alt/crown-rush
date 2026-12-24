class_name PlayerController
extends Node
## Converte teclado/mouse e toque em ActorInput para o personagem do jogador.

const LOOK_DEG_PER_PIXEL := 0.12
const ASSIST_CONE_DEG := 6.0
const ASSIST_RANGE := 90.0

var actor: Actor
var rig: CameraRig
var touch: TouchControls
var arena: Node
var _mouse_look := Vector2.ZERO
var _aim_toggle := false
var assist := AimAssistController.new()

func setup(p_actor: Actor, p_rig: CameraRig, p_touch: TouchControls, p_arena: Node) -> void:
	actor = p_actor
	rig = p_rig
	touch = p_touch
	arena = p_arena
	AimAssistDebug.ligar(self, arena)
	Settings.assist_original = "--mira-original" in OS.get_cmdline_user_args()
	if not Settings.is_touch():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if Settings.is_touch():
		return
	if event is InputEventKey and event.pressed and not event.echo and actor != null:
		# modo construir: B liga/desliga; dentro dele 1/2/3 escolhem a peça
		if event.keycode == KEY_B and DestruicaoDados.CONSTRUCAO_ATIVA:
			actor.modo_construir = not actor.modo_construir
			Sfx.play("ui", -6.0)
			return
		if actor.modo_construir and event.keycode in [KEY_1, KEY_2, KEY_3]:
			actor.peca_construir = event.keycode - KEY_1
			return
		match event.keycode:
			KEY_5:
				actor.input.switch_to = Inventory.KIT
			KEY_6:
				actor.input.switch_to = Inventory.ENERGETICO
			KEY_7, KEY_8, KEY_9:
				actor.input.escudo = event.keycode - KEY_6   # 7 Guard, 8 Bastion, 9 Dome
			KEY_V:
				actor.input.escudo = -1                      # liga/desliga o último escudo
			KEY_G:
				# G: vai direto para a casa da granada (se tiver); na água, usa o drone
				if actor.agua.molhado():
					actor.input.drone_pressed = true
				elif actor.inventory.granada_slot != Inventory.SEM_CASA:
					actor.input.switch_to = actor.inventory.granada_slot
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_look += event.relative
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Curva de aceleração: movimentos pequenos são lineares (precisão), os grandes
## são ampliados (giro rápido). Ideia própria, ajustável pela sensibilidade.
## Curva escolhida nas configurações: Linear (bruta) ou Exponencial.
static func curva(px: float) -> float:
	if Settings.curva_mira == 0:
		return px
	return accel_curve(px)

static func accel_curve(px: float) -> float:
	# pequenos (< 3 px) ficam mais suaves (a²/3); grandes ganham aceleração
	var a := absf(px)
	var base := a * a / 3.0 if a < 3.0 else a
	var extra := maxf(a - 3.0, 0.0) * 0.8
	return signf(px) * (base + extra)

## Fantasma azul (vermelho se não puder) da peça no modo construir.
var _fantasma: MeshInstance3D
var _fantasma_mat: StandardMaterial3D
var _fantasma_chave := ""

func _atualizar_fantasma() -> void:
	var ativo := actor.modo_construir and actor.alive and actor.state == Actor.State.GROUND
	if not ativo:
		if _fantasma:
			_fantasma.visible = false
		return
	if _fantasma == null:
		_fantasma = MeshInstance3D.new()
		_fantasma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fantasma_mat = StandardMaterial3D.new()
		_fantasma_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fantasma_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fantasma_mat.no_depth_test = false
		_fantasma.material_override = _fantasma_mat
		arena.add_child(_fantasma)
	var forma: int = Construcao.FORMAS[actor.peca_construir]
	var mat := Construcao.material_para(actor.inventory, actor.material_construir)
	if mat < 0:
		mat = actor.material_construir
	var chave := "%d|%d" % [forma, mat]
	if chave != _fantasma_chave:
		_fantasma_chave = chave
		_fantasma.mesh = DestructiblePiece.malha(forma, mat, 0)
	var r := Construcao.alvo(actor, forma, actor.input.aim_dir.normalized())
	var xf: Transform3D = r.xf
	_fantasma.global_transform = Transform3D(xf.basis, xf * DestructiblePiece._centro_local(forma))
	var pode: bool = r.ok and Construcao.material_para(actor.inventory, actor.material_construir) >= 0
	_fantasma_mat.albedo_color = Color(0.3, 0.6, 1.0, 0.42) if pode else Color(1.0, 0.25, 0.2, 0.42)
	_fantasma.visible = true

## O clique que fecha o mapa não pode virar tiro.
var _solte_tiro := false

func _process(delta: float) -> void:
	if actor == null:
		return
	_atualizar_fantasma()
	if arena.autopilot:
		# Piloto automático (testes): a câmera só acompanha o bot.
		rig.yaw = lerp_angle(rig.yaw, actor.yaw, clampf(delta * 6.0, 0.0, 1.0))
		rig.pitch = lerpf(rig.pitch, clampf(actor.pitch, -0.5, 0.4) - 0.1, clampf(delta * 4.0, 0.0, 1.0))
		var weapon := actor.inventory.held()
		rig.zoom = weapon.data.zoom if weapon else 1.0
		rig.scoped = false
		return
	var inp := actor.input
	var look := Vector2.ZERO
	var touch_mode := Settings.is_touch() and touch != null
	if touch_mode:
		look = touch.take_look()
		inp.move = touch.move_vector()
		# Ao pilotar, puxar todo o analógico acelera. Só CORRER mergulha.
		inp.sprint = touch.sprint_lock if actor.state == Actor.State.PARACHUTE else touch.sprint_active()
		inp.fire = touch.is_down("fire")
		if touch.pressed("fire"):
			inp.fire_pressed = true
		inp.jump_held = touch.is_down("jump")
		if touch.pressed("jump"):
			inp.jump_pressed = true
			inp.exit_ship = true
		touch.na_agua = actor.agua.molhado() and actor.veiculo == null and actor.state == Actor.State.GROUND
		touch.nadando = actor.agua.nadando
		touch.tem_drone = actor.drone != null
		touch.tem_kit = actor.inventory.medkits > 0
		inp.mergulhar = actor.agua.nadando and touch.is_down("crouch")
		if touch.pressed("crouch") and not actor.agua.nadando:
			inp.crouch_pressed = true
		if touch.pressed("a_drone"):
			inp.drone_pressed = true
		if touch.pressed("a_kit"):
			inp.switch_to = Inventory.KIT
		if touch.pressed("prone"):
			inp.prone_pressed = true
		if touch.pressed("slide"):
			inp.slide_pressed = true
		touch.pode_mochila = actor.pode_mexer_mochila()
		if touch.pressed("mochila"):
			arena.mochila.abrir()
		if touch.pressed("reload"):
			inp.reload_pressed = true
		if touch.pressed("swap"):
			actor.swap_with_nearest()
		if touch.pressed("construir") and DestruicaoDados.CONSTRUCAO_ATIVA:
			actor.modo_construir = not actor.modo_construir
		if actor.modo_construir:
			for k in 3:
				if touch.pressed(["b_parede", "b_rampa", "b_piso"][k]):
					actor.peca_construir = k
			if touch.pressed("b_mat"):
				actor.material_construir = (actor.material_construir + 1) % 3
		touch.construindo = actor.modo_construir
		if touch.pressed("weapon"):
			inp.cycle_weapon = true
		if touch.pressed("aim"):
			_aim_toggle = not _aim_toggle
		rig.olho_livre = touch.is_down("olho")
		rig.olhar_tras = touch.is_down("tras") and actor.veiculo != null
		touch.dirigindo = actor.veiculo != null
		# mergulho só pelo botão de correr; o analógico para frente plana para frente
		inp.dive = false
		if touch.pressed("slot_m") or touch.pressed("hot0"):
			inp.switch_to = -1
		# segurar o botão da picareta: puxa a picareta e minera sem parar
		if touch.is_down("slot_m") and actor.inventory.current == -1:
			inp.fire = true
		for i in 3:
			if touch.pressed("hot%d" % (i + 1)):
				inp.switch_to = i
		if touch.pressed("hot4") or touch.pressed("heal"):
			inp.switch_to = Inventory.KIT
		if touch.pressed("hot5"):
			inp.switch_to = Inventory.ENERGETICO
		touch.tem_escudo = actor.escudo != null
		touch.escudo_ligado = actor.escudo.tipo if actor.escudo else 0
		for k in 3:
			if touch.pressed(["e_guard", "e_bastion", "e_dome"][k]):
				inp.escudo = k + 1
		inp.aim = _aim_toggle
	else:
		look = _mouse_look
		_mouse_look = Vector2.ZERO
		inp.move = Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_back", "move_forward"))
		inp.sprint = Input.is_action_pressed("sprint")
		inp.dive = inp.sprint
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		inp.fire = captured and Input.is_action_pressed("fire")
		if captured and Input.is_action_just_pressed("fire"):
			inp.fire_pressed = true
		inp.aim = captured and Input.is_action_pressed("aim")
		inp.jump_held = Input.is_action_pressed("jump")
		if Input.is_action_just_pressed("jump"):
			inp.jump_pressed = true
			inp.exit_ship = true
		inp.mergulhar = actor.agua.nadando and Input.is_action_pressed("crouch")
		if Input.is_action_just_pressed("crouch") and not actor.agua.nadando:
			inp.crouch_pressed = true
		if Input.is_action_just_pressed("prone"):
			inp.prone_pressed = true
		if Input.is_action_just_pressed("slide"):
			inp.slide_pressed = true
		if Input.is_action_just_pressed("reload"):
			if actor.modo_construir:
				actor.material_construir = (actor.material_construir + 1) % 3
			else:
				inp.reload_pressed = true
		if Input.is_action_just_pressed("heal"):
			inp.switch_to = Inventory.KIT
		if Input.is_action_just_pressed("interact"):
			actor.swap_with_nearest()
		rig.olho_livre = Input.is_action_pressed("olho_livre")
		rig.olhar_tras = Input.is_action_pressed("olhar_tras") and actor.veiculo != null
		for i in 3:
			if Input.is_action_just_pressed("slot_%d" % (i + 1)) and not actor.modo_construir:
				inp.switch_to = i
		if Input.is_action_just_pressed("slot_melee"):
			inp.switch_to = -1
		if Input.is_action_pressed("attack_pickaxe"):
			if actor.inventory.current == -1:
				inp.fire = true
			else:
				inp.switch_to = -1

	if actor.agua.molhado():
		_aim_toggle = false     # saiu da água: não volta mirando sozinho
	var no_mapa: bool = arena.mapa != null and arena.mapa.aberto
	if no_mapa:
		_solte_tiro = true
	elif _solte_tiro and not inp.fire:
		_solte_tiro = false          # soltou o botão depois de fechar o mapa: volta a atirar
		inp.fire_pressed = false     # clique rápido no X, apertado e solto no mesmo quadro
	if _solte_tiro:
		inp.fire = false
		inp.fire_pressed = false
	if no_mapa or arena.mochila != null and arena.mochila.aberta:
		# mexendo na mochila ou no mapa: anda, mas não atira, não mira e não gira a câmera
		inp.fire = false
		inp.fire_pressed = false
		inp.aim = false
		_aim_toggle = false
		look = Vector2.ZERO

	# Sensibilidade (geral e na mira) + curva de aceleração.
	var sens := Settings.sensitivity * (Settings.sens_mira(rig.zoom) if actor.aiming else (Settings.sens_livre if actor.state != Actor.State.GROUND else 1.0))
	if actor.aiming:
		# proporcional ao campo de visão da mira: o mesmo arrasto move a mira o mesmo tanto na tela
		sens *= rig.escala_sens_mira()
	var dx := curva(look.x) * LOOK_DEG_PER_PIXEL * sens
	var dy := curva(look.y) * LOOK_DEG_PER_PIXEL * sens * 0.85
	# giroscópio: inclinar o aparelho gira a câmera (valores já vêm na orientação da tela)
	var giro_on := touch_mode and Settings.giroscopio and (Settings.giro_quando == 0 or actor.aiming)
	if giro_on and not no_mapa:
		var g := Input.get_gyroscope()
		var gs := Settings.sens_giro * (Settings.sens_mira(rig.zoom) * rig.escala_sens_mira() if actor.aiming else 1.0)
		dx += rad_to_deg(-g.y * delta) * gs
		dy += rad_to_deg(-g.x * delta) * gs
	var held := actor.inventory.held()
	if not Settings.assist_original:
		if giro_on or no_mapa or (arena.mochila != null and arena.mochila.aberta) or arena.finished or arena.aquecendo:
			assist.desligar()
		else:
			var giro := assist.aplicar(dx, dy, delta, actor, rig, arena, inp.fire and held != null and held.mag > 0 and held.reloading <= 0.0, touch_mode)
			dx = giro.x
			dy = giro.y
	elif held and touch_mode and not giro_on and Settings.mira_assistida and Settings.aim_assist > 0.0:
		var t := _assist_target()
		if t != null:
			# Desacelera o giro em cima do alvo e puxa de leve quando atira.
			var slow := 1.0 - 0.35 * Settings.aim_assist
			dx *= slow
			dy *= slow
			if inp.fire:
				_pull_toward(t, delta)
	if actor.state == Actor.State.PARACHUTE:
		# Acompanhar o giro contínuo do analógico entre dois quadros de câmera.
		rig.yaw = actor.yaw
	rig.add_look(dx, dy)
	# dirigindo: a câmera volta sozinha para trás do veículo (CameraRig._veiculo)
	rig.notificar_olhar(look.length())

	rig.zoom = held.data.zoom if held else 1.0
	rig.scoped = held != null and held.data.scope_overlay
	rig.sprint_fov = actor.is_sprinting()
	actor.yaw = rig.yaw
	actor.pitch = rig.pitch
	if rig.olho_livre and actor.veiculo == null:
		# olho livre: a câmera olha em volta, mas o personagem e o tiro seguem para a frente
		inp.aim_origin = rig.aim_origin_base()
		inp.aim_dir = rig.aim_forward_base()
	else:
		inp.aim_origin = rig.aim_origin()
		inp.aim_dir = rig.aim_forward()
	if inp.exit_ship and actor.state == Actor.State.IN_SHIP:
		# O salto do balão não pode também abrir o planador.
		inp.jump_pressed = false
		inp.exit_ship = false
		arena.eject(actor)

func _assist_target() -> Actor:
	var best: Actor = null
	var best_ang := deg_to_rad(ASSIST_CONE_DEG)
	var origin := rig.camera.global_position
	var fwd := rig.aim_forward()
	for a in arena.actors:
		if a == actor or not a.alive or a.state != Actor.State.GROUND:
			continue
		var to: Vector3 = a.global_position + Vector3.UP * 1.1 - origin
		var dist := to.length()
		if dist > ASSIST_RANGE:
			continue
		var ang := fwd.angle_to(to / dist)
		if ang < best_ang:
			best_ang = ang
			best = a
	return best

func _pull_toward(t: Actor, delta: float) -> void:
	var to := t.global_position + Vector3.UP * 1.1 - rig.camera.global_position
	var want_yaw := atan2(-to.x, -to.z)
	var diff := wrapf(want_yaw - rig.yaw, -PI, PI)
	rig.yaw += clampf(diff, -1.0, 1.0) * delta * 2.5 * Settings.aim_assist * (1.0 if Settings.mira_assistida else 0.0)
