class_name CameraRig
extends Node3D
## Câmera única do jogo (local, nunca sincronizada em rede), em 3ª pessoa orbital:
## yaw (este nó) → pitch → Camera3D; a colisão é uma esfera varrida no mesmo quadro.
##
## Estados (ver Estado): o personagem (normal, correndo, agachado, deitado, deslizando, no ar,
## mirando, luneta), olho livre, queda livre, paraquedas, veículo (motorista/passageiro),
## espectador e a nave. Cada estado define distância, ombro, altura e FOV; a câmera vai até
## eles com suavização exponencial 1 - exp(-v·dt) (igual a 30, 60 ou 120 FPS; sem Tweens).
##
## Colisão: uma esfera varre do pivô até a câmera, ignorando o próprio personagem e o
## veículo dele. Com obstáculo a câmera chega na hora; liberada, volta devagar. Muito perto
## do pivô, o personagem some para não encher a tela.
##
## Atualizada em _process com a posição interpolada do alvo (lisa a 90/120 FPS).

enum Estado {
	NAVE, CHARACTER_NORMAL, CHARACTER_SPRINT, CHARACTER_CROUCH, CHARACTER_PRONE, CHARACTER_SLIDE,
	CHARACTER_AIR, CHARACTER_ADS, CHARACTER_SCOPE, FREE_LOOK, SKYDIVE, PARACHUTE,
	VEHICLE_DRIVER, VEHICLE_PASSENGER, SPECTATOR,
}

const PERFIL_PADRAO := preload("res://resources/camera/suv.tres")

var cfg: CameraConfig
var target: Actor
var ship: DropShip
var yaw := 0.0
var pitch := -0.15
var shoulder := 1.0
var zoom := 1.0
var scoped := false
var sprint_fov := false          # (compatibilidade: o estado de corrida vem do alvo)
## Olho livre: a câmera gira sem virar o personagem; ao soltar, volta suave.
var olho_livre := false
## No veículo: segurar para olhar para trás.
var olhar_tras := false
## Força o modo espectador (seguir outro personagem depois de morrer).
var espectador := false
var estado: Estado = Estado.NAVE
## Tremida (picareta, explosões): some sozinha.
var shake := 0.0

var camera: Camera3D
var _pitch_node: Node3D
var _consulta: PhysicsShapeQueryParameters3D
var _excluidos: Array[RID] = []
var _folga := 0.0                # quanto a colisão encurtou a câmera (volta devagar)
var _dist := 4.0                 # distância desejada, suavizada (sem colisão)
var _dist_cam := 4.0             # distância real (com colisão)
var _lateral := 0.35
var _pivot := Vector3.ZERO
var _pivot_y := 0.0
var _pivot_vy := 0.0
var _ar_t := 0.0   # velocidade da mola da altura (a pé no chão)
var _ship_mode := true
var _livre := Vector2.ZERO       # giro do olho livre (yaw, pitch), somado à câmera
var _sem_olhar := 99.0           # segundos sem mexer a câmera (recentralizar no veículo)
var _veic_yaw := 0.0
var _veiculo_excluido: Node = null
var _escondido := false
## Balanço de respiração na luneta (radianos), aplicado só na câmera: o tiro segue a câmera,
## então a mira balança de verdade (cresce com o zoom).
var _resp := Vector2.ZERO
var _resp_t := 0.0

## Peso da suavização exponencial (independente do FPS).
static func _k(vel: float, dt: float) -> float:
	return 1.0 - exp(-vel * dt)

## FOV de uma mira com ampliação "mag": 2·atan(tan(FOV_base/2)/mag). Ponto vermelho
## (mag <= 1,05) usa o FOV de ADS por cima do ombro.
func fov_mira(mag: float) -> float:
	if mag <= 1.05:
		return cfg.aim_fov
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(cfg.fov) * 0.5) / mag))

