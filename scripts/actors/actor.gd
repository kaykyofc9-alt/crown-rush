class_name Actor
extends CharacterBody3D
## Personagem jogável (jogador ou bot). Só lê a intenção em `input`.
## Toda a lógica de movimento, combate e vida fica aqui; o visual é um nó
## separado (CharacterVisual) e a entrada vem de PlayerController ou BotBrain.

signal died(victim: Actor, killer: Actor, weapon_name: String, headshot: bool)
signal damaged(amount: float, headshot: bool, attacker: Actor)
signal dealt_damage(target: Actor, amount: float, headshot: bool, point: Vector3, shield_broke: bool)
signal vitals_changed
signal inventory_changed
signal landed_from_sky

enum State { IN_SHIP, SKYDIVE, PARACHUTE, GROUND, DEAD }
enum Stance { STAND, CROUCH, PRONE }

const LAYER_WORLD := 1
const LAYER_ACTORS := 2
## Parte de cima dos veículos (gaiola, para-brisa): bloqueia só personagens, não tiros.
const LAYER_VEICULO := 4
const MASCARA_CORPO := LAYER_WORLD | LAYER_VEICULO
## Vidraças das janelas: o corpo e as balas batem (e quebram), a visão dos bots atravessa.
const LAYER_VIDRO := 16
## Máscara do corpo em movimento (paredes, veículos e vidraças).
const MASCARA_MOVER := MASCARA_CORPO | LAYER_VIDRO
## O que uma bala acerta.
const MASCARA_BALA := LAYER_WORLD | LAYER_ACTORS | LAYER_VIDRO

var movement: MovementConfig
var rules: MatchConfig
var arena: Node            # MatchController (efeitos, loot, zona)
var veiculo: Veiculo = null   # dirigindo (sentado no assento do motorista)
var display_name := "Jogador"
var is_player := false
var team := 0
# --- rede (scripts/rede): fora do modo online nada disto muda nada
var humano := false             # controlado por uma pessoa: neste aparelho ou, no servidor, pela rede
var fantoche := false           # cliente: outro participante, movido pelo que o servidor manda
var rede_cliente := false       # dano, itens e abates só o servidor decide
var rede_servidor := false
var personagem := ""            # "" = escolhido aqui (perfil do jogador ou sorteio do bot)
var atraso_mira := 0            # servidor: passos entre o que a pessoa via e o presente, neste tiro
var pisando := false            # fantoche: está no chão

var input := ActorInput.new()
var state: State = State.IN_SHIP
var stance: Stance = Stance.STAND
var health := 100.0
var shield := 0.0
var max_health := 100.0
var max_shield := 100.0
var kills := 0
var damage_dealt := 0.0
var alive := true
var yaw := 0.0
var pitch := 0.0                 # radianos, positivo = olhar para cima
var aiming := false
var inventory: Inventory
var visual: CharacterVisual
var survived_time := 0.0
var place := 0

var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _coyote := 0.0
var _jump_buffer := 0.0
var _jump_hold := 0.0
var _peak_y := 0.0
var _was_on_floor := true
var _use_left := 0.0
var _use_kind := ""
var _pickup_timer := 0.0
var _last_attacker: Actor
var _last_attacker_time := -10.0
var _sprinting := false
var _ground_height_cache := 0.0
var _ground_check_timer := 0.0
var _rng := RandomNumberGenerator.new()

## Núcleo de Escudo (null até pegar o item) e drone Crow Lift (null até pegar).
var escudo: EscudoEnergia = null
var drone: DroneElevacao = null
## Água: nado, fôlego e o que pode ser feito molhado (scripts/water/).
var agua: SwimmingController
var hoodie_color := Color.WHITE   # cor da roupa (tinge a alma coletada pelo drone)

func setup(p_movement: MovementConfig, p_rules: MatchConfig, p_arena: Node, p_name: String, player: bool, hoodie: Color, melee: WeaponData) -> void:
	movement = p_movement
	rules = p_rules
	arena = p_arena
	display_name = p_name
	is_player = player
	humano = player or humano
	rede_cliente = arena.get("cliente") == true
	rede_servidor = arena.get("servidor") == true
	max_health = rules.player_max_health
	max_shield = rules.player_max_shield
	health = max_health
	shield = rules.start_shield
	inventory = Inventory.new(melee)
	agua = SwimmingController.new(self, WaterManager.CONFIG)
	_rng.randomize()
	collision_layer = LAYER_ACTORS
	collision_mask = MASCARA_MOVER
	floor_max_angle = deg_to_rad(movement.max_slope_deg)
	floor_snap_length = 0.35
	if not humano:
		max_slides = 3
	_capsule = CapsuleShape3D.new()
	_capsule.radius = movement.capsule_radius
	_capsule.height = movement.stand_height
	_shape = CollisionShape3D.new()
	_shape.shape = _capsule
	_shape.position.y = movement.stand_height * 0.5
	add_child(_shape)
	visual = CharacterVisual.new()
	visual.rotation.y = PI   # o modelo olha para +Z; o Actor olha para -Z
	if is_player:
		visual.top_level = true
		visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		visual.seguir = self
	add_child(visual)
	if is_player:
		hoodie = Catalogo.cor_item(Perfil.equipado_em("skins"))
	hoodie_color = hoodie
	# jogador: personagem escolhido; bots: os quatro misturados (fixo por bot)
	var quem: String = personagem
	if quem == "":
		quem = Perfil.personagem if is_player else ["ghost", "feminina", "benny", "aurora"][absi(hash(name)) % 4]
	personagem = quem
	visual.detalhe_arma = 8.0 if is_player else 1.0
	visual.build(hoodie, Color(0.2, 0.42, 0.95), quem if is_player else quem + "_bot")
	visual.set_weapon(inventory.held().data)
	Toon.set_range(visual, 140.0)

# ------------------------------------------------------------------ física
func _physics_process(delta: float) -> void:
	if fantoche:
		return
	_slide_k = 1.0
	if state == State.IN_SHIP:
		input.clear_pulses()
		return
	if not alive:
		# corpo parado no chão depois da animação de morte: para de simular e animar
		_morto_t += delta
		if _morto_t > 3.5 and is_on_floor():
			set_physics_process(false)
			return
		if _arremesso_t > 0.0:
			# atropelado: o corpo voa e rola até parar
			_fim_arremesso(delta)
			if is_on_floor():
				velocity.x *= 0.86
				velocity.z *= 0.86
		else:
			velocity.x = 0.0
			velocity.z = 0.0
		if WaterManager.dentro(global_position + Vector3.UP * 0.3):
			# na água o corpo afunda devagar (e para de simular depois de um tempo)
			velocity = velocity.lerp(Vector3(0, -0.35, 0), 1.0 - exp(-4.0 * delta))
			if _morto_t > 12.0:
				set_physics_process(false)
				return
		else:
			velocity.y -= movement.gravity * delta
		# já caído e parado: não precisa testar o chão a cada passo
		if _morto_t < 0.4 or not is_on_floor() or _arremesso_t > 0.0 or Engine.get_physics_frames() % 15 == _fase % 15:
			_slide()
		_pose_acc += delta
		var passo_m := _pose_step()
		if is_player or (passo_m > 0.0 and _pode_animar(passo_m)):
			visual.vel_local = Vector3.ZERO
			visual.update_pose(_pose_acc, 0.0, true, state, stance, 0.0, false, false, false)
			_pose_acc = 0.0
		return
	if veiculo:
		_dirigir(delta)
		return
	# bots longe da câmera ou sem perigo simulam em menos passos, com o tempo somado
	if not vai_simular():
		_skipped_delta += delta
		if _embalo and _desloc != Vector3.ZERO and _parede_t <= 0.0 and not is_on_wall():
			# passo pulado perto da câmera: o corpo segue no embalo (e é acertado no próximo)
			var e := _desloc * delta
			_adiantado += e
			global_position += e
		return
	if _adiantado != Vector3.ZERO:
		global_position -= _adiantado
		_adiantado = Vector3.ZERO
	delta += _skipped_delta
	var pos_ini := global_position
	_slide_k = delta / get_physics_process_delta_time()
	_skipped_delta = 0.0
	_hurt_timer -= delta
	survived_time += delta
	rotation.y = yaw
	if state == State.GROUND:
		_atualizar_piso(delta)
		_passos(delta)
		if not alive:
			return   # morreu na lava neste passo
	agua.atualizar(delta)
	if not alive:
		return   # afogou neste passo
	_pedidos_escudo()
	var no_drone := drone != null and drone.ativo() and drone.conduzir(delta)
	if not no_drone:
		match state:
			State.SKYDIVE, State.PARACHUTE:
				_sky_move(delta)
			State.GROUND:
				if agua.nadando and _vault_t < 0.0:
					agua.mover(delta)
				elif not _leve or not _mover_leve(delta):
					_ground_move(delta)
	# entrou na água neste mesmo passo: nem o tiro nem o item saem mais
	if not ((input.fire or input.fire_pressed or _use_left > 0.0) and agua.acabou_de_entrar()):
		_update_weapon(delta)
		_update_healing(delta)
	if not humano:
		_desloc = (global_position - pos_ini) / delta if state == State.GROUND and _vault_t < 0.0 else Vector3.ZERO
		if _desloc.length_squared() > 400.0:
			_desloc = Vector3.ZERO      # foi levado para outro lugar
		_escolher_lod(delta)
	_pickup_timer -= delta
	if _pickup_timer <= 0.0:
		_pickup_timer = 0.3 if _leve else 0.15
		_auto_pickup()
	# LOD de animação: longe da câmera a pose é atualizada com menos frequência;
	# além do alcance de visibilidade do modelo, não é atualizada.
	# (o jogador anima em _process, a cada quadro desenhado: ver _process)
	if not is_player:
		_pose_acc += delta
	var passo := _pose_step()
	if not is_player and passo > 0.0 and _pode_animar(passo):
		_atualizar_pose()
	input.clear_pulses()

## Animação do jogador a cada quadro DESENHADO (não a cada passo de física): a 60/90/120 Hz
## os passos de física (60/s) não caem um por quadro (às vezes 0, às vezes 2) e a pose andava
## aos trancos mesmo com o corpo interpolado.
func _process(delta: float) -> void:
	if not is_player:
		set_process(false)
		return
	visual.seguir_corpo()
	if not is_physics_processing() or state == State.IN_SHIP or not alive or veiculo:
		return
	_pose_acc += delta
	_atualizar_pose()

func _atualizar_pose() -> void:
	Medidor.poses += 1
	var hs := Vector2(velocity.x, velocity.z).length()
	var held := inventory.held()
	var v_anim := Vector3(velocity.x, 0.0, velocity.z)
	# encostado na parede com o controle empurrando: continua a animação de corrida
	# (corre no lugar), em vez de cair para "parado" e voltar a cada contato
	if state == State.GROUND and _empurrando_parede and _intencao.length() > hs:
		v_anim = _intencao
		hs = _intencao.length()
	visual.vel_local = visual.global_basis.inverse() * v_anim
	visual.vel_y = velocity.y
	visual.sliding = _slide_t > 0.0
	visual.segurando = inventory.held_item() if not agua.molhado() else ""
	visual.nado = 0 if not agua.nadando else (2 if agua.cabeca_submersa() else 1)
	visual.usando = using_item()
	visual.recarga = reload_progress() if held and held.reloading > 0.0 else -1.0
	visual.update_pose(_pose_acc, hs, is_on_floor() or agua.nadando or pisando, state, stance, pitch, aiming, held != null and (not held.is_melee() or input.fire), true)
	_pose_acc = 0.0

var _pose_acc := 0.0
var _morto_t := 0.0

## Ao volante: o carro recebe o analógico (frente/ré e esterço) e o pulo vira freio de mão;
## o personagem fica preso ao assento, sem arma na mão.
func _dirigir(delta: float) -> void:
	survived_time += delta
	_hurt_timer -= delta
	veiculo.comandar(input.move, input.jump_held)
	var a := veiculo.assento()
	global_transform = a
	velocity = veiculo.velocity
	agua.atualizar(delta)
	if not alive or veiculo == null:
		return
	aiming = false
	visual.dirigindo = true
	visual.volante = veiculo.ester / float(Veiculo.CONFIG.ester_max)
	visual.vel_local = Vector3.ZERO
	visual.vel_y = 0.0
	visual.sliding = false
	visual.update_pose(delta, 0.0, true, state, Stance.STAND, pitch, false, false, true)
	input.clear_pulses()

func veiculo_perto() -> Veiculo:
	if state != State.GROUND or not alive:
		return null
	for v in get_tree().get_nodes_in_group("veiculos"):
		if (v as Veiculo).pode_entrar(self):
			return v
	return null

func _entrar_veiculo(v: Veiculo) -> void:
	stance = Stance.STAND
	_slide_t = 0.0
	v.entrar(self)
	visual.set_weapon(null)

func _sair_veiculo() -> void:
	var v := veiculo
	v.sair(self)
	visual.dirigindo = false
	rotation = Vector3(0, yaw, 0)
	var held := inventory.held()
	visual.set_weapon(held.data if held and not agua.molhado() else null)
	inventory_changed.emit()
# ------------------------------------------------------------------ frequência da simulação
const SIM: SimulacaoConfig = preload("res://config/simulacao.tres")
## 1 = todo passo de física, 2 = um a cada dois...
var _lod := 1
var _fase := 0
var _lod_t := 0.0
var _leve := false                 # longe o bastante para o movimento leve
var _embalo := false               # perto o bastante para o passo pulado aparecer
var _desloc := Vector3.ZERO        # velocidade real do último passo
var _adiantado := Vector3.ZERO     # quanto o corpo andou no embalo desde então
## Tem inimigo na mira ou na lembrança (quem avisa é a IA).
var em_perigo := false

## A IA e o corpo usam a mesma conta: pensam e andam no mesmo passo. As fases são
## diferentes entre os bots, para o trabalho não cair todo no mesmo quadro.
func vai_simular() -> bool:
	return _lod <= 1 or humano or state != State.GROUND or (Engine.get_physics_frames() + _fase) % _lod == 0

## Servidor: esta pessoa manda os próprios comandos (o cérebro de bot fica de lado).
func humano_remoto() -> bool:
	return rede_servidor and humano

func promover() -> void:
	_lod = mini(_lod, SIM.passo_combate_longe)
	_lod_t = SIM.reavaliar

func _escolher_lod(delta: float) -> void:
	_lod_t -= delta
	if _lod_t > 0.0:
		return
	_lod_t = SIM.reavaliar
	var d := 0.0
	if rede_servidor:
		d = arena.distancia_publico(global_position)      # a pessoa mais perto, não a câmera
	else:
		var rig: CameraRig = arena.get("rig")
		if rig == null:
			_lod = 1
			return
		var rel := global_position - rig.camera.global_position
		d = rel.length()
		# na luneta o que está longe aparece perto
		if rig.zoom > 1.0 and rel.dot(-rig.camera.global_basis.z) > d * 0.94:
			d /= rig.zoom
	# folga: para piorar de nível precisa se afastar um pouco mais
	var f := 1.0 + SIM.histerese
	var n := SIM.passo_longe
	if d < SIM.perto * (f if _lod <= 1 else 1.0):
		n = 1
	elif d < SIM.ameaca * (f if _lod <= 2 else 1.0):
		n = 2
	elif d < SIM.medio * (f if _lod <= SIM.passo_medio else 1.0):
		n = SIM.passo_medio
	_leve = d > SIM.leve_desde
	_embalo = n == 2 and d < SIM.embalo_ate
	if n > SIM.passo_combate_longe and (em_perigo or _hurt_timer > 0.0):
		n = SIM.passo_combate_longe
	if n > SIM.passo_combate and (not is_on_floor() or _vault_t >= 0.0 or _slide_t > 0.0 or _rolar_t >= 0.0 or agua.nadando):
		n = SIM.passo_combate
	_lod = n