## Quanto o olhar deve desacelerar mirando (proporcional ao campo de visão).
func escala_sens_mira() -> float:
	return tan(deg_to_rad(fov_mira(zoom)) * 0.5) / tan(deg_to_rad(cfg.fov) * 0.5)

func setup(p_cfg: CameraConfig) -> void:
	cfg = p_cfg
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pitch_node = Node3D.new()
	add_child(_pitch_node)
	var sph := SphereShape3D.new()
	sph.radius = cfg.collision_margin
	_consulta = PhysicsShapeQueryParameters3D.new()
	_consulta.shape = sph
	_consulta.collision_mask = Actor.LAYER_WORLD
	camera = Camera3D.new()
	camera.fov = cfg.fov
	camera.near = 0.08
	camera.far = 1600.0 * clampf(Settings.distancia, 0.5, 1.0)
	_pitch_node.add_child(camera)
	camera.current = true
	_dist = cfg.arm_length
	_dist_cam = cfg.arm_length
	_lateral = cfg.shoulder_offset

func follow_ship(s: DropShip) -> void:
	ship = s
	_ship_mode = true

func follow_actor(a: Actor) -> void:
	target = a
	_ship_mode = false
	_veiculo_excluido = null
	_excluir()
	_pivot_y = a.global_position.y + cfg.pivot_height

func _excluir() -> void:
	_excluidos.clear()
	var v: Node = null
	if is_instance_valid(target):
		_excluidos.append(target.get_rid())
		v = target.veiculo
		if is_instance_valid(v):
			if v is CollisionObject3D:
				_excluidos.append((v as CollisionObject3D).get_rid())
			var gaiola = v.get("_gaiola")
			if gaiola is CollisionObject3D:
				_excluidos.append((gaiola as CollisionObject3D).get_rid())
	_consulta.exclude = _excluidos
	_veiculo_excluido = v

## Fração livre de uma esfera indo de "de" até "ate" (1 = nada no caminho).
func _varrer(de: Vector3, ate: Vector3) -> float:
	if not is_inside_tree() or de.is_equal_approx(ate):
		return 1.0
	_consulta.transform = Transform3D(Basis(), de)
	_consulta.motion = ate - de
	var r := get_world_3d().direct_space_state.cast_motion(_consulta)
	return r[0] if r.size() > 0 else 1.0

func add_look(dx_deg: float, dy_deg: float) -> void:
	if olho_livre and not (is_instance_valid(target) and target.veiculo):
		var lim := deg_to_rad(cfg.free_look_max_yaw)
		_livre.x = clampf(_livre.x - deg_to_rad(dx_deg), -lim, lim)
		_livre.y = clampf(_livre.y - deg_to_rad(dy_deg), deg_to_rad(cfg.pitch_min) - pitch, deg_to_rad(cfg.pitch_max) - pitch)
		return
	yaw -= deg_to_rad(dx_deg)
	pitch = clampf(pitch - deg_to_rad(dy_deg), deg_to_rad(cfg.pitch_min), deg_to_rad(cfg.pitch_max))

## O jogador mexeu a câmera (magnitude do arrasto/mouse): adia a recentralização no veículo.
func notificar_olhar(mag: float) -> void:
	if mag > 0.5 or olho_livre:
		_sem_olhar = 0.0

func aim_forward() -> Vector3:
	return -camera.global_basis.z

## Origem do raio de mira: à frente da câmera, na altura do personagem.
func aim_origin() -> Vector3:
	return camera.global_position + aim_forward() * _dist_cam

## Direção de mira sem o olho livre (para onde o personagem está virado).
func aim_forward_base() -> Vector3:
	return (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)) * Vector3.FORWARD

func aim_origin_base() -> Vector3:
	return _pivot + Basis(Vector3.UP, yaw) * Vector3(_lateral, 0.0, 0.0)

func estado_nome() -> String:
	return Estado.keys()[estado]