## Longe da câmera: anda com uma varredura do corpo e um raio no chão, no lugar do movimento com
## degraus, escalada e escorregão. Qualquer coisa no caminho -> devolve false e o passo sai
## pelo movimento completo; por isso ninguém atravessa parede nem terreno.
static var _raio_leve: PhysicsRayQueryParameters3D
static var _corpo_leve: PhysicsShapeQueryParameters3D
func _mover_leve(delta: float) -> bool:
	if not SIM.movimento_leve or not is_on_floor() or stance != Stance.STAND or agua.corpo != null or _piso != 0 \
			or _vault_t >= 0.0 or _slide_t > 0.0 or _rolar_t >= 0.0 or _arremesso_t > 0.0 or _jump_hold > 0.0 \
			or input.jump_pressed or input.crouch_pressed or input.prone_pressed or input.slide_pressed or velocity.y > 0.5:
		return false
	_slide_cd -= delta
	var quanto := input.move.limit_length(1.0).length()
	_sprinting = input.sprint and input.move.y > 0.5 and _use_left <= 0.0 and not aiming
	var vel := movement.sprint_speed if _sprinting else (movement.run_speed if quanto >= 0.55 else movement.walk_speed)
	if aiming:
		vel *= movement.aim_mult
	if _use_left > 0.0:
		vel *= movement.heal_mult
	var alvo := _wish_dir() * vel * (1.0 if quanto > 0.05 else 0.0)
	var hv := Vector2(velocity.x, velocity.z).move_toward(Vector2(alvo.x, alvo.z), movement.ground_accel * delta)
	var passo := Vector3(hv.x, 0.0, hv.y) * delta
	var comp := passo.length()
	if _raio_leve == null:
		_raio_leve = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, MASCARA_MOVER)
		_corpo_leve = PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = movement.capsule_radius
		cap.height = movement.stand_height - SIM.degrau_leve - 0.1
		_corpo_leve.shape = cap
		_corpo_leve.collision_mask = MASCARA_MOVER
	var esp := get_world_3d().direct_space_state
	var p := global_position
	if comp > 0.005:
		# o corpo inteiro (acima da altura de um degrau) precisa caber no caminho
		_corpo_leve.transform = Transform3D(Basis(), p + Vector3.UP * (SIM.degrau_leve + 0.05 + (_corpo_leve.shape as CapsuleShape3D).height * 0.5))
		_corpo_leve.motion = passo * ((comp + 0.05) / comp)
		if esp.cast_motion(_corpo_leve)[0] < 1.0:
			return false
	else:
		passo = Vector3.ZERO
	# chão sempre conferido, mesmo parado (a construção embaixo pode ter sido destruída)
	var q := _raio_leve
	q.from = p + passo + Vector3.UP * 1.0
	q.to = q.from + Vector3.DOWN * (1.0 + SIM.degrau_leve + comp)
	var chao := esp.intersect_ray(q)
	Medidor.raios += 2
	if chao.is_empty() or (chao.normal as Vector3).y < cos(floor_max_angle):
		return false
	var y: float = (chao.position as Vector3).y
	if y - p.y > SIM.degrau_leve + comp:
		return false
	if passo != Vector3.ZERO or absf(y - p.y) > 0.01:
		global_position = Vector3(p.x + passo.x, y, p.z + passo.z)
	velocity = Vector3(hv.x, 0.0, hv.y)
	_peak_y = global_position.y
	_was_on_floor = true
	_coyote = movement.coyote_time
	return true

## Bot além de "dist" metros da câmera (simulação a 30 Hz: longe, o passo dobrado não aparece).
func _longe_da_camera(dist: float) -> bool:
	var rig = arena.get("rig")
	if rig == null:
		return false
	return global_position.distance_squared_to(rig.camera.global_position) > dist * dist
var _slide_k := 1.0
## move_and_slide integra com o delta da física; quando o passo foi dobrado, escala a velocidade.
func _slide() -> void:
	if _slide_k == 1.0:
		move_and_slide()
		return
	velocity *= _slide_k
	move_and_slide()
	velocity /= _slide_k
var _skipped_delta := 0.0
var _hurt_timer := 0.0
static var _pose_quadro := -1
static var _pose_dt := 0.016
static var _pose_relogio := 0
static var _pose_pedidos := 0.0       # quantas poses o quadro atual pediria sem limite
static var _pose_aperto := 1.0        # > 1: gente demais por perto, todos animam um pouco menos
var _pose_ultimo := -1
var _pose_pediu := -1
## No máximo uma pose por quadro DESENHADO para cada bot (quando o aparelho engasga, a física
## roda várias vezes por quadro e a mesma pose era refeita à toa) e um teto para todos: com
## muita gente em volta o ritmo cai por igual, em vez de alguns ficarem parados.
func _pode_animar(passo: float) -> bool:
	var q := Engine.get_process_frames()
	if q != _pose_quadro:
		var agora := Time.get_ticks_usec()
		_pose_dt = clampf((agora - _pose_relogio) / 1.0e6 / maxi(q - _pose_quadro, 1), 0.004, 0.1)
		_pose_relogio = agora
		_pose_aperto = lerpf(_pose_aperto, maxf(_pose_pedidos / SIM.poses_por_quadro, 1.0), 0.3)
		_pose_pedidos = 0.0
		_pose_quadro = q
	if q != _pose_pediu:
		_pose_pediu = q
		_pose_pedidos += minf(_pose_dt / passo, 1.0)
	if q == _pose_ultimo or _pose_acc < minf(maxf(passo, _pose_dt) * _pose_aperto * 0.98, maxf(passo, SIM.pose_mais_lenta)):
		return false
	_pose_ultimo = q
	return true

## Intervalo entre atualizações de pose (0 = não animar: fora do alcance de visão).
func _pose_step() -> float:
	if rede_servidor:
		return 0.0      # ninguém olha o servidor
	if is_player:
		return 0.0001
	var rig = arena.get("rig")
	if rig == null:
		return 0.0001
	# Taxa da animação pela distância à câmera; fora da tela conta como 3x mais longe
	# (a pose de quem está atrás da câmera não aparece, só a sombra). Na sala de espera
	# ~30 bots ficam perto: a 60 Hz todos custavam ~11 ms por quadro no PC.
	var cam: Camera3D = rig.camera
	var rel := global_position - cam.global_position
	var d2 := rel.length_squared()
	if d2 > 4.0 and rel.dot(-cam.global_basis.z) < 0.45 * sqrt(d2):
		d2 *= 9.0
	if d2 < 15.0 * 15.0:
		return 0.0001
	if d2 < 40.0 * 40.0:
		return 1.0 / 30.0
	if d2 < 80.0 * 80.0:
		return 1.0 / 15.0
	if d2 < 150.0 * 150.0:
		return 1.0 / 8.0
	return 0.0

## A abertura automática vale uma vez por salto. Depois de cruzar a marca,
## fechar mantém a queda livre até o próximo comando, mesmo abaixo dos 90 m.
var mergulho := 0.0
var _auto_pendente := true
var recarga_asa := 0.0
var _rumo_asa := 0.0
var _freio_abertura := 0.0
signal parachute_opened

func _alternar_planador() -> void:
	recarga_asa = movement.glider_cooldown
	if state == State.PARACHUTE:
		state = State.SKYDIVE
		if is_player:
			Sfx.play("planador_fechar")
		return
	state = State.PARACHUTE
	_rumo_asa = yaw
	_freio_abertura = absf(velocity.y + movement.glider_fall) / maxf(movement.glider_deploy_time, 0.01)
	visual.tempo_abertura = movement.glider_deploy_time
	parachute_opened.emit()
	if is_player:
		Sfx.play("planador_abrir")