func _estado_personagem() -> Estado:
	var t := target
	if espectador:
		return Estado.SPECTATOR
	if not t.alive:
		return Estado.SPECTATOR
	if t.veiculo:
		return Estado.VEHICLE_DRIVER if t.veiculo.motorista == t else Estado.VEHICLE_PASSENGER
	match t.state:
		Actor.State.SKYDIVE:
			return Estado.SKYDIVE
		Actor.State.PARACHUTE:
			return Estado.PARACHUTE
		Actor.State.IN_SHIP:
			return Estado.NAVE
	if t.aiming:
		return Estado.CHARACTER_SCOPE if scoped else Estado.CHARACTER_ADS
	if olho_livre:
		return Estado.FREE_LOOK
	if t.is_sliding():
		return Estado.CHARACTER_SLIDE
	if t.stance == Actor.Stance.PRONE:
		return Estado.CHARACTER_PRONE
	if t.stance == Actor.Stance.CROUCH:
		return Estado.CHARACTER_CROUCH
	if not t.is_on_floor() and absf(t.velocity.y) > 2.0:
		return Estado.CHARACTER_AIR
	if t.is_sprinting():
		return Estado.CHARACTER_SPRINT
	return Estado.CHARACTER_NORMAL

func _process(delta: float) -> void:
	if cfg == null:
		return
	var want_len := cfg.arm_length
	var want_x := cfg.shoulder_offset * shoulder
	var want_fov := cfg.fov
	var vel_dist := cfg.state_speed
	var vel_pivo := cfg.pivot_speed
	var drop := 0.0
	var pivot := Vector3.ZERO
	if _ship_mode and is_instance_valid(ship):
		estado = Estado.NAVE
		pivot = ship.global_position
		_pivot_y = pivot.y
		want_len = cfg.ship_orbit_distance
		want_x = 0.0
	elif is_instance_valid(target):
		var t := target.get_global_transform_interpolated().origin - target.degrau_adiant_interp()   # degrau: segue o visual
		if target.visual:
			t.y -= target.visual._degrau_i()   # a altura também: o visual sobe a escada liso
		if target.veiculo != _veiculo_excluido:
			_excluir()
		estado = _estado_personagem()
		match estado:
			Estado.CHARACTER_SPRINT:
				want_len = cfg.sprint_length
				want_fov = cfg.fov_sprint
			Estado.CHARACTER_CROUCH:
				want_len = cfg.crouch_length
				drop = cfg.crouch_drop
			Estado.CHARACTER_PRONE:
				want_len = cfg.prone_length
				drop = cfg.prone_drop
			Estado.CHARACTER_SLIDE:
				want_len = cfg.slide_length
				drop = cfg.slide_drop
				want_fov = cfg.fov_slide
			Estado.CHARACTER_AIR:
				want_len = cfg.air_length
			Estado.CHARACTER_ADS, Estado.CHARACTER_SCOPE:
				if target.stance == Actor.Stance.CROUCH:
					drop = cfg.crouch_drop
				elif target.stance == Actor.Stance.PRONE:
					drop = cfg.prone_drop
				drop += cfg.aim_drop
				want_len = cfg.aim_arm_length
				want_x = cfg.aim_shoulder_offset * shoulder
				want_fov = fov_mira(zoom)
				vel_dist = cfg.ads_speed
				if estado == Estado.CHARACTER_SCOPE:
					want_len = 0.0
					want_x = 0.0
					vel_dist = cfg.ads_speed * 1.5
			Estado.FREE_LOOK:
				if target.stance == Actor.Stance.CROUCH:
					want_len = cfg.crouch_length
					drop = cfg.crouch_drop
				elif target.is_sprinting():
					want_len = cfg.sprint_length
					want_fov = cfg.fov_sprint
			Estado.SKYDIVE:
				# quanto mais rápido cai, mais o campo de visão abre (sensação de velocidade)
				want_len = lerpf(cfg.skydive_length, cfg.skydive_length - 0.9, target.mergulho)
				want_x = 0.0
				drop = -0.5
				want_fov += clampf((target.velocity.length() - 14.0) / 24.0, 0.0, 1.0) * 10.0
				vel_pivo = 60.0      # a 38 m/s o atraso afastava a câmera do personagem
			Estado.PARACHUTE:
				want_len = cfg.parachute_length
				want_x = 0.0
				drop = -0.5
			Estado.SPECTATOR:
				want_len = cfg.dead_length
			Estado.VEHICLE_DRIVER, Estado.VEHICLE_PASSENGER:
				var r := _veiculo(delta)
				want_len = r[0]
				want_x = r[1]
				want_fov = r[2]
				drop = r[3]
				vel_pivo = r[4]
				vel_dist = cfg.vehicle_enter_speed
		var alvo_y := t.y + cfg.pivot_height - drop
		_ar_t = 0.0 if target.is_on_floor() else _ar_t + delta
		# um quadro sem chão na quina de um degrau não troca de filtro (o tranco aparecia aí)
		var a_pe := target.veiculo == null and (_ar_t < 0.2 and target.velocity.y < 2.0) and estado != Estado.SKYDIVE and estado != Estado.PARACHUTE
		if a_pe and absf(alvo_y - _pivot_y) < 1.0:
			# a pé: mola criticamente amortecida. Degrau a degrau a altura sobe aos trancos;
			# a mola não muda a velocidade de uma vez (o filtro simples dava um "pulinho"
			# na tela a cada degrau da escada)
			var w := vel_pivo * 0.55
			var dt := minf(delta, 0.05)
			_pivot_vy += (w * w * (alvo_y - _pivot_y) - 2.0 * w * _pivot_vy) * dt
			_pivot_y += _pivot_vy * dt
		else:
			var y_ant := _pivot_y
			_pivot_y = lerpf(_pivot_y, alvo_y, _k(vel_pivo, delta))
			_pivot_vy = (_pivot_y - y_ant) / maxf(delta, 0.001)
		pivot = Vector3(t.x, _pivot_y, t.z)
	if not olho_livre:
		_livre = _livre.lerp(Vector2.ZERO, _k(cfg.free_look_return, delta))
	_pivot = pivot
	global_position = pivot
	# respiração: só com luneta; amplitude angular cai com o zoom para o movimento na tela
	# ficar parecido (~1/3 do raio da mira em 8x), lento como um peito respirando
	var na_luneta := estado == Estado.CHARACTER_SCOPE
	_resp_t += delta
	var amp := 0.0
	if na_luneta:
		amp = deg_to_rad(0.35) * (1.0 if target.velocity.length() < 0.5 else 2.2) * (0.6 if target.stance != Actor.Stance.STAND else 1.0)
	var alvo_r := Vector2(sin(_resp_t * 0.9) + sin(_resp_t * 2.3) * 0.25, sin(_resp_t * 1.3 + 1.0) * 0.6) * amp
	_resp = _resp.lerp(alvo_r, _k(4.0, delta))
	rotation = Vector3(0, yaw + _livre.x + _resp.x, 0)
	_pitch_node.rotation.x = clampf(pitch + _livre.y, deg_to_rad(cfg.pitch_min), deg_to_rad(cfg.pitch_max)) + _resp.y
	# distância e ombro (desejados) e depois a colisão
	# preferência do jogador (Configurações > Controles > Distância da câmera); a mira com
	# zoom (want_len 0) e veículos/balão não mudam
	if not _ship_mode and estado != Estado.CHARACTER_SCOPE and target and target.veiculo == null:
		want_len *= Settings.dist_camera
	_dist = lerpf(_dist, want_len, _k(vel_dist, delta))
	_lateral = lerpf(_lateral, want_x, _k(vel_dist, delta))
	# colisão: do pivô ao ombro e do ombro até a câmera (esfera; ignora o próprio
	# personagem e o veículo dele). Bateu: chega na hora. Liberou: a folga some devagar.
	var lateral := _lateral
	var livre := _dist
	if not _ship_mode:
		var xf := _pitch_node.global_transform
		var ombro := xf * Vector3(_lateral, 0.0, 0.0)
		lateral = _lateral * _varrer(xf.origin, ombro)
		ombro = xf * Vector3(lateral, 0.0, 0.0)
		livre = _dist * _varrer(ombro, xf * Vector3(lateral, 0.0, _dist))
	_folga = lerpf(_folga, 0.0, _k(cfg.collision_return_speed, delta))
	_dist_cam = minf(_dist - _folga, livre)
	_folga = _dist - _dist_cam
	camera.position = Vector3(lateral, 0.0, _dist_cam)
	camera.fov = lerpf(camera.fov, want_fov, _k(cfg.fov_speed if vel_dist < cfg.ads_speed else vel_dist, delta))
	# personagem some na luneta ou com a câmera colada nele (parede atrás)
	if is_instance_valid(target) and not _ship_mode:
		var esconder := estado == Estado.CHARACTER_SCOPE or (_dist_cam < cfg.hide_distance and _dist > cfg.hide_distance)
		if esconder != _escondido or target.visual.visible == esconder:
			_escondido = esconder
			target.visual.visible = not esconder
	shake = move_toward(shake, 0.0, delta * 2.5)
	camera.h_offset = randf_range(-1.0, 1.0) * shake * 0.06
	camera.v_offset = randf_range(-1.0, 1.0) * shake * 0.06