func _voar(delta: float) -> void:
	var m := input.move.limit_length(1.0)
	yaw -= m.x * movement.glider_turn * delta
	var erro := angle_difference(_rumo_asa, yaw)
	var giro := clampf(erro * 6.0, -movement.glider_turn, movement.glider_turn)
	_rumo_asa += giro * delta
	rotation.y = _rumo_asa
	# O personagem olha para +Z no espaço do modelo. Curva à direita abaixa -X.
	visual.banco_asa = lerpf(visual.banco_asa, -giro * 0.32, 1.0 - exp(-7.0 * delta))
	var acelerar := maxf(m.y, 0.0)
	var frear := maxf(-m.y, 0.0)
	var speed := lerpf(movement.glider_speed, movement.glider_fast_speed, acelerar)
	var fall := lerpf(movement.glider_fall, movement.glider_fast_fall, acelerar)
	speed = lerpf(speed, movement.glider_brake_speed, frear)
	fall = lerpf(fall, movement.glider_brake_fall, frear)
	mergulho = move_toward(mergulho, 1.0 if input.sprint or input.dive else 0.0, delta * 3.0)
	speed = lerpf(speed, movement.glider_dive_speed, mergulho)
	fall = lerpf(fall, movement.glider_dive_fall, mergulho)
	var atual := Vector2(velocity.x, velocity.z).length()
	var frente := Vector3.FORWARD.rotated(Vector3.UP, _rumo_asa)
	var horizontal := frente * move_toward(atual, speed, movement.glider_accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = move_toward(velocity.y, -fall, maxf(_freio_abertura, movement.glider_accel) * delta)
	if is_equal_approx(velocity.y, -fall):
		_freio_abertura = 0.0

func _sky_move(delta: float) -> void:
	recarga_asa = maxf(0.0, recarga_asa - delta)
	if input.jump_pressed and recarga_asa <= 0.0001:
		# Conferir a superfície atual ao apertar, inclusive sobre a borda de um telhado.
		_ground_check_timer = 0.0
		if global_position.y - ground_height_below() > movement.glider_min_height:
			_alternar_planador()
	if state == State.SKYDIVE:
		visual.banco_asa = move_toward(visual.banco_asa, 0.0, delta * 3.0)
		var dir := _wish_dir()
		var speed := movement.skydive_speed
		var quer := 1.0 if (input.dive or input.sprint) else 0.0
		mergulho = move_toward(mergulho, quer, delta * 1.6)
		# mergulhando: cai muito mais rápido E continua viajando para onde o analógico aponta
		# (mergulho em flecha: mais rápido para frente também, e responde mais rápido)
		var fall := lerpf(movement.skydive_fall, movement.skydive_dive_fall, mergulho)
		speed *= lerpf(1.0, 1.3, mergulho)
		var virar := movement.skydive_steer * lerpf(1.0, 1.6, mergulho)
		var target := dir * speed
		velocity.x = move_toward(velocity.x, target.x, virar * delta)
		velocity.z = move_toward(velocity.z, target.z, virar * delta)
		# acelera até a terminal; se estiver acima dela (saiu do mergulho), o ar freia
		var acc := movement.skydive_accel if -velocity.y < fall else movement.skydive_accel * 1.5
		velocity.y = move_toward(velocity.y, -fall, acc * delta)
	else:
		_voar(delta)
	visual.mergulho = mergulho
	_slide()
	var above := global_position.y - ground_height_below()
	if is_on_floor() or above < 0.4:
		if is_player and state == State.PARACHUTE:
			Sfx.play("planador_fechar", -4.0)
		state = State.GROUND
		_auto_pendente = true
		recarga_asa = 0.0
		visual.banco_asa = 0.0
		_was_on_floor = true
		_peak_y = global_position.y
		if not WaterManager.sobre_agua(global_position):
			visual.land()
			if arena.has_method("spawn_poeira"):
				arena.spawn_poeira(global_position, 1.0, true)
			if is_player:
				Sfx.play("land_forte")
		landed_from_sky.emit()
	elif _auto_pendente and above <= movement.parachute_open_height:
		_auto_pendente = false
		if state == State.SKYDIVE and above > movement.glider_min_height:
			_alternar_planador()

func _wish_dir() -> Vector3:
	var m := input.move.limit_length(1.0)
	return Vector3(m.x, 0.0, -m.y).rotated(Vector3.UP, yaw)

## Arremesso (atropelamento): perde o controle por "tempo" segundos e ignora a colisão com
## quem arremessou (o carro passa por baixo em vez de empurrar o corpo para o teto).
var _arremesso_t := 0.0
var _arremesso_de: PhysicsBody3D = null

func arremessar(v: Vector3, de: PhysicsBody3D = null, tempo := 0.9) -> void:
	if veiculo or state != State.GROUND:
		return
	if _vault_t >= 0.0:
		_vault_t = -1.0
		_vault_escalada = false
		visual.vault = -1.0
		visual.vault_escalada = false
		collision_mask = MASCARA_MOVER
	_slide_t = 0.0
	_rolar_t = -1.0
	visual.rolar = -1.0
	_jump_hold = 0.0
	velocity = v
	_arremesso_t = tempo
	if is_instance_valid(_arremesso_de):
		remove_collision_exception_with(_arremesso_de)
	_arremesso_de = de
	if de:
		add_collision_exception_with(de)
	if v.y > 0.0:
		global_position.y += 0.06
		_peak_y = global_position.y
	if alive:
		set_physics_process(true)

func _fim_arremesso(delta: float) -> void:
	_arremesso_t -= delta
	if _arremesso_t <= 0.0 and is_instance_valid(_arremesso_de):
		remove_collision_exception_with(_arremesso_de)
		_arremesso_de = null

func _ground_move(delta: float) -> void:
	if _vault_t >= 0.0:
		_pular_obstaculo(delta)
		return
	if _arremesso_t > 0.0:
		_fim_arremesso(delta)
	if _rolar_t >= 0.0:
		_rolar(delta)
		return
	var on_floor := is_on_floor()
	# pular perto de um obstáculo baixo/janela: apoia a mão e passa por cima
	if input.jump_pressed and on_floor and _slide_t <= 0.0 and stance != Stance.PRONE and _tentar_pular_obstaculo():
		return
	# no ar, segurando pular contra uma parede: agarra a borda (escalada/vault no meio do pulo)
	if not on_floor and (input.jump_pressed or input.jump_held) and velocity.y > -6.0 and _slide_t <= 0.0 \
			and input.move.y > 0.3 and Engine.get_physics_frames() >= _escalada_proxima:
		_escalada_proxima = Engine.get_physics_frames() + 3
		if _tentar_pular_obstaculo():
			return
	# Deslizar: botão próprio, correndo no chão.
	_slide_cd -= delta
	var hs := Vector2(velocity.x, velocity.z).length()
	var min_desl := movement.slide_min_speed if stance == Stance.STAND else movement.run_speed * movement.crouch_mult * 0.7
	if input.slide_pressed and not agua.na_agua() and on_floor and stance != Stance.PRONE and hs >= min_desl and _slide_t <= 0.0 and _slide_cd <= 0.0:
		_iniciar_deslize()
	if _slide_t > 0.0:
		_deslizar(delta, on_floor)
		_poeira_t -= delta
		if on_floor and _poeira_t <= 0.0 and arena.has_method("spawn_poeira"):
			_poeira_t = 0.07
			arena.spawn_poeira(global_position - velocity.normalized() * 0.3, clampf(Vector2(velocity.x, velocity.z).length() / 8.0, 0.0, 1.0), false)
		return
	# Posturas: agachar alterna; deitar alterna; pular levanta.
	if input.crouch_pressed:
		_set_stance(Stance.STAND if stance == Stance.CROUCH else Stance.CROUCH)
	if input.prone_pressed and agua.imersao < 0.35:
		_set_stance(Stance.STAND if stance == Stance.PRONE else Stance.PRONE)

	var m := input.move.limit_length(1.0)
	var amount := m.length()
	# O botão tem prioridade e não depende da cadência nem da velocidade.
	# Contamos quadros de física também nos bots que simulam a cada dois.
	if on_floor and not input.jump_pressed and stance != Stance.PRONE and not aiming and not input.aim \
			and m.y > 0.5 and hs > 2.0 and Engine.get_physics_frames() >= _vault_proximo:
		_vault_proximo = Engine.get_physics_frames() + (4 if _lod <= 1 else 6)
		# Uma sondagem por vez, alternando entre peitoris baixos e lajes suspensas.
		_vault_cintura_alta = not _vault_cintura_alta
		if _tentar_pular_obstaculo(false, VAULT_CINTURA_ALTA if _vault_cintura_alta else VAULT_CINTURA_BAIXA):
			return
	_sprinting = input.sprint and agua.pode_correr() and stance == Stance.STAND and m.y > 0.5 and not aiming and _use_left <= 0.0
	var speed := movement.run_speed
	if _sprinting:
		speed = movement.sprint_speed
	elif amount < 0.55:
		speed = movement.walk_speed
	match stance:
		Stance.CROUCH:
			speed *= movement.crouch_mult
		Stance.PRONE:
			speed *= movement.prone_mult
	if aiming:
		speed *= movement.aim_mult
	if _use_left > 0.0:
		speed *= movement.heal_mult
	speed *= agua.mult_andar()
	var target := _wish_dir() * speed * (1.0 if amount > 0.05 else 0.0)
	var hv := Vector2(velocity.x, velocity.z)
	var tv := Vector2(target.x, target.z)
	_intencao = Vector3(tv.x, 0.0, tv.y)
	_empurrando_parede = false
	if on_floor and (is_on_wall() or _parede_t > 0.0) and tv.length() > 0.5:
		# raspando a parede em ângulo: segue rente a ela com a velocidade cheia
		# (só projetar perdia até 30% da corrida e dava a sensação de travar); a
		# memória curta da parede evita alternar encosta/solta a cada quadro
		var wn := get_wall_normal() if is_on_wall() else _parede_n
		var n2 := Vector2(wn.x, wn.z).normalized()
		if absf(wn.y) < 0.3 and tv.dot(n2) < 0.0:
			_empurrando_parede = true
			var tg := tv - n2 * tv.dot(n2)
			if tg.length() > tv.length() * 0.4:
				tv = tg.normalized() * tv.length()
	var accel := movement.air_accel
	if on_floor:
		accel = movement.ground_accel if tv.length() >= hv.length() else movement.ground_decel
		if _piso == 1:   # gelo: escorrega
			accel = movement.ice_accel if tv.length() >= hv.length() else movement.ice_decel
	if _arremesso_t > 0.0:
		# no ar sem controle; no chão rola e perde velocidade
		accel = movement.ground_decel * 0.3 if on_floor else 0.0
		tv = Vector2.ZERO
	hv = hv.move_toward(tv, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.y

	# Pulo com coyote time e buffer; segurar mantém a subida por jump_hold_time.
	_coyote = movement.coyote_time if on_floor else _coyote - delta
	_jump_buffer = movement.jump_buffer if input.jump_pressed else _jump_buffer - delta
	if _jump_buffer > 0.0 and stance != Stance.STAND:
		_set_stance(Stance.STAND)
		_jump_buffer = 0.0
	elif _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = movement.jump_speed
		_jump_hold = movement.jump_hold_time
		_jump_buffer = 0.0
		_coyote = 0.0
		_cancel_use()
		if is_player:
			Sfx.play("jump", -4.0)
	if _jump_hold > 0.0:
		if input.jump_held:
			velocity.y = maxf(velocity.y, movement.jump_speed)
			_jump_hold -= delta
		else:
			_jump_hold = 0.0
	if not on_floor:
		velocity.y = maxf(velocity.y - movement.gravity * delta, -movement.max_fall_speed)
	# Degrau: para a base redonda da cápsula passar da quina, a subida avança um pouco além
	# do passo do quadro. Esse adiantamento é devolvido nos quadros seguintes (o corpo espera
	# o passo normal "alcançá-lo"), senão a escada inteira era subida bem mais rápido que o chão.
	# O visual fica atrás do corpo exatamente o quanto falta devolver: anda em ritmo constante.
	var k_slide := _slide_k
	_degrau_adiant_ant = _degrau_adiant
	visual.degrau_ant = visual._degrau
	if _degrau_adiant != Vector3.ZERO:
		var passo := Vector2(velocity.x, velocity.z).length() * delta
		if passo < 0.002 or not on_floor:
			_degrau_adiant = _degrau_adiant.move_toward(Vector3.ZERO, 2.5 * delta)
		else:
			var pago := minf(_degrau_adiant.length(), passo)
			_degrau_adiant = _degrau_adiant.move_toward(Vector3.ZERO, pago)
			_slide_k *= maxf(1.0 - pago / passo, 0.02)
	var antes := global_position
	var queria := Vector3(velocity.x, 0.0, velocity.z)
	_slide()
	if is_on_wall() and _intencao.length() > 0.5:
		var wn2 := get_wall_normal()
		if absf(wn2.y) < 0.3 and Vector2(_intencao.x, _intencao.z).dot(Vector2(wn2.x, wn2.z)) < 0.0:
			_empurrando_parede = true
	# lembra a última parede encostada (um meio-fio na quina com ela não pode travar)
	_parede_t -= delta
	for i in get_slide_collision_count():
		var sc := get_slide_collision(i)
		var nrm := sc.get_normal()
		if sc.get_collider() is Vidracas:
			# atravessou a vidraça: quebra (e segue no mesmo ritmo no próximo passo)
			if queria.length() > 1.0:
				(sc.get_collider() as Vidracas).quebrar(sc.get_collider_shape_index(), sc.get_position(), queria.normalized())
				# o vidro não segura o corpo: segue com o mesmo impulso (no ar também)
				velocity.x = queria.x
				velocity.z = queria.z
			continue
		if absf(nrm.y) <= 0.3:
			_parede_n = Vector3(nrm.x, 0.0, nrm.z).normalized()
			_parede_t = 0.12
	if on_floor and velocity.y <= 0.5:
		var y0 := global_position.y
		# "delta" já soma os passos pulados: só desconta o adiantamento do degrau
		_subir_degrau(antes, queria * delta * (_slide_k / k_slide))
		if global_position.y > y0 + 0.02:
			# subiu o degrau: segue no mesmo ritmo (a batida na quina zerava a velocidade)
			velocity.x = queria.x
			velocity.z = queria.z
	_slide_k = k_slide
	visual.degrau_fisica(delta)

	# Dano de queda.
	var now_floor := is_on_floor()
	if not now_floor:
		_peak_y = maxf(_peak_y, global_position.y)
	elif not _was_on_floor:
		var drop := _peak_y - global_position.y
		if drop < movement.roll_min_height or _arremesso_t > 0.0:
			visual.land()
		if drop > 1.6 and not agua.na_agua() and arena.has_method("spawn_poeira"):
			arena.spawn_poeira(global_position, clampf(drop / 10.0, 0.0, 1.0), true)
		if drop > movement.fall_damage_min_height:
			take_damage((drop - movement.fall_damage_min_height) * movement.fall_damage_per_meter, null, false, "Queda", true)
		if drop >= movement.roll_min_height and alive and not agua.na_agua() and _arremesso_t <= 0.0:
			_iniciar_rolamento()
		if is_player:
			Sfx.play("land_forte" if drop > 5.0 else "land", -3.0)
	if now_floor:
		_peak_y = global_position.y
	_was_on_floor = now_floor

# ------------------------------------------------------------------ água
## Chamados por SwimmingController. Entrou na água (qualquer profundidade): para tudo que é
## de combate. Nada é gasto: a recarga interrompida não tira munição, a granada fica.
func _guardar_na_agua() -> void:
	aiming = false
	_golpe_pendente = 0.0
	_mira_parada = 0.0
	modo_construir = false
	if escudo and escudo.ligado():
		escudo.desligar()
	if _use_kind != "medkit":
		_cancel_use()
	var w := inventory.held()
	if w:
		w.reloading = 0.0
	visual.set_weapon(null)
	inventory_changed.emit()

## Saiu da água: a arma que estava na mão volta. Se o botão de tiro continuou apertado,
## só atira depois de soltar.
func _sacar_fora_da_agua() -> void:
	_soltar_gatilho = humano         # bots não têm "botão preso"
	var w := inventory.held()
	if veiculo == null and alive:
		visual.set_weapon(w.data if w else null)
	if w:
		w.cooldown = maxf(w.cooldown, 0.3)
	inventory_changed.emit()
var _soltar_gatilho := false

func _comecar_nado() -> void:
	_slide_t = 0.0
	_rolar_t = -1.0
	visual.rolar = -1.0
	_jump_hold = 0.0
	_jump_buffer = 0.0
	_coyote = 0.0
	_sprinting = false
	_capsula_nado()

## Nadando o corpo fica quase deitado na superfície: cápsula curta, sem as pernas.
const NADO_ALTURA := 1.15
const NADO_CENTRO := 1.0
func _capsula_nado() -> void:
	if _capsule.height != NADO_ALTURA:
		_capsule.height = NADO_ALTURA
		_shape.position.y = NADO_CENTRO

## Voltou a dar pé (ou saiu): cápsula normal, com os pés no chão.
func _terminar_nado() -> void:
	stance = Stance.PRONE     # força refazer a cápsula
	_set_stance(Stance.STAND)
	_peak_y = global_position.y
	if _vault_t >= 0.0 or state != State.GROUND or not alive:
		return
	var falta := agua._chao_y - global_position.y
	if falta > 0.0 and falta < 0.7:
		global_position.y += falta + 0.01
		visual.degrau(falta)

## Queda de muito alto: rola no chão na direção em que vinha. A velocidade é a do próprio
## clipe (os pés e o ombro não patinam) e o controle volta quando ele fica de pé.
const ROLAR_INI := 0.5    # no clipe: pés tocam o chão
const ROLAR_FIM := 1.55   # no clipe: já em pé, saindo andando
var _rolar_t := -1.0
var _rolar_dir := Vector3.ZERO

func _iniciar_rolamento() -> void:
	_rolar_t = ROLAR_INI
	_rolar_dir = Vector3(velocity.x, 0.0, velocity.z)
	_rolar_dir = _rolar_dir.normalized() if _rolar_dir.length() > 1.0 else -global_basis.z
	_set_stance(Stance.STAND)
	_cancel_use()
	_sprinting = false
	_jump_buffer = 0.0

func _rolar(delta: float) -> void:
	_rolar_t += delta * movement.roll_speed
	var v := _rolar_dir * GhostRig.rolar_vel(_rolar_t) * movement.roll_speed
	velocity = Vector3(v.x, maxf(velocity.y - movement.gravity * delta, -movement.max_fall_speed), v.z)
	_slide()
	visual.degrau_fisica(delta)
	var d := _rolar_dir.rotated(Vector3.UP, -yaw)
	visual.rolar_ang = atan2(-d.x, -d.z)
	var chao := is_on_floor()
	if chao:
		_peak_y = global_position.y
	_was_on_floor = chao
	# acabou, ou rolou para fora de uma beirada (cai normalmente dali)
	if _rolar_t >= ROLAR_FIM or not alive or (not chao and ground_height_below() < global_position.y - 0.6):
		_rolar_t = -1.0
	visual.rolar = _rolar_t

func rolando() -> bool:
	return _rolar_t >= 0.0

## Mãos ocupadas: rolando ou pendurado no drone não atira nem recarrega.
func maos_ocupadas() -> bool:
	return rolando() or (drone != null and drone.fase == DroneElevacao.Fase.SUBINDO)

var _parede_n := Vector3.ZERO
var _intencao := Vector3.ZERO
var _empurrando_parede := false
var _parede_t := 0.0
var _slide_t := 0.0
var _poeira_t := 0.0
var _slide_cd := 0.0
var _slide_dir := Vector3.ZERO

## Postura e corrida de antes do deslize: ao terminar, volta exatamente como estava
## (em pé correndo -> em pé correndo; agachado -> agachado).
var _desl_postura := Stance.STAND
var _desl_correndo := false

func _iniciar_deslize() -> void:
	_desl_postura = stance
	_desl_correndo = _sprinting
	_slide_t = movement.slide_time
	_slide_dir = Vector3(velocity.x, 0.0, velocity.z).normalized()
	var v := _slide_dir * movement.sprint_speed * movement.slide_boost
	velocity.x = v.x
	velocity.z = v.z
	_sprinting = false
	_cancel_use()
	_capsule.height = maxf(movement.crouch_height, movement.capsule_radius * 2.0)
	_shape.position.y = _capsule.height * 0.5
	if is_player:
		Sfx.play("land", -6.0)

## Desliza em linha reta perdendo velocidade; pular sai do deslize com impulso.
func _deslizar(delta: float, on_floor: bool) -> void:
	_slide_t -= delta
	var k := clampf(_slide_t / movement.slide_time, 0.0, 1.0)
	# curva k^1,5: mantém a velocidade por mais tempo (deslize ~5,8 m em vez de ~4 m)
	var vel := lerpf(movement.slide_end_speed, movement.sprint_speed * movement.slide_boost, pow(k, 1.5))
	velocity.x = _slide_dir.x * vel
	velocity.z = _slide_dir.z * vel
	if not on_floor:
		velocity.y = maxf(velocity.y - movement.gravity * delta, -movement.max_fall_speed)
	var pulou := input.jump_pressed and on_floor
	if pulou:
		velocity.y = movement.jump_speed
		_slide_t = 0.0
	_slide()
	if _slide_t <= 0.0:
		_slide_t = 0.0
		_slide_cd = movement.slide_cooldown
		var volta := Stance.STAND if pulou else _desl_postura
		if volta == Stance.STAND and not _cabe_em_pe():
			volta = Stance.CROUCH       # deslizou para baixo de algo: levanta quando der
		stance = Stance.PRONE           # força refazer a cápsula
		_set_stance(volta)
		if volta == Stance.STAND and not pulou:
			# continua no ritmo de antes: correndo segue correndo, andando segue andando
			var quer := input.move.limit_length(1.0)
			if quer.length() > 0.1:
				var vel_alvo := movement.sprint_speed if (_desl_correndo and input.sprint) else movement.run_speed
				var dir := _wish_dir().normalized()
				var hv := Vector2(velocity.x, velocity.z)
				if hv.length() < vel_alvo:
					velocity.x = dir.x * vel_alvo
					velocity.z = dir.z * vel_alvo
				_sprinting = _desl_correndo and input.sprint
	_was_on_floor = is_on_floor()

## Sobe degraus e ressaltos baixos: se o movimento horizontal foi barrado, tenta o mesmo
## passo mais alto (até step_height) e desce até o piso. Sem isso a cápsula trava em
## quinas de escada, soleiras e meio-fios.
func degrau_adiant_interp() -> Vector3:
	if _degrau_adiant == Vector3.ZERO and _degrau_adiant_ant == Vector3.ZERO:
		return Vector3.ZERO
	return _degrau_adiant_ant.lerp(_degrau_adiant, Engine.get_physics_interpolation_fraction())
var _degrau_adiant := Vector3.ZERO   # avanço extra da última subida, ainda não devolvido
var _degrau_adiant_ant := Vector3.ZERO   # o mesmo no passo de física anterior (interpolação)
var _degrau_falhou_pos := Vector3.INF
var _degrau_falhou_dir := Vector3.ZERO

func _subir_degrau(antes: Vector3, queria: Vector3) -> void:
	var feito := Vector3(global_position.x - antes.x, 0.0, global_position.z - antes.z)
	var falta := queria - feito
	if queria.length() < 0.004 or falta.length() < queria.length() * 0.35:
		return
	# empurrando a mesma parede sem degrau: não refaz os 3–5 testes de colisão a cada passo
	# (bot preso numa parede gastava ~1,6 ms por quadro só aqui)
	var dq := queria.normalized()
	if global_position.distance_squared_to(_degrau_falhou_pos) < 0.0025 and dq.dot(_degrau_falhou_dir) > 0.97:
		return
	_degrau_falhou_pos = global_position
	_degrau_falhou_dir = dq
	var xf := global_transform
	var alt := movement.step_height
	if test_move(xf, Vector3.UP * alt):
		return
	var cima := xf.translated(Vector3.UP * alt)
	# Direção do controle e, encostado numa parede, a direção em que o corpo desliza por ela
	# (sem isso, um meio-fio junto da parede trava a corrida: o teste para a frente bate na parede).
	var dirs: Array[Vector3] = [queria.normalized()]
	var normais: Array[Vector3] = []
	for i in get_slide_collision_count():
		var nrm := get_slide_collision(i).get_normal()
		if absf(nrm.y) <= 0.3:
			normais.append(Vector3(nrm.x, 0.0, nrm.z).normalized())
	if _parede_t > 0.0:
		normais.append(_parede_n)
	for nrm in normais:
		var tang := queria - nrm * queria.dot(nrm)
		if tang.length() > queria.length() * 0.3:
			dirs.append(tang.normalized())
	var mov := Vector3.ZERO
	for dir in dirs:
		# avança o suficiente para a base arredondada da cápsula passar da quina
		var tenta: Vector3 = dir * maxf(falta.length(), movement.capsule_radius * 0.7)
		var cv := KinematicCollision3D.new()
		var bateu := test_move(cima, tenta, cv)
		if bateu and cv.get_collider() is Vidracas:
			# vitrine sobre um peitoril baixo: subindo no peitoril, o corpo quebra o vidro
			# (a forma desligada só sai da física no próximo passo: tenta de novo lá)
			(cv.get_collider() as Vidracas).quebrar(cv.get_collider_shape_index(), cv.get_position(), dir)
			_degrau_falhou_pos = Vector3.INF
			return
		if not bateu:
			mov = tenta
			break
	if mov == Vector3.ZERO:
		return
	var frente := cima.translated(mov)
	var col := KinematicCollision3D.new()
	if not test_move(frente, Vector3.DOWN * (alt + 0.06), col):
		return
	if col.get_normal().y < cos(floor_max_angle):
		# contato na quina: confere o piso com um raio no centro
		var o := frente.origin + Vector3.UP * 0.05
		var q := PhysicsRayQueryParameters3D.create(o, o + Vector3.DOWN * (alt + 0.2), collision_mask, [get_rid()])
		var h := get_world_3d().direct_space_state.intersect_ray(q)
		if h.is_empty() or (h.normal as Vector3).y < cos(floor_max_angle):
			return
	var final := frente.translated(col.get_travel())
	var sobe := final.origin.y - xf.origin.y
	if sobe < 0.03 or sobe > alt + 0.01:
		return
	global_position = final.origin
	# quanto passou de onde o passo do quadro levaria (devolvido nos próximos quadros)
	var alem := Vector3(final.origin.x - antes.x, 0.0, final.origin.z - antes.z) - queria
	if alem.dot(queria) > 0.0:
		_degrau_adiant = (_degrau_adiant + alem).limit_length(0.8)
	velocity.y = 0.0
	_degrau_falhou_pos = Vector3.INF   # subiu: a memória só vale para tentativas que falharam
	visual.degrau(sobe)

# ------------------------------------------------------------------ pular obstáculo / janela
## Pulo de obstáculo (estilo "vault"): a mão apoia no topo, o corpo passa encolhido por cima
## e cai do outro lado. Se o obstáculo é fundo (caixote, muro largo), sobe em cima dele.
## O caminho é validado com a física antes; durante o movimento a colisão fica desligada e o
## corpo segue a trajetória (por isso passa no vão da janela, onde a cápsula em pé não cabe).
var _vault_t := -1.0
var _vault_dur := 0.6
var _vault_ini := Vector3.ZERO
var _vault_fim := Vector3.ZERO
var _vault_topo := 0.0
var _vault_mao := Vector3.ZERO
var _vault_subir := false
var _vault_vel := 0.0
var _vault_dir := Vector3.ZERO
var _vault_yaw := 0.0
var _vault_borda := 0.0          # distância horizontal do início até a borda
var _vault_prof := 0.0
var _vault_motivo := ""
var _vault_apoio := Vector3.ZERO
var _vault_proximo := 0
var _vault_cintura_alta := false
## Escalada: borda acima de VAULT_ALTURA_JANELA (até ESCALADA_MAX) só com o botão de pular.
## Salta, agarra a borda, fica pendurado um instante, puxa o corpo e sobe (ou passa por cima
## de um muro fino e desce do outro lado).
var _vault_escalada := false
var _vault_saliencia := 0.0
var _vault_desvio := Vector3.ZERO     # passo para o lado (travessa no meio da janela)
var _escalada_proxima := 0
const ESCALADA_MAX := 3.7
const VAULT_CINTURA_ALTA := 0.9
const VAULT_CINTURA_BAIXA := 0.65
const VAULT_COS_ANGULO := 0.819152 # cos(35°)
const VAULT_ALTURA_JANELA := 2.1
signal vaulted

## Trajetória do pulo de obstáculo em fases: [avanço horizontal, altura relativa ao início].
## 0–0,25 corre até a borda subindo (mãos plantam com o quadril na altura do topo);
## 0,25–0,55 passa o quadril por cima com as pernas encolhidas; 0,55–1 desce e pousa.
static func vault_curva(u: float, borda: float, prof: float, total: float, topo: float, fim_y: float, subir: bool) -> Vector2:
	var k1 := smoothstep(0.0, 0.25, u)
	var k2 := smoothstep(0.25, 0.55, u)
	var k3 := smoothstep(0.55, 1.0, u)
	var meio := borda + (prof * 0.5 if not subir else 0.25)
	var h := lerpf(lerpf(lerpf(0.0, maxf(borda - 0.4, 0.0), k1), meio, k2), total, k3)
	var y1 := maxf(0.0, topo - 0.7)
	var y2 := topo - (0.05 if not subir else -0.02)
	var y := lerpf(0.0, y1, k1)
	y = lerpf(y, y2, k2)
	if subir:
		y = lerpf(y, fim_y, smoothstep(0.55, 0.8, u))
	else:
		y = lerpf(y, fim_y, smoothstep(0.62, 1.0, u))
	return Vector2(h, y)

## Trajetória da escalada [avanço horizontal, altura relativa ao início]:
## 0–0,2 salta e agarra (pés a 1,85 m abaixo da borda, peito a 25 cm da parede); 0,2–0,38 pendurado;
## 0,38–0,72 puxa o corpo (pés chegam perto da borda); 0,72–1 passa por cima e fica no topo
## ("subir") ou cruza o muro e desce do outro lado.
static func escalada_curva(u: float, encosto: float, borda: float, total: float, topo: float, fim_y: float, subir: bool) -> Vector2:
	var pend := maxf(topo - 1.85, 0.0)
	var s1 := clampf(u / 0.2, 0.0, 1.0)
	var y := lerpf(0.0, pend, 1.0 - (1.0 - s1) * (1.0 - s1))
	var h := lerpf(0.0, maxf(encosto, 0.0), smoothstep(0.0, 0.2, u))
	y -= sin(clampf((u - 0.2) / 0.18, 0.0, 1.0) * PI) * 0.04
	var kp := smoothstep(0.38, 0.72, u)
	y = lerpf(y, topo - 0.75, kp)
	h = lerpf(h, maxf(borda - 0.2, h), kp)
	if subir:
		y = lerpf(y, fim_y, smoothstep(0.72, 0.9, u))
	else:
		y = lerpf(y, topo + 0.05, smoothstep(0.72, 0.84, u))
		y = lerpf(y, fim_y, smoothstep(0.84, 1.0, u))
	h = lerpf(h, total, smoothstep(0.72, 1.0, u))
	return Vector2(h, y)

func is_climbing() -> bool:
	return _vault_t >= 0.0 and _vault_escalada

func is_vaulting() -> bool:
	return _vault_t >= 0.0

## Só verifica se dá para pular o obstáculo à frente agora.
func pode_pular_obstaculo() -> bool:
	return is_on_floor() and _vault_t < 0.0 and _tentar_pular_obstaculo(true)

## Com cintura_auto positiva usa apenas essa altura para iniciar o teste automático.
## No botão, se a primeira parede não serve, procura a janela mais acima: casa elevada ou em
## barranco (a parede só começa a 1,5–2 m do chão) e rodapé/base saliente embaixo da janela.
func _tentar_pular_obstaculo(so_testar := false, cintura_auto := 0.0) -> bool:
	if _tentar_pular_em(so_testar, cintura_auto, 0.0):
		return true
	if cintura_auto > 0.0 or _vault_motivo in ["degrau", "teto"]:
		return false
	var motivo := _vault_motivo
	for piso: float in [1.35, 1.75, 2.25, 2.75, 3.25]:
		if _tentar_pular_em(so_testar, 0.0, piso):
			return true
	# andando de lado, mas olhando para a janela: vale para onde olha
	if Vector2(velocity.x, velocity.z).length() >= 0.8:
		for piso: float in [0.0, 1.35, 1.75, 2.25, 2.75, 3.25]:
			if _tentar_pular_em(so_testar, 0.0, piso, true):
				return true
	_vault_motivo = motivo
	return false

## acima > 0: só vale parede atingida nessa altura e borda acima dela.
func _tentar_pular_em(so_testar: bool, cintura_auto: float, acima: float, olhar := false) -> bool:
	_vault_motivo = ""
	var automatico := cintura_auto > 0.0
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = [get_rid()]
	var f := Vector3(velocity.x, 0.0, velocity.z)
	var velocidade := f.length()
	if velocidade < 0.8 or olhar:
		f = Vector3(-sin(yaw), 0.0, -cos(yaw))
	f = f.normalized()
	var pe := global_position
	# correndo, alcança a parede de mais longe (o pulo começa antes)
	var alcance := movement.capsule_radius + 0.75
	if automatico:
		# Mantém tempo para duas sondagens mesmo na corrida rápida.
		alcance = maxf(alcance, movement.capsule_radius + velocidade * 0.14)
	else:
		alcance += velocidade * 0.1
	# 1) Prioriza o peitoril, não a borda do piso elevado que avança para fora.
	var cintura := cintura_auto if automatico else maxf(VAULT_CINTURA_BAIXA, acima)
	var origem := pe + Vector3.UP * cintura
	var raio := PhysicsRayQueryParameters3D.create(origem, origem + f * alcance, MASCARA_CORPO, ex)
	var parede := space.intersect_ray(raio)
	if acima == 0.0 and (parede.is_empty() or absf(parede.normal.y) >= 0.5):
		# No automático, só o peito (peitoril cuja borda cai entre as duas sondagens).
		for h: float in ([1.15] if automatico else [1.15, 0.3]):
			raio.from = pe + Vector3.UP * h
			raio.to = raio.from + f * alcance
			parede = space.intersect_ray(raio)
			if parede and absf(parede.normal.y) < 0.5:
				break
	if parede.is_empty() or absf(parede.normal.y) >= 0.5:
		_vault_motivo = "sem_parede"
		return false
	# A laje de uma casa elevada pode avançar cerca de 28 cm antes da
	# janela. Confere o peito sem buscar uma segunda parede distante.
	raio.from = pe + Vector3.UP * maxf(1.25, acima)
	raio.to = raio.from + f * alcance
	var peito := space.intersect_ray(raio)
	if peito and absf(peito.normal.y) < 0.5:
		var recuo: float = (peito.position - parede.position).dot(f)
		if recuo > 0.05 and recuo < 0.40:
			parede = peito
	if automatico:
		var frente := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var contra: Vector3 = -parede.normal
		if f.dot(contra) < VAULT_COS_ANGULO or frente.dot(contra) < VAULT_COS_ANGULO \
				or _wish_dir().normalized().dot(contra) < VAULT_COS_ANGULO:
			_vault_motivo = "angulo"
			return false
	var borda: Vector3 = parede.position
	# 2) Primeiro abaixo da verga dos pagodes menores. Se começar dentro
	# da parede, procura mais alto (peitoril com o piso acima do terreno).
	var dentro := borda + f * 0.09
	raio.from = Vector3(dentro.x, pe.y + maxf(1.5, acima + 0.05), dentro.z)
	raio.to = Vector3(dentro.x, pe.y + maxf(0.25, acima - 0.05), dentro.z)
	raio.hit_from_inside = true
	var th := space.intersect_ray(raio)
	if (th.is_empty() or (th.normal as Vector3).y < 0.7) and acima < VAULT_ALTURA_JANELA:
		raio.from.y = pe.y + VAULT_ALTURA_JANELA + 0.08
		th = space.intersect_ray(raio)
	if (th.is_empty() or (th.normal as Vector3).y < 0.7) and not automatico:
		# borda alta (muro, laje, beiral reto): só escalando
		raio.from.y = pe.y + ESCALADA_MAX + 0.1
		th = space.intersect_ray(raio)
	if th.is_empty() or (th.normal as Vector3).y < 0.7:
		_vault_motivo = "sem_topo"
		return false
	var topo: float = th.position.y
	_vault_apoio = th.position
	var alt := topo - pe.y
	var escalada := alt > VAULT_ALTURA_JANELA
	if alt < 0.45 or alt > ESCALADA_MAX or (escalada and automatico):
		_vault_motivo = "degrau" if alt < 0.45 else "alto"
		return false
	var saliencia := 0.0     # quanto a laje/soleira abaixo da janela avança para fora da parede
	if escalada:
		var livre_de := pe.y + 1.0
		if acima > 0.0:
			raio.hit_from_inside = false
			raio.from = Vector3(borda.x, pe.y + 0.6, borda.z) - f * 0.06
			raio.to = Vector3(raio.from.x, topo - 0.75, raio.from.z)
			var laje := space.intersect_ray(raio)
			if laje:
				raio.from = Vector3(pe.x, laje.position.y + 0.05, pe.z)
				raio.to = Vector3(borda.x, laje.position.y + 0.05, borda.z)
				var ponta := space.intersect_ray(raio)
				if ponta:
					saliencia = clampf((borda - ponta.position).dot(f), 0.0, 9.0)
				raio.from = Vector3(borda.x, topo - 0.1, borda.z) - f * 0.06
				raio.to = Vector3(raio.from.x, laje.position.y, raio.from.z)
				var cima := space.intersect_ray(raio)
				livre_de = (cima.position.y if cima else laje.position.y) + 0.05
				# laje larga demais para alcançar o peitoril, ou janela sem espaço para os pés
				if saliencia > 0.6 or topo - livre_de < 0.6:
					_vault_motivo = "beiral"
					return false
		# o corpo sobe encostado na parede: nada pode estar por cima (beiral, varanda, toldo)
		# (rente à face da parede e na frente do corpo pendurado)
		raio.hit_from_inside = false
		for recuo: float in [0.06, movement.capsule_radius + 0.08]:
			var corpo := borda - f * recuo
			raio.from = Vector3(corpo.x, livre_de, corpo.z)
			raio.to = Vector3(corpo.x, topo - 0.03, corpo.z)
			if space.intersect_ray(raio):
				_vault_motivo = "beiral"
				return false
		raio.hit_from_inside = true
	# O corpo sobe antes de passar a borda: entre o pé e a parede não pode haver laje
	# por cima (de pé numa carteira, um salto de 2 m atravessava o forro até o sótão).
	if topo + 0.3 > pe.y + 1.0:
		raio.hit_from_inside = false
		for k: float in [0.0, 0.5]:
			var corpo := pe.lerp(Vector3(borda.x, pe.y, borda.z) - f * (0.12 + saliencia), k)
			raio.from = Vector3(corpo.x, pe.y + 1.0, corpo.z)
			raio.to = Vector3(corpo.x, topo + 0.3, corpo.z)
			if space.intersect_ray(raio):
				_vault_motivo = "teto"
				return false
		raio.hit_from_inside = true
	var degrau_antes := false
	if not escalada and automatico and alt <= 1.6:
		# Uma escada pode interceptar a cintura vários degraus à frente.
		# Se o primeiro espelho está mais perto, deixa o passo normal subir.
		raio.from = pe + Vector3.UP * 0.3
		raio.to = Vector3(borda.x, raio.from.y, borda.z) - f * 0.08
		degrau_antes = not space.intersect_ray(raio).is_empty()
		if degrau_antes and alt < 1.1:
			_vault_motivo = "degrau"
			return false
	# Só uma janela com verga justifica um apoio mais alto ou uma
	# segunda borda depois da laje. Uma escada comum segue a pé.
	if (alt > 1.6 and not escalada) or degrau_antes:
		raio.from = _vault_apoio + Vector3.UP * 0.1
		raio.to = _vault_apoio + Vector3.UP * 3.3
		if space.intersect_ray(raio).is_empty():
			_vault_motivo = "degrau" if degrau_antes else "alto"
			return false
	# 3) Na passagem o personagem recolhe as pernas. O menor pagode tem
	# 1,06 m de vão. No pouso ainda é preciso caber agachado por inteiro.
	var desvio := Vector3.ZERO
	if not _cabe_no_vao(_vault_apoio):
		# De frente para a travessa do meio (ou para o batente): passa pelo vão livre ao lado.
		var lado := Vector3(-f.z, 0.0, f.x)
		for k: float in [0.2, -0.2, 0.35, -0.35, 0.5, -0.5, 0.7, -0.7, 0.9, -0.9]:
			var ap := _vault_apoio + lado * k
			raio.hit_from_inside = true
			raio.from = ap + Vector3.UP * 0.4
			raio.to = ap - Vector3.UP * 0.12
			var h3 := space.intersect_ray(raio)
			if h3.is_empty() or (h3.normal as Vector3).y < 0.7:
				continue
			ap = h3.position
			# nada pode impedir o passo para o lado, do lado de cá
			raio.from = pe + Vector3.UP * 1.0
			raio.to = raio.from + lado * (k + signf(k) * 0.25)
			if not space.intersect_ray(raio).is_empty():
				continue
			if _cabe_no_vao(ap):
				desvio = lado * k
				_vault_apoio = ap
				topo = ap.y
				alt = topo - pe.y
				borda += desvio
				pe += desvio
				break
		if desvio == Vector3.ZERO:
			_vault_motivo = "vao_obstruido"
			return false
	# 4) profundidade do obstáculo
	var prof := 0.09
	for d: float in [0.35, 0.6, 0.85, 1.1, 1.4]:
		var pt := borda + f * d
		raio.from = Vector3(pt.x, topo + 0.3, pt.z)
		raio.to = Vector3(pt.x, topo - 0.15, pt.z)
		var h2 := space.intersect_ray(raio)
		if h2 and absf((h2.position as Vector3).y - topo) < 0.15:
			prof = d
		else:
			break
	var subir := prof >= 1.4 or (escalada and prof >= 0.85)
	var fim: Vector3
	if subir:
		var ate := movement.capsule_radius + 0.45
		if escalada:
			ate = minf(ate, prof - 0.2)
		fim = Vector3(borda.x, topo + 0.02, borda.z) + f * ate
	else:
		var alem := borda + f * (prof + movement.capsule_radius + 0.3)
		raio.from = Vector3(alem.x, topo + 0.3, alem.z)
		raio.to = Vector3(alem.x, pe.y - 2.5, alem.z)
		var ch := space.intersect_ray(raio)
		if ch.is_empty() and escalada:
			_vault_motivo = "sem_piso_alem"
			return false
		if ch.is_empty():
			# Janela alta: sai na altura do peitoril. A gravidade e o dano
			# de queda voltam a valer assim que termina a animação.
			raio.from = _vault_apoio + Vector3.UP * 0.1
			raio.to = _vault_apoio + Vector3.UP * 3.3
			if space.intersect_ray(raio).is_empty():
				_vault_motivo = "sem_piso_interno"
				return false
			fim = Vector3(alem.x, topo + 0.02, alem.z)
		elif (ch.normal as Vector3).y < cos(floor_max_angle):
			_vault_motivo = "pouso_obstruido"
			return false
		else:
			fim = (ch.position as Vector3) + Vector3(0, 0.02, 0)
	_vault_motivo = _pouso_impedido(raio, pe, topo, fim)
	if _vault_motivo != "" and not subir:
		# Móvel ou divisória logo atrás da janela: pousa mais perto dela ou um pouco para o lado.
		var ao_lado := Vector3(-f.z, 0.0, f.x)
		for k: Vector2 in [Vector2(0.08, 0.0), Vector2(0.3, 0.4), Vector2(0.3, -0.4), Vector2(0.05, 0.4), Vector2(0.05, -0.4),
				Vector2(0.3, 0.8), Vector2(0.3, -0.8), Vector2(0.02, 0.8), Vector2(0.02, -0.8), Vector2(0.75, 0.0)]:
			var pt := borda + f * (prof + movement.capsule_radius + k.x) + ao_lado * k.y
			raio.from = Vector3(pt.x, topo + 0.3, pt.z)
			raio.to = Vector3(pt.x, pe.y - 2.5, pt.z)
			var ch2 := space.intersect_ray(raio)
			if ch2.is_empty() or (ch2.normal as Vector3).y < cos(floor_max_angle):
				continue
			var fim2: Vector3 = (ch2.position as Vector3) + Vector3(0, 0.02, 0)
			if _pouso_impedido(raio, pe, topo, fim2) != "":
				continue
			# indo em diagonal, o corpo cruza a janela um pouco ao lado: tem de caber ali também
			var d0 := Vector2(borda.x - pe.x, borda.z - pe.z).length() + 0.1
			var cruza := pe.lerp(fim2, clampf(d0 / maxf(Vector2(fim2.x - pe.x, fim2.z - pe.z).length(), 0.01), 0.0, 1.0))
			if k.y != 0.0 and not _cabe_no_vao(Vector3(cruza.x, topo, cruza.z)):
				continue
			fim = fim2
			_vault_motivo = ""
			break
		if _vault_motivo != "" and prof >= 0.6 and not automatico:
			# base larga com parede atrás (caixa, sacada): sobe nela; dali a janela fica na altura certa
			var em_cima := Vector3(borda.x, topo + 0.02, borda.z) + f * minf(prof * 0.5, 0.5)
			if _livre(em_cima, movement.crouch_height, 0.25):
				fim = em_cima
				subir = true
				_vault_motivo = ""
	if _vault_motivo != "":
		return false
	if fim.distance_squared_to(pe) > 0.0001 and not subir:
		f = Vector3(fim.x - pe.x, 0.0, fim.z - pe.z).normalized()
	if so_testar:
		return true
	# começa: vidraça no vão da janela quebra na passagem (raios na altura da borda e do peito)
	for hy in [topo + 0.3, topo + 0.8]:
		var a0 := Vector3(pe.x, hy, pe.z)
		var a1 := Vector3(fim.x, hy, fim.z)
		for k in 2:
			var hv := space.intersect_ray(PhysicsRayQueryParameters3D.create(a0, a1, LAYER_VIDRO))
			if not Vidracas.tentar(hv, f):
				break
	_vault_t = 0.0
	_vault_ini = pe - desvio
	_vault_desvio = desvio
	_vault_fim = fim
	_vault_topo = topo
	_vault_mao = Vector3(borda.x, topo, borda.z) + f * (0.04 if escalada else 0.1)
	_vault_subir = subir
	_vault_escalada = escalada
	_vault_saliencia = saliencia
	_vault_dir = f
	_vault_yaw = atan2(-f.x, -f.z)
	_vault_dur = 0.5 + alt * 0.18 + (0.12 if subir else 0.0)
	if escalada:
		_vault_dur = 1.05 + (alt - VAULT_ALTURA_JANELA) * 0.15 + (0.0 if subir else 0.15)
	_vault_borda = Vector2(borda.x - pe.x, borda.z - pe.z).length()
	_vault_prof = prof
	_vault_vel = clampf(velocidade, movement.walk_speed, movement.sprint_speed)
	velocity = Vector3.ZERO
	collision_mask = 0
	_jump_buffer = 0.0
	_cancel_use()
	if is_player:
		Sfx.play("jump", -6.0)
	vaulted.emit()
	return true

## A colisão fica desligada durante a animação. Não transpor uma parede fina encostada no
## obstáculo, mesmo se o ponto final estiver livre.
func _pouso_impedido(raio: PhysicsRayQueryParameters3D, pe: Vector3, topo: float, fim: Vector3) -> String:
	raio.from = Vector3(pe.x, topo + 0.5, pe.z)
	raio.to = Vector3(fim.x, topo + 0.5, fim.z)
	if get_world_3d().direct_space_state.intersect_ray(raio):
		return "passagem_bloqueada"
	return "" if _livre(fim, movement.crouch_height, movement.capsule_radius * 0.9) else "pouso_obstruido"

## O corpo encolhido passa por cima deste ponto do peitoril? Na segunda tentativa desconta o
## caixilho de baixo, que fica alguns centímetros acima do peitoril (os pés passam por cima).
func _cabe_no_vao(ap: Vector3) -> bool:
	return _livre(ap + Vector3.UP * 0.01, minf(movement.crouch_height, 0.98), 0.27) \
		or _livre(ap + Vector3.UP * 0.13, 0.88, 0.25)

func _livre(base: Vector3, altura: float, raio: float) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = raio
	cap.height = maxf(altura, raio * 2.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform = Transform3D(Basis(), base + Vector3(0, cap.height * 0.5 + 0.03, 0))
	q.collision_mask = MASCARA_CORPO
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _pular_obstaculo(delta: float) -> void:
	_vault_t = minf(_vault_t + delta / _vault_dur, 1.0)
	var u := _vault_t
	rotation.y = _vault_yaw
	var plano := Vector3(_vault_fim.x - _vault_ini.x - _vault_desvio.x, 0.0, _vault_fim.z - _vault_ini.z - _vault_desvio.z)
	var c: Vector2
	if _vault_escalada:
		c = escalada_curva(u, _vault_borda - 0.25 - _vault_saliencia, _vault_borda, plano.length(), _vault_topo - _vault_ini.y, _vault_fim.y - _vault_ini.y, _vault_subir)
	else:
		c = vault_curva(u, _vault_borda, _vault_prof, plano.length(), _vault_topo - _vault_ini.y, _vault_fim.y - _vault_ini.y, _vault_subir)
	global_position = _vault_ini + plano.normalized() * c.x + _vault_desvio * smoothstep(0.0, 0.3, u) + Vector3(0, c.y, 0)
	visual.vault = u
	visual.vault_subir = _vault_subir
	visual.vault_escalada = _vault_escalada
	# sons da escalada: mãos batendo na borda e o esforço de subir (perto do jogador)
	if _vault_escalada:
		var antes := u - delta / _vault_dur
		for marca: float in [0.16, 0.42]:
			if antes < marca and u >= marca:
				var nome := "agarrar" if marca < 0.3 else "escalar"
				if is_player:
					Sfx.play(nome, -4.0)
				else:
					Sfx.play_at(nome, global_position + Vector3.UP * 1.5, -2.0)
	visual.vault_mao = _vault_mao + Vector3(0, 0.07, 0)   # punho um pouco acima da palma
	if u >= 1.0:
		_vault_t = -1.0
		_vault_escalada = false
		visual.vault = -1.0
		visual.vault_escalada = false
		collision_mask = MASCARA_MOVER
		var volta := Stance.STAND if _cabe_em_pe() else Stance.CROUCH
		stance = Stance.PRONE
		_set_stance(volta)
		# sai andando/correndo na mesma direção
		var quer := input.move.length() > 0.1
		var v := _vault_dir * (_vault_vel if quer else movement.walk_speed * 0.6)
		velocity = Vector3(v.x, -1.0, v.z)
		_was_on_floor = true
		_peak_y = global_position.y
		visual.land()
		reset_physics_interpolation()

## Há espaço para ficar em pé aqui? (cápsula em pé sem bater em nada)
func _cabe_em_pe() -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = movement.capsule_radius * 0.9
	cap.height = movement.stand_height
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform = Transform3D(Basis(), global_position + Vector3(0, movement.stand_height * 0.5 + 0.05, 0))
	q.collision_mask = MASCARA_CORPO
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func is_sliding() -> bool:
	return _slide_t > 0.0

func _set_stance(s: Stance) -> void:
	if s == stance:
		return
	stance = s
	var h := movement.stand_height
	match s:
		Stance.CROUCH:
			h = movement.crouch_height
		Stance.PRONE:
			h = movement.prone_height
	_capsule.height = maxf(h, movement.capsule_radius * 2.0)
	_shape.position.y = _capsule.height * 0.5

func is_sprinting() -> bool:
	return _sprinting

func eye_position() -> Vector3:
	var h := 1.55 if _slide_t <= 0.0 else 0.95
	if agua and agua.nadando:
		return global_position + Vector3.UP * WaterManager.CONFIG.boca
	match stance:
		Stance.CROUCH:
			h = 1.0
		Stance.PRONE:
			h = 0.45
	return global_position + Vector3.UP * h

## Centro do peito para a assistência de mira: proporcional à altura do pescoço da postura
## atual (em pé, agachado, deitado, nadando) e baixo no deslize, como a hitbox.
func ponto_peito() -> Vector3:
	var h := (head_line() if _slide_t <= 0.0 else minf(head_line(), 0.95)) * AimAssistController.CFG.altura_peito
	return (get_global_transform_interpolated().origin if is_inside_tree() else global_position) + Vector3.UP * h

func head_line() -> float:
	if agua and agua.nadando:
		return 1.3
	match stance:
		Stance.CROUCH:
			return movement.head_line_crouch
		Stance.PRONE:
			return movement.head_line_prone
	return movement.head_line_stand

## Altura do chão abaixo do personagem (raio para baixo, com cache curto).
func ground_height_below() -> float:
	_ground_check_timer -= get_physics_process_delta_time()
	if _ground_check_timer > 0.0:
		return _ground_height_cache
	_ground_check_timer = 0.1
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 400.0, LAYER_WORLD)
	var hit := space.intersect_ray(q)
	_ground_height_cache = hit.position.y if hit else 0.0
	# sobre a água, a superfície é o "chão" de quem cai ou plana
	if WaterManager.atual:
		_ground_height_cache = maxf(_ground_height_cache, WaterManager.atual.superficie(global_position.x, global_position.z))
	return _ground_height_cache

# ------------------------------------------------------------------ armas
func _update_weapon(delta: float) -> void:
	# bot sem nada para fazer com a arma: não refaz a conta toda
	if not humano and _arma_quieta(delta):
		return
	if agua.molhado():
		_itens_na_agua()
		return
	if input.drone_pressed and drone != null:
		usar_drone()
	if not input.fire:
		_soltar_gatilho = false
	if input.switch_to != -2:
		modo_construir = false
		_select_slot(input.switch_to)
	if input.cycle_weapon:
		modo_construir = false
		_cancel_use()
		inventory.cycle()
		_on_weapon_changed()
	if modo_construir and state == State.GROUND and alive:
		aiming = false
		if input.fire_pressed or input.fire:
			construir_agora()
		return
	if maos_ocupadas():
		aiming = false
		return
	var w := inventory.held()
	if w == null:
		aiming = false
		_mira_parada = 0.0
		if input.fire_pressed and inventory.current == inventory.granada_slot and inventory.granadas > 0:
			_arremessar_granada()
		elif input.fire_pressed and inventory.current == inventory.drone_slot and drone != null:
			usar_drone()
		elif input.fire_pressed and inventory.current >= Inventory.KIT:
			start_heal(inventory.current)
		return
	w.cooldown -= delta
	if _golpe_pendente > 0.0:
		_golpe_pendente -= delta
		if _golpe_pendente <= 0.0:
			apply_pickaxe_hit()
	w.bloom = move_toward(w.bloom, 0.0, w.data.spread_recovery * delta)
	aiming = input.aim and not _soltar_gatilho and state == State.GROUND and not w.is_melee()
	var parado := Vector2(velocity.x, velocity.z).length() < 0.6 and is_on_floor()
	_mira_parada = _mira_parada + delta if (aiming and parado) else 0.0
	if w.reloading > 0.0:
		w.reloading -= delta
		if w.reloading <= 0.0:
			_finish_reload(w)
		return
	if state != State.GROUND:
		return
	if input.reload_pressed:
		start_reload()
		return
	var wants := input.fire_pressed or (input.fire and w.data.automatic)
	if wants and not _soltar_gatilho and w.cooldown <= 0.0 and _use_left <= 0.0:
		if w.is_melee():
			_melee(w)
		elif w.mag > 0:
			_fire(w)
		else:
			start_reload()

func _arma_quieta(delta: float) -> bool:
	if input.fire or input.fire_pressed or input.aim or input.switch_to != -2 or input.reload_pressed or input.cycle_weapon or input.drone_pressed \
			or modo_construir or aiming or _golpe_pendente > 0.0 or _use_left > 0.0 or agua.molhado() or inventory.current < 0 or inventory.current >= inventory.slots.size():
		return false
	var w: WeaponInstance = inventory.slots[inventory.current]
	if w == null or w.reloading > 0.0 or w.bloom > 0.0:
		return false
	w.cooldown = maxf(w.cooldown - delta, -1.0)
	_soltar_gatilho = false
	_mira_parada = 0.0
	return true

## Dentro d'água: só o drone e o kit médico respondem (WaterActionPolicy).
func _itens_na_agua() -> void:
	aiming = false
	var quer := input.switch_to
	var usa := input.fire_pressed
	if input.drone_pressed or (drone != null and (quer == inventory.drone_slot or (usa and inventory.current == inventory.drone_slot))):
		usar_drone()
	elif quer == Inventory.KIT or (usa and inventory.current == Inventory.KIT):
		start_heal(Inventory.KIT)
	elif (quer != -2 or usa or input.cycle_weapon or input.reload_pressed) and is_player:
		_avisar_agua()

var _aviso_agua_ate := 0
func _avisar_agua() -> void:
	var t := Time.get_ticks_msec()
	if t < _aviso_agua_ate:
		return
	_aviso_agua_ate = t + 2500
	if arena.get("hud") and arena.hud.has_method("toast"):
		arena.hud.toast("Na água só dá para usar o drone e o kit médico")

var _granada_cd := 0.0
## Arremessa uma granada na direção da mira (mesma regra para jogador e bots).
func _arremessar_granada() -> void:
	if state != State.GROUND or Time.get_ticks_msec() / 1000.0 < _granada_cd or not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.GRANADA):
		return
	_granada_cd = Time.get_ticks_msec() / 1000.0 + 0.9
	var dir := input.aim_dir.normalized() if input.aim_dir.length() > 0.1 else -global_basis.z
	var origem := eye_position() + dir * 0.5 + Vector3(0, -0.1, 0)
	Granada.lancar(arena, self, origem, dir)
	if visual:
		visual.arremessar()
	Sfx.play_at("granada_pino", global_position, -2.0 if is_player else -8.0)
	inventory.gastar_granada()
	granadas_lancadas += 1
	inventory_changed.emit()

var granadas_lancadas := 0

# ------------------------------------------------------------------ chão especial (biomas)
var _piso := 0
var _piso_t := 0.0

## Consulta o chão (gelo/lava) 4× por segundo e aplica o dano da lava.
func _atualizar_piso(delta: float) -> void:
	_piso_t -= delta
	if _piso_t <= 0.0:
		_piso_t = 0.25
		var ilha = arena.get("island") if arena else null
		_piso = ilha.piso_especial(global_position) if ilha and ilha.has_method("piso_especial") else 0
	if _piso == 2 and alive and state == State.GROUND:
		take_damage(movement.lava_dps * delta, null, false, "Lava", true)

# ------------------------------------------------------------------ passos
const _LAYOUT := preload("res://scripts/yamato/yamato_layout.gd")
var _passo_acc := 0.0

## Som de passo a cada passada, com o tipo de chão. Bots só fazem som perto do jogador
## (e avisam o HUD para desenhar os pezinhos na direção deles).
func _passos(delta: float) -> void:
	if _leve and not is_player:
		if not visual.pisadas.is_empty():
			visual.pisadas.clear()
		return      # longe demais para ouvir
	# personagens com esqueleto: o som sai quando o pé encosta no chão na animação
	var eventos: Array = visual.pisadas.duplicate() if visual.rig else []
	visual.pisadas.clear()
	if not alive or not is_on_floor() or _slide_t > 0.0:
		return
	var hv := Vector2(velocity.x, velocity.z).length()
	var ouvinte: Actor = arena.get("player") if arena else null
	if not is_player and (ouvinte == null or global_position.distance_squared_to(ouvinte.global_position) > 45.0 * 45.0):
		return
	if visual.rig and stance != Stance.PRONE:
		if hv < 0.4:
			return
		for e: Array in eventos:
			_tocar_passo(hv, float(e[1]))
		return
	if hv < 0.6:
		_passo_acc = 0.5
		return
	_passo_acc += hv * delta
	var passada := lerpf(0.72, 1.3, clampf((hv - 2.0) / 5.0, 0.0, 1.0))
	if stance == Stance.PRONE:
		passada = 0.9
	if _passo_acc < passada:
		return
	_passo_acc = 0.0
	_tocar_passo(hv, 0.3)

## Um passo: força pela velocidade do corpo (andando = toque sutil, correndo = pisada
## firme) mais um pouco pela velocidade com que o pé desceu. Volume limitado: correndo
## soa mais forte, mas sem estourar.
func _tocar_passo(hv: float, desce: float) -> void:
	var sup := _superficie()
	var forca := clampf((hv - 1.6) / 5.6, 0.0, 1.0) * 0.85 + desce * 0.15
	if stance == Stance.CROUCH:
		forca *= 0.45
	elif stance == Stance.PRONE:
		forca = 0.0
	var nome := "passo_" + sup + ("_forte" if forca > 0.5 else "")
	var vol := lerpf(-15.0, -6.0, forca)
	if stance == Stance.CROUCH:
		vol -= 6.0
	elif stance == Stance.PRONE:
		vol -= 8.0
	if is_player:
		Sfx.play(nome, vol, 0.05)
	else:
		Sfx.play_at(nome, global_position, minf(vol + 9.0, 3.0))

## Tipo de chão sob os pés (para o som do passo).
func _superficie() -> String:
	if agua.na_agua():
		return "agua" if agua.corpo.perfil.som == "agua" else "lama"
	if _piso == 1:
		return "gelo"
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.6 and c.get_collider() is DestructiblePiece:
			match (c.get_collider() as DestructiblePiece).material_type:
				DestructiblePiece.MaterialType.MADEIRA:
					return "madeira"
				DestructiblePiece.MaterialType.METAL:
					return "metal"
				_:
					return "pedra"
	var ilha = arena.get("island") if arena else null
	if ilha == null or not ilha.has_method("height_at"):
		return "terra"
	var p := global_position
	var h: float = ilha.height_at(p.x, p.z)
	if p.y - h > 0.35:
		return "pedra"          # piso de construção, calçada, ponte
	if h < 2.2:
		return "areia"          # praia
	match _LAYOUT.bioma_dominante(p.x, p.z):
		_LAYOUT.B_NEVE:
			return "neve"
		_LAYOUT.B_DESERTO:
			return "areia"
		_LAYOUT.B_PANTANO:
			return "lama" if h < _LAYOUT.BREJO_NIVEL + 1.5 else "terra"
		_LAYOUT.B_VULCAO:
			return "terra"
	return "grama"

# ------------------------------------------------------------------ construção
var modo_construir := false
var peca_construir := 0          # índice em Construcao.FORMAS (parede, rampa, piso)
var material_construir := 0      # preferido (madeira, pedra, metal)
var pecas_construidas := 0
var _build_cd := 0.0

## Levanta a peça escolhida na frente (mesma regra para jogador e bots). true = construiu.
func construir_agora(forma := -1) -> bool:
	var agora := Time.get_ticks_msec() / 1000.0
	if agora < _build_cd or state != State.GROUND or not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.CONSTRUIR):
		return false
	var f: int = Construcao.FORMAS[peca_construir] if forma < 0 else forma
	var dir := input.aim_dir if input.aim_dir.length() > 0.1 else -global_basis.z
	var pc := Construcao.construir(arena, self, f, dir.normalized(), material_construir)
	if pc == null:
		return false
	_build_cd = agora + DestruicaoDados.INTERVALO_CONSTRUCAO
	pecas_construidas += 1
	inventory_changed.emit()
	return true

## Larga no chão o que ocupa uma casa da barra (para a granada entrar no lugar).
func _soltar_casa(casa: int) -> void:
	var pos := global_position + Vector3(0, 0.3, 0) - global_basis.z * 0.8
	if casa == inventory.granada_slot:
		return
	if casa == inventory.drone_slot and drone != null:
		arena._spawn_item(LootPickup.Kind.DRONE, 1, pos)
		_perder_drone()
		return
	if casa >= 0 and casa < Inventory.SLOTS and inventory.slots[casa] != null:
		var solta: WeaponInstance = inventory.slots[casa]
		arena.spawn_weapon_pickup(solta.data, pos, solta.mag)
		inventory.slots[casa] = null
	elif casa == Inventory.KIT:
		if inventory.medkits > 0:
			arena._spawn_item(LootPickup.Kind.MEDKIT, inventory.medkits, pos)
		if inventory.bandages > 0:
			arena._spawn_item(LootPickup.Kind.BANDAGE, inventory.bandages, pos + global_basis.x * 0.5)
		inventory.medkits = 0
		inventory.bandages = 0
	elif casa == Inventory.ENERGETICO and inventory.shield_potions > 0:
		arena._spawn_item(LootPickup.Kind.SHIELD, inventory.shield_potions, pos)
		inventory.shield_potions = 0