## Câmera de perseguição: devolve [distância, lateral, fov, drop, rapidez da altura].
## Distância/FOV pela velocidade (perfil do veículo); segue a traseira com atraso, olha um
## pouco para dentro da curva e abre para fora; capotado não gira junto; o jogador pode
## olhar em volta e ela volta para trás sozinha depois de recentrar_s segundos.
func _veiculo(delta: float) -> Array:
	var v: Veiculo = target.veiculo
	var perfil: PerfilCameraVeiculo = v.perfil_camera if v.perfil_camera != null else PERFIL_PADRAO
	var vmax := v.vel_maxima()
	var sn := clampf(absf(v.velocidade) / maxf(vmax, 0.1), 0.0, 1.3)
	# esterço positivo = curva para a esquerda (yaw aumenta): olha para a esquerda e abre à direita
	var curva := clampf(v.ester / maxf(v.ester_maximo(), 0.01), -1.0, 1.0) * clampf(sn * 1.5, 0.0, 1.0)
	# capotado ou de lado: guarda a última direção (a câmera não rola junto)
	var cima := v.global_basis.y
	if cima.y > 0.5:
		_veic_yaw = v.global_rotation.y
	if estado == Estado.VEHICLE_DRIVER:
		_sem_olhar += delta
		var re := v.velocidade < -1.5
		var alvo := _veic_yaw + (PI if re else 0.0) + curva * perfil.antecipar_curva
		if olhar_tras:
			yaw = lerp_angle(yaw, _veic_yaw + PI, _k(14.0, delta))
			pitch = lerpf(pitch, perfil.pitch, _k(6.0, delta))
		elif _sem_olhar > perfil.recentrar_s and (absf(v.velocidade) > 2.0 or _sem_olhar > perfil.recentrar_s + 2.5):
			var vel := perfil.recentrar_vel if _sem_olhar < perfil.recentrar_s + 1.0 else perfil.seguir_giro
			yaw = lerp_angle(yaw, alvo, _k(vel, delta))
			pitch = lerpf(pitch, perfil.pitch, _k(1.5, delta))
	var drop := -(perfil.altura_pivo - cfg.pivot_height)
	return [perfil.distancia(sn), perfil.lateral + curva * perfil.lateral_curva, perfil.fov(sn), drop, perfil.suavizar_altura]