## Pega granadas do chão. "forcar" = barra cheia: troca pela casa selecionada.
func _pegar_granada(p: LootPickup, forcar: bool) -> bool:
	var casa := inventory.casa_para_granada()
	if casa == Inventory.SEM_CASA:
		if not forcar:
			return false
		casa = inventory.current if inventory.current >= 0 else 0
		_cancel_use()
		_soltar_casa(casa)
	inventory.granada_slot = casa
	inventory.granadas = mini(inventory.granadas + p.amount, Inventory.GRANADA_MAX)
	arena.take_pickup(p, self)
	inventory_changed.emit()
	_on_weapon_changed()
	return true

## A casa do kit/energético está com granada: tenta mudar a granada para outra casa livre.
func _liberar_casa_de_granada(casa: int) -> bool:
	if inventory.granada_slot != casa:
		return true
	var f := inventory.free_slot()
	if f < 0:
		if casa != Inventory.KIT and inventory.bandages + inventory.medkits == 0:
			f = Inventory.KIT
		elif casa != Inventory.ENERGETICO and inventory.shield_potions == 0:
			f = Inventory.ENERGETICO
	if f < 0:
		return false
	if inventory.current == casa:
		inventory.current = f
	inventory.granada_slot = f
	return true

func _select_slot(i: int) -> void:
	if i >= -1 and i <= Inventory.ENERGETICO:
		if i != inventory.current:
			_cancel_use()
		inventory.equip(i)
		_on_weapon_changed()

func _on_weapon_changed() -> void:
	var w := inventory.held()
	if w:
		w.reloading = 0.0
		w.cooldown = maxf(w.cooldown, 0.25)
	if w != inventory.melee:
		_golpe_pendente = 0.0
	visual.set_weapon(w.data if w and not agua.molhado() else null)
	inventory_changed.emit()
	if is_player:
		Sfx.play("ui", -8.0)

func start_reload() -> void:
	var w := inventory.held()
	if w == null or w.is_melee() or w.reloading > 0.0 or w.mag >= w.data.magazine or not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.RECARREGAR):
		return
	if inventory.ammo.get(w.data.ammo_type, 0) <= 0:
		return
	w.reloading = w.data.reload_time
	if is_player:
		Sfx.play("reload", -2.0)
	inventory_changed.emit()

func _finish_reload(w: WeaponInstance) -> void:
	var need := w.data.magazine - w.mag
	var have: int = inventory.ammo.get(w.data.ammo_type, 0)
	var take := mini(need, have)
	w.mag += take
	inventory.ammo[w.data.ammo_type] = have - take
	inventory_changed.emit()

func reload_progress() -> float:
	var w := inventory.held()
	if w == null or w.reloading <= 0.0 or w.data.reload_time <= 0.0:
		return 0.0
	return 1.0 - w.reloading / w.data.reload_time

func current_spread() -> float:
	var w := inventory.held()
	if w == null or primeiro_tiro_pronto():
		return 0.0
	var hs := Vector2(velocity.x, velocity.z).length()
	var sp := w.current_spread(aiming, clampf(hs / movement.run_speed, 0.0, 1.0), not is_on_floor(), _sprinting)
	# agachado e deitado firmam a arma
	if stance == Stance.CROUCH:
		sp *= 0.78
	elif stance == Stance.PRONE:
		sp *= 0.62
	return sp

## Tempo mirando parado sem atirar (precisão do primeiro disparo).
var _mira_parada := 0.0

func primeiro_tiro_pronto() -> bool:
	var w := inventory.held()
	return w != null and aiming and w.data.first_shot_time > 0.0 and w.data.pellets <= 1 and _mira_parada >= w.data.first_shot_time and w.bloom < 0.05

func _fire(w: WeaponInstance) -> void:
	if not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.ATIRAR):
		return
	if escudo and escudo.ligado():
		escudo.desligar()   # atirar desliga o escudo
	# Bot simulado em menos passos, no meio de uma rajada: desconta o atraso do passo, para a
	# cadência média ser a mesma. Arma que estava parada (e o jogador) não ganha desconto.
	var atraso := w.cooldown if _lod > 1 and w.cooldown > -SIM.atraso_tiro else 0.0
	w.cooldown = 1.0 / w.data.fire_rate + minf(atraso, 0.0)
	w.mag -= 1
	_cancel_use()
	var spread := current_spread()
	var origin := input.aim_origin
	var base_dir := input.aim_dir.normalized()
	var muzzle := _cano()
	# Cano atravessando a parede (encostado nela, ou pose de bot longe desatualizada): a bala
	# nasce dentro do corpo do atirador. Se a parede está entre o peito e o cano, o tiro para nela.
	var cano_preso := _cano_bloqueado(muzzle)
	if arena.has_method("spawn_tiro"):
		arena.spawn_tiro(self, w.data, muzzle, base_dir)
	for p in w.data.pellets:
		var dir := _spread_dir(base_dir, spread)
		if not cano_preso.is_empty():
			if Vidracas.tentar(cano_preso, dir):
				cano_preso = {}
				_hitscan(w.data, origin, dir, muzzle)
				continue
			arena.spawn_impact(cano_preso.position, cano_preso.normal)
			if cano_preso.collider is DestructiblePiece and arena.has_method("atingir_estrutura"):
				arena.atingir_estrutura(self, cano_preso.collider, w.data.damage, cano_preso.position)
			continue
		if w.data.projectile:
			arena.spawn_projectile(self, w.data, muzzle, _converge(origin, dir, muzzle, w.data.effective_range * 2.0))
		else:
			_hitscan(w.data, origin, dir, muzzle)
	w.bloom = minf(w.bloom + w.data.spread_per_shot, w.data.spread_max_bloom)
	_mira_parada = 0.0
	visual.kick()
	if is_player:
		arena.on_player_fired(w.data)
		Sfx.play(_sound_for(w.data), -2.0)
		if w.data.kind == WeaponData.Kind.SNIPER:
			get_tree().create_timer(0.38).timeout.connect(Sfx.play.bind("ferrolho", -7.0, 0.03))
	else:
		Sfx.play_at(_sound_for(w.data), muzzle, -3.0)
		if arena.has_method("on_tiro_inimigo"):
			arena.on_tiro_inimigo(self)
	if arena.has_method("registrar_tiro"):
		arena.registrar_tiro(self)
	inventory_changed.emit()

## Raio do peito até o cano: o que estiver no meio (parede, vidro), ou {} se o cano está livre.
func _cano() -> Vector3:
	if not rede_servidor:
		return visual.muzzle_position()
	# sem animação no servidor: ponta da arma calculada pela direção da mira
	var d := input.aim_dir.normalized()
	return eye_position() + d * 0.75 + d.cross(Vector3.UP) * 0.18 + Vector3.DOWN * 0.16

## Raio de bala. No servidor, para quem joga pela rede, os alvos são testados onde estavam na
## tela da pessoa (compensação de atraso, com limite).
func raio_bala(de: Vector3, ate: Vector3) -> Dictionary:
	if rede_servidor and humano:
		return arena.raio_compensado(self, de, ate, atraso_mira)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, ate, MASCARA_BALA, [get_rid()]))

func _cano_bloqueado(muzzle: Vector3) -> Dictionary:
	var peito := global_position + Vector3.UP * minf(eye_position().y - global_position.y, 1.3)
	var q := PhysicsRayQueryParameters3D.create(peito, muzzle, LAYER_WORLD | LAYER_VIDRO, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)

func _sound_for(d: WeaponData) -> String:
	match d.kind:
		WeaponData.Kind.SMG:
			return "smg"
		WeaponData.Kind.SHOTGUN:
			return "shotgun"
		WeaponData.Kind.SNIPER:
			return "sniper"
		WeaponData.Kind.PISTOL:
			return "pistol"
		WeaponData.Kind.MELEE:
			return "melee"
	return "rifle"

func _spread_dir(dir: Vector3, spread_deg: float) -> Vector3:
	if spread_deg <= 0.001:
		return dir
	var r := deg_to_rad(spread_deg) * sqrt(_rng.randf())
	var a := _rng.randf() * TAU
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(dir).normalized()
	return (dir + (side * cos(a) + up * sin(a)) * tan(r)).normalized()

## Direção do cano até o ponto que a mira (câmera) acerta.
func _converge(origin: Vector3, dir: Vector3, muzzle: Vector3, max_dist: float) -> Vector3:
	var hit := raio_bala(origin, origin + dir * max_dist)
	var target: Vector3 = hit.position if hit else origin + dir * max_dist
	return (target - muzzle).normalized()

func _hitscan(d: WeaponData, origin: Vector3, dir: Vector3, muzzle: Vector3) -> void:
	var max_dist := d.effective_range * 2.0
	var hit := raio_bala(origin, origin + dir * max_dist)
	var end: Vector3 = hit.position if hit else origin + dir * max_dist
	# Segundo raio a partir do cano: impede atirar "através" de paredes
	# só porque a câmera está do lado de fora.
	var hit2 := raio_bala(muzzle, end + (end - muzzle).normalized() * 0.05)
	if hit2:
		end = hit2.position
		hit = hit2
	# vidraça no caminho: quebra e a bala segue (até 3 vidros)
	var ini := muzzle
	for k in 3:
		if not (hit and hit.collider is Vidracas):
			break
		var dd := (end - ini).normalized()
		Vidracas.tentar(hit, dd)
		ini = end + dd * 0.03
		var fim := muzzle + dd * max_dist
		hit = raio_bala(ini, fim)
		end = hit.position if hit else fim
	_aplicar_bala(d, muzzle, end, hit)

func _aplicar_bala(d: WeaponData, muzzle: Vector3, end: Vector3, hit: Dictionary) -> void:
	# escudo energético ou drone no caminho: a bala para nele
	if not EscudoEnergia.barreiras.is_empty():
		var bar := EscudoEnergia.interceptar(muzzle, end, self)
		if not bar.is_empty():
			arena.spawn_tracer(muzzle, bar.ponto, d.color, d.kind)
			bar.alvo.absorver(dano_na_distancia(d, muzzle.distance_to(bar.ponto)), bar.ponto, self)
			return
	arena.spawn_tracer(muzzle, end, d.color, d.kind)
	if hit:
		var target := hit.collider as Actor
		if target != null:
			var dist := muzzle.distance_to(end)
			apply_hit(target, d, end, dist)
		else:
			arena.spawn_impact(end, hit.normal)
			if hit.collider is Veiculo:
				(hit.collider as Veiculo).receber_dano(d.damage * 0.6, self)
			elif hit.collider is DestructiblePiece and arena.has_method("atingir_estrutura"):
				arena.atingir_estrutura(self, hit.collider, d.damage, end)

## Calcula o dano de um acerto (usado por hitscan e projéteis).
var ultimo_no_escudo := 0.0
var ultimo_na_vida := 0.0

## Dano de corpo de uma arma a essa distância (sem multiplicador de cabeça).
func dano_na_distancia(d: WeaponData, dist: float) -> float:
	var falloff := 1.0
	if dist > d.effective_range:
		falloff = lerpf(1.0, d.falloff_min, clampf((dist - d.effective_range) / d.effective_range, 0.0, 1.0))
	return (DestruicaoDados.DANO_PICARETA_ATOR if d.kind == WeaponData.Kind.MELEE else d.damage) * falloff

func apply_hit(target: Actor, d: WeaponData, point: Vector3, dist: float) -> void:
	if not target.alive or target == self or rede_cliente:
		return
	var falloff := 1.0
	if dist > d.effective_range:
		falloff = lerpf(1.0, d.falloff_min, clampf((dist - d.effective_range) / d.effective_range, 0.0, 1.0))
	var head := point.y - target.global_position.y > target.head_line()
	var base := DestruicaoDados.DANO_PICARETA_ATOR if d.kind == WeaponData.Kind.MELEE else d.damage
	var dmg := base * falloff * (d.headshot_mult if head else 1.0)
	var shield_before := target.shield
	var vida_antes := target.health
	var done := target.take_damage(dmg, self, head, d.display_name)
	# quanto foi no escudo e quanto na vida (para as cores dos números de dano)
	ultimo_no_escudo = maxf(shield_before - target.shield, 0.0)
	ultimo_na_vida = maxf(vida_antes - target.health, 0.0)
	damage_dealt += done
	dealt_damage.emit(target, done, head, point, shield_before > 0.0 and target.shield <= 0.0)
	if done > 0.0 and arena.has_method("spawn_sangue"):
		arena.spawn_sangue(point, point - global_position, head)

## Instante do impacto dentro do golpe (s): a picareta encosta no alvo em ~38% da animação.
const IMPACTO_PICARETA := 0.16
var _golpe_pendente := 0.0
var _golpe_dados: WeaponData

func _melee(w: WeaponInstance) -> void:
	if not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.CORPO_A_CORPO):
		return
	w.cooldown = 1.0 / w.data.fire_rate
	visual.kick()
	if is_player:
		Sfx.play("melee")
	# o dano sai no quadro em que a picareta bate (não no começo do movimento)
	_golpe_pendente = IMPACTO_PICARETA
	_golpe_dados = w.data

## Aplica o golpe da picareta no momento do impacto (chamado pelo temporizador do golpe;
## também pode ser chamado por uma faixa "Call Method" de um AnimationPlayer).
func apply_pickaxe_hit() -> void:
	_golpe_pendente = 0.0
	if not alive or _golpe_dados == null or state != State.GROUND or not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.CORPO_A_CORPO):
		return
	var hit := pickaxe_ray(_golpe_dados.effective_range)
	if not EscudoEnergia.barreiras.is_empty():
		var olho := eye_position()
		var fim: Vector3 = hit.position if not hit.is_empty() else olho + input.aim_dir.normalized() * _golpe_dados.effective_range
		var bar := EscudoEnergia.interceptar(olho, fim, self)
		if not bar.is_empty():
			bar.alvo.absorver(DestruicaoDados.DANO_PICARETA_ATOR, bar.ponto, self)
			return
	if hit.is_empty():
		return
	if hit.collider is Actor:
		apply_hit(hit.collider, _golpe_dados, hit.position, 1.0)
	elif arena.has_method("golpear_cenario"):
		arena.golpear_cenario(self, hit, _golpe_dados.damage, input.aim_dir.normalized())

## Raio da picareta. Para o jogador ele sai do CENTRO DA TELA (linha da câmera), começando
## na altura do personagem — acerta exatamente onde a mira aponta, sem pegar o que fica entre
## a câmera e o boneco. O alcance é medido dos olhos do personagem.
func pickaxe_ray(alcance: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var dir := input.aim_dir.normalized()
	var olho := eye_position()
	var mask := LAYER_ACTORS | LAYER_WORLD | LAYER_VIDRO
	if humano:
		var o := input.aim_origin
		var ini := o + dir * maxf((olho - o).dot(dir), 0.0)
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(ini, ini + dir * (alcance + 1.5), mask, [get_rid()]))
		if h and olho.distance_to(h.position) <= alcance + 0.3:
			# nada entre o personagem e o ponto (não minerar através de paredes)
			var para: Vector3 = h.position
			var h2 := space.intersect_ray(PhysicsRayQueryParameters3D.create(olho, para + (para - olho).normalized() * 0.1, mask, [get_rid()]))
			if h2.is_empty() or h2.collider == h.collider:
				return h
			return h2
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(olho, olho + dir * alcance, mask, [get_rid()]))

# ------------------------------------------------------------------ vida
## Aplica dano (escudo absorve primeiro, exceto zona/queda). Devolve o dano real.
func take_damage(amount: float, attacker: Actor, headshot: bool, source: String, ignore_shield := false) -> float:
	if rede_cliente:
		return 0.0
	if _lod > SIM.passo_combate_longe:
		promover()
	_hurt_timer = 4.0
	if not alive or amount <= 0.0 or arena.get("aquecendo") or arena.get("tregua") or (arena.get("equipes") and attacker != null and attacker != self and attacker.team == team):
		return 0.0
	var left := amount
	if not ignore_shield and shield > 0.0:
		var absorbed := minf(shield, left)
		shield -= absorbed
		left -= absorbed
	var real := minf(health, left)
	health -= real
	if visual and amount > 1.0:
		visual.atingido()
	if attacker != null and attacker != self:
		_last_attacker = attacker
		_last_attacker_time = survived_time
	# faltar ar não interrompe o kit (ele cura, mas não devolve fôlego)
	if source != "Afogamento":
		_cancel_use()
	damaged.emit(amount, headshot, attacker)
	vitals_changed.emit()
	if health <= 0.0:
		_die(attacker, source, headshot)
	return amount - left + real

func heal(amount: float, cap: float) -> void:
	health = minf(maxf(health, minf(health + amount, cap)), max_health)
	vitals_changed.emit()

func add_shield(amount: float) -> void:
	shield = minf(shield + amount, max_shield)
	vitals_changed.emit()

func _die(attacker: Actor, source: String, headshot: bool) -> void:
	if veiculo:
		_sair_veiculo()
	alive = false
	_rolar_t = -1.0
	visual.rolar = -1.0
	if drone != null and drone.ativo():
		drone._encerrar(false)
	visual.drone = 0.0
	state = State.DEAD
	health = 0.0
	collision_layer = 0
	var killer := attacker
	if killer == null and _last_attacker != null and survived_time - _last_attacker_time < 10.0:
		killer = _last_attacker
	if killer != null and killer != self:
		killer.kills += 1
	arena.drop_inventory(self)
	died.emit(self, killer, source, headshot)

# ------------------------------------------------------------------ cura
## Sem slot, a IA escolhe automaticamente. O jogador só usa o item selecionado.
func start_heal(slot := -1) -> void:
	if _use_left > 0.0 or state != State.GROUND or maos_ocupadas():
		return
	if agua.molhado():
		# na água só o kit médico (nada de bandagem nem energético)
		if WaterActionPolicy.pode(self, WaterActionPolicy.Acao.KIT) and inventory.medkits > 0 and health < max_health:
			_use_kind = "medkit"
			_use_left = rules.medkit_time
			if is_player:
				Sfx.play("heal", -6.0)
		elif is_player and inventory.medkits <= 0:
			_avisar_agua()
		return
	var bandage := slot != Inventory.ENERGETICO and inventory.bandages > 0 and health < rules.bandage_cap
	if bandage and health < max_health * 0.75:
		_use_kind = "bandage"
		_use_left = rules.bandage_time
	elif slot != Inventory.ENERGETICO and health < max_health and inventory.medkits > 0:
		_use_kind = "medkit"
		_use_left = rules.medkit_time
	elif slot != Inventory.KIT and shield < max_shield and inventory.shield_potions > 0:
		_use_kind = "shield"
		_use_left = rules.shield_potion_time
	elif bandage:
		_use_kind = "bandage"
		_use_left = rules.bandage_time
	else:
		return
	if is_player:
		Sfx.play("heal", -6.0)

func use_progress() -> float:
	if _use_left <= 0.0:
		return 0.0
	var total := rules.bandage_time
	if _use_kind == "medkit":
		total = rules.medkit_time
	elif _use_kind == "shield":
		total = rules.shield_potion_time
	return 1.0 - _use_left / total

func using_item() -> String:
	return _use_kind if _use_left > 0.0 else ""

func _update_healing(delta: float) -> void:
	if input.heal_pressed:
		start_heal()
	if _use_left <= 0.0:
		return
	_use_left -= delta
	if _use_left > 0.0:
		return
	match _use_kind:
		"bandage":
			if inventory.bandages > 0:
				inventory.bandages -= 1
				heal(rules.bandage_heal, rules.bandage_cap)
		"medkit":
			if inventory.medkits > 0:
				inventory.medkits -= 1
				heal(max_health, max_health)
		"shield":
			if inventory.shield_potions > 0:
				inventory.shield_potions -= 1
				add_shield(rules.shield_potion)
	_use_kind = ""
	inventory_changed.emit()
	if is_player:
		Sfx.play("pickup")

func _cancel_use() -> void:
	_use_left = 0.0
	_use_kind = ""

# ------------------------------------------------------------------ loot
func _auto_pickup() -> void:
	if state != State.GROUND or rede_cliente:
		return
	# o que foi jogado fora volta a valer depois que a pessoa se afasta
	for i in range(_jogados.size() - 1, -1, -1):
		var j = _jogados[i]
		if not is_instance_valid(j) or j.taken or j.global_position.distance_squared_to(global_position) > 9.0:
			if is_instance_valid(j):
				j.largado_por = null
			_jogados.remove_at(i)
	var near: Array = arena.pickups_near(global_position, 1.6)
	for p in near:
		if not is_instance_valid(p) or p.taken or p.largado_por == self:
			continue
		if p.kind == LootPickup.Kind.WEAPON:
			if inventory.has_weapon_id(p.weapon.id):
				# Arma repetida vira munição.
				inventory.ammo[p.weapon.ammo_type] = inventory.ammo.get(p.weapon.ammo_type, 0) + (p.weapon.magazine if p.pente < 0 else p.pente)
				arena.take_pickup(p, self)
				continue
			var slot := inventory.free_slot()
			if slot >= 0:
				_give_weapon(p, slot)
			elif not humano and _bot_prefers(p.weapon):
				_swap_weapon(p)
		elif p.kind == LootPickup.Kind.GRENADE:
			_pegar_granada(p, false)
		elif p.kind == LootPickup.Kind.NUCLEO:
			_pegar_nucleo(p)
		elif p.kind == LootPickup.Kind.DRONE:
			_pegar_drone(p)
		else:
			_take_consumable(p)

func _arma_do_chao(p: LootPickup) -> WeaponInstance:
	var w := WeaponInstance.new(p.weapon, true)
	if p.pente >= 0:
		w.mag = mini(p.pente, p.weapon.magazine)
	return w

# ------------------------------------------------------------------ mochila
var _jogados: Array = []      # itens que esta pessoa jogou fora e ainda estão por perto

func pode_mexer_mochila() -> bool:
	return alive and state == State.GROUND and veiculo == null

## Troca duas casas da barra. O que está na mão continua na mão. false = não pode.
func trocar_casas(a: int, b: int) -> bool:
	if rede_cliente and pode_mexer_mochila():
		arena.pedir(Protocolo.Acao.TROCAR_CASAS, a, b)      # e troca já aqui; o servidor confirma
	if not pode_mexer_mochila() or not inventory.trocar_casas(a, b):
		return false
	inventory_changed.emit()
	return true

## Joga no chão, à frente, o que está numa casa da barra (0..4).
func descartar_casa(casa: int) -> bool:
	if not pode_mexer_mochila():
		return false
	if rede_cliente:
		arena.pedir(Protocolo.Acao.DESCARTAR_CASA, casa)
		return true
	var itens: Array = []
	var pt := _ponto_descarte()
	if casa == inventory.granada_slot and inventory.granadas > 0:
		itens.append(arena._spawn_item(LootPickup.Kind.GRENADE, inventory.granadas, pt))
		inventory.granadas = 0
		inventory.granada_slot = Inventory.SEM_CASA
	elif casa == inventory.drone_slot and drone != null:
		itens.append(arena._spawn_item(LootPickup.Kind.DRONE, 1, pt))
		_perder_drone()
	elif casa >= 0 and casa < Inventory.SLOTS and inventory.slots[casa] != null:
		var w: WeaponInstance = inventory.slots[casa]
		itens.append(arena.spawn_weapon_pickup(w.data, pt, w.mag))
		inventory.slots[casa] = null
	elif casa == Inventory.KIT:
		if inventory.medkits > 0:
			itens.append(arena._spawn_item(LootPickup.Kind.MEDKIT, inventory.medkits, pt))
		if inventory.bandages > 0:
			itens.append(arena._spawn_item(LootPickup.Kind.BANDAGE, inventory.bandages, pt))
		inventory.medkits = 0
		inventory.bandages = 0
	elif casa == Inventory.ENERGETICO and inventory.shield_potions > 0:
		itens.append(arena._spawn_item(LootPickup.Kind.SHIELD, inventory.shield_potions, pt))
		inventory.shield_potions = 0
	if itens.is_empty():
		return false
	_jogar(itens, pt)
	if casa == inventory.current:
		_cancel_use()
		# fica com outra arma na mão; sem nenhuma, a picareta
		inventory.current = inventory.best_slot()
		_on_weapon_changed()
	inventory_changed.emit()
	return true

## Joga fora a reserva de um tipo de munição (o pente da arma não muda).
func descartar_municao(tipo: int) -> bool:
	var n: int = inventory.ammo.get(tipo, 0)
	if n <= 0 or not pode_mexer_mochila():
		return false
	if rede_cliente:
		arena.pedir(Protocolo.Acao.DESCARTAR_MUNICAO, tipo)
		return true
	inventory.ammo[tipo] = 0
	var pt := _ponto_descarte()
	_jogar([arena._spawn_item(LootPickup.Kind.AMMO, n, pt, tipo)], pt)
	inventory_changed.emit()
	return true

func _jogar(itens: Array, pt: Vector3) -> void:
	for i in itens.size():
		var p: LootPickup = itens[i]
		# no piso onde a pessoa está (andar de casa, telhado, sala de espera)
		p.global_position = pt + global_basis.x * 0.6 * i
		p.largado_por = self
		_jogados.append(p)
		p.voar(global_position + Vector3(0, 1.1, 0) - global_basis.z * 0.3, 0.0)
	if is_player:
		Sfx.play("espalhar", -8.0)

## Ponto livre no chão à frente (não atravessa parede).
func _ponto_descarte() -> Vector3:
	var dir := Vector3(-sin(yaw), 0, -cos(yaw)).rotated(Vector3.UP, randf_range(-0.25, 0.25))
	var de := global_position + Vector3(0, 0.6, 0)
	var dist := randf_range(1.6, 2.0)
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, de + dir * dist, MASCARA_CORPO, [get_rid()]))
	if h:
		dist = maxf(de.distance_to(h.position) - 0.3, 0.2)
	var p := de + dir * dist
	var ch := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 12.0, LAYER_WORLD))
	return ch.position if ch else global_position

func _bot_prefers(d: WeaponData) -> bool:
	var worst := 9999.0
	for w in inventory.slots:
		if w != null:
			worst = minf(worst, w.data.rarity)
	return d.rarity > worst

func _give_weapon(p: LootPickup, slot: int) -> void:
	inventory.slots[slot] = _arma_do_chao(p)
	var had_melee := inventory.current == -1
	arena.take_pickup(p, self)
	if had_melee:
		inventory.current = slot
	_on_weapon_changed()

## Troca a arma da mão pela do chão (botão "Trocar").
func swap_with_nearest() -> void:
	if rede_cliente:
		arena.pedir(Protocolo.Acao.INTERAGIR)
		return
	if veiculo:
		_sair_veiculo()
		return
	var v := veiculo_perto()
	if v:
		_entrar_veiculo(v)
		return
	if arena.has_method("abrir_bau_perto") and arena.abrir_bau_perto(self):
		return
	# o mesmo item que o botão "Trocar" mostra
	var p := nearest_weapon_pickup()
	if p == null:
		return
	match p.kind:
		LootPickup.Kind.WEAPON:
			_swap_weapon(p)
		LootPickup.Kind.DRONE:
			_pegar_drone(p, true)
		LootPickup.Kind.GRENADE:
			_pegar_granada(p, true)

func nearest_weapon_pickup() -> LootPickup:
	if state != State.GROUND:
		return null
	# o mais perto entre armas, drone e granadas (antes a arma tinha sempre a vez, e o drone
	# nem aparecia: com as casas cheias era impossível pegá-lo)
	var sem_casa_granada := inventory.casa_para_granada() == Inventory.SEM_CASA
	var melhor: LootPickup = null
	var melhor_d := INF
	for p: LootPickup in arena.pickups_near(global_position, 2.0):
		var serve := false
		match p.kind:
			LootPickup.Kind.WEAPON:
				serve = not inventory.has_weapon_id(p.weapon.id)
			LootPickup.Kind.DRONE:
				serve = drone == null
			LootPickup.Kind.GRENADE:
				serve = sem_casa_granada
		var d := p.global_position.distance_squared_to(global_position)
		if serve and d < melhor_d:
			melhor = p
			melhor_d = d
	return melhor

## A casa tem granadas: caem no chão.
func _soltar_granadas(casa: int) -> void:
	if casa != inventory.granada_slot:
		return
	arena._spawn_item(LootPickup.Kind.GRENADE, inventory.granadas, global_position + Vector3(0, 0.3, 0) - global_basis.z * 0.8)
	inventory.granadas = 0
	inventory.granada_slot = Inventory.SEM_CASA

func _swap_weapon(p: LootPickup) -> void:
	var slot := inventory.current
	_cancel_use()
	if slot < 0 or slot >= Inventory.SLOTS:
		slot = inventory.free_slot()
	if slot < 0:
		slot = 0
	_soltar_granadas(slot)
	if slot == inventory.drone_slot:
		_soltar_casa(slot)   # a casa tinha o drone: cai no chão
	var old: WeaponInstance = inventory.slots[slot]
	if old != null:
		arena.spawn_weapon_pickup(old.data, global_position + Vector3(0, 0.3, 0) - global_basis.z * 0.8, old.mag)
	inventory.slots[slot] = _arma_do_chao(p)
	inventory.current = slot
	arena.take_pickup(p, self)
	_on_weapon_changed()

func _take_consumable(p: LootPickup) -> void:
	# kit/energético só entram se a casa deles não estiver com granada (ou ela puder mudar)
	if p.kind in [LootPickup.Kind.BANDAGE, LootPickup.Kind.MEDKIT] and not _liberar_casa_de_granada(Inventory.KIT):
		return
	if p.kind == LootPickup.Kind.SHIELD and not _liberar_casa_de_granada(Inventory.ENERGETICO):
		return
	match p.kind:
		LootPickup.Kind.AMMO:
			inventory.ammo[p.ammo_type] = inventory.ammo.get(p.ammo_type, 0) + p.amount
		LootPickup.Kind.BANDAGE:
			inventory.bandages += p.amount
		LootPickup.Kind.MEDKIT:
			inventory.medkits += p.amount
		LootPickup.Kind.SHIELD:
			inventory.shield_potions += p.amount
	arena.take_pickup(p, self)
	inventory_changed.emit()

## Volta ao estado inicial (fim da sala de espera): sem itens, vida cheia, dentro do balão.
func reiniciar_para_balao(melee: WeaponData) -> void:
	if escudo:
		escudo.desligar()
		escudo.queue_free()
		escudo = null
	_perder_drone()
	inventory = Inventory.new(melee)
	visual.set_weapon(inventory.held().data)
	health = max_health
	shield = rules.start_shield
	agua.reiniciar()
	_soltar_gatilho = false
	_set_stance(Stance.STAND)        # (acerta também o tamanho do corpo na colisão)
	aiming = false
	_use_left = 0.0
	velocity = Vector3.ZERO
	state = State.IN_SHIP
	visible = false
	collision_layer = 0
	input.clear_pulses()
	input.move = Vector2.ZERO
	inventory_changed.emit()
	vitals_changed.emit()

## 4x4: volta à vida para a próxima rodada, com o inventário vazio.
func renascer(pos: Vector3, melee: WeaponData) -> void:
	if veiculo:
		_sair_veiculo()
	reiniciar_para_balao(melee)
	alive = true
	state = State.GROUND
	visible = true
	collision_layer = LAYER_ACTORS
	global_position = pos
	_peak_y = pos.y
	_morto_t = 0.0
	_slide_t = 0.0
	_vault_t = -1.0
	_arremesso_t = 0.0
	_last_attacker = null
	_set_stance(Stance.STAND)
	reset_physics_interpolation()
	if not fantoche:
		set_physics_process(true)

func travar_comandos() -> void:
	input.clear_pulses()
	input.move = Vector2.ZERO
	input.fire = false

# ------------------------------------------------------------------ escudo e drone
## Pega o Núcleo de Escudo (fora das casas da barra). Já tendo: enche a energia.
func _pegar_nucleo(p: LootPickup) -> void:
	if escudo == null:
		escudo = EscudoEnergia.new(self)
		add_child(escudo)
	else:
		if escudo.energia >= EscudoDados.ENERGIA_MAX - 1.0:
			return
		escudo.energia = EscudoDados.ENERGIA_MAX
	arena.take_pickup(p, self)
	if is_player and arena.get("hud") and arena.hud.has_method("toast"):
		arena.hud.toast("Núcleo de Escudo: 7 Guard · 8 Bastion · 9 Dome · V último" if not Settings.is_touch() else "Núcleo de Escudo!")
	inventory_changed.emit()

## Pega o drone numa casa de arma livre (só um drone por personagem). "forcar" (botão
## Trocar) = casas cheias: larga no chão o que está na casa selecionada e entra no lugar.
func _pegar_drone(p: LootPickup, forcar := false) -> void:
	if drone != null:
		return
	var casa := inventory.free_slot()
	if casa < 0:
		if not forcar:
			return
		casa = inventory.current if inventory.current >= 0 and inventory.current < Inventory.SLOTS else 0
		_cancel_use()
		_soltar_granadas(casa)
		_soltar_casa(casa)
		inventory.current = casa
	drone = DroneElevacao.new(self)
	add_child(drone)
	inventory.drone_slot = casa
	arena.take_pickup(p, self)
	if is_player and arena.get("hud") and arena.hud.has_method("toast"):
		arena.hud.toast("Drone: selecione a casa %d e atire para subir" % (casa + 1))
	inventory_changed.emit()
	_on_weapon_changed()

func _perder_drone() -> void:
	if drone == null:
		return
	if drone.ativo():
		drone._encerrar(false)
	drone.queue_free()
	drone = null
	inventory.drone_slot = Inventory.SEM_CASA
	inventory_changed.emit()

func usar_drone() -> bool:
	if drone == null or not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.DRONE):
		return false
	var motivo := drone.impedimento()
	if motivo != "":
		if is_player and arena.get("hud") and arena.hud.has_method("toast"):
			arena.hud.toast("Drone: " + (motivo if motivo != "recarregando" else "recarregando (%ds)" % ceili(drone.recarga_restante())))
		return false
	_cancel_use()
	return drone.usar()

func _pedidos_escudo() -> void:
	if input.escudo == 0:
		return
	if not WaterActionPolicy.pode(self, WaterActionPolicy.Acao.ESCUDO):
		if is_player:
			_avisar_agua()
		return
	if escudo == null:
		if is_player and arena.get("hud") and arena.hud.has_method("toast"):
			arena.hud.toast("Sem Núcleo de Escudo")
		return
	var t := input.escudo if input.escudo > 0 else (escudo.tipo if escudo.ligado() else escudo.ultimo)
	if not escudo.alternar(t) and not escudo.ligado() and is_player and t != escudo.tipo:
		if escudo.energia < EscudoDados.ENERGIA_MIN_ATIVAR:
			Sfx.play("ui", -10.0)
