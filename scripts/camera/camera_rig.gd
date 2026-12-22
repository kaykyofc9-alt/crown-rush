class_name CameraRig
extends Node3D
## Câmera em 3ª pessoa: yaw (este nó) → pitch → SpringArm3D (ombro) → Camera3D.
## Atualizada em _process com a posição interpolada do alvo (lisa a 90/120 FPS).

var cfg: CameraConfig
var target: Actor
var ship: DropShip
var yaw := 0.0
var pitch := -0.15
var shoulder := 1.0
var zoom := 1.0
var scoped := false
var sprint_fov := false

var camera: Camera3D
var _pitch_node: Node3D
var _arm: SpringArm3D
var _arm_len := 1.85
var _shoulder_x := 0.6
var _pivot_y := 0.0
var _ship_mode := true
## Tremida (picareta, explosões): some sozinha.
var shake := 0.0
## Balanço de respiração na luneta (radianos), aplicado só na câmera: o tiro segue a câmera,
## então a mira balança de verdade (cresce com o zoom).
var _resp := Vector2.ZERO
var _resp_t := 0.0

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
	_arm = SpringArm3D.new()
	_arm.collision_mask = Actor.LAYER_WORLD
	_arm.margin = cfg.collision_margin
	var sph := SphereShape3D.new()
	sph.radius = cfg.collision_margin
	_arm.shape = sph
	_arm.spring_length = cfg.arm_length
	_pitch_node.add_child(_arm)
	camera = Camera3D.new()
	camera.fov = cfg.fov
	camera.near = 0.08
	camera.far = 1600.0 * clampf(Settings.distancia, 0.5, 1.0)
	_arm.add_child(camera)
	camera.current = true

func follow_ship(s: DropShip) -> void:
	ship = s
	_ship_mode = true

func follow_actor(a: Actor) -> void:
	target = a
	_ship_mode = false
	_arm.clear_excluded_objects()
	_arm.add_excluded_object(a.get_rid())
	_pivot_y = a.global_position.y + cfg.pivot_height

func add_look(dx_deg: float, dy_deg: float) -> void:
	yaw -= deg_to_rad(dx_deg)
	pitch = clampf(pitch - deg_to_rad(dy_deg), deg_to_rad(cfg.pitch_min), deg_to_rad(cfg.pitch_max))

func aim_forward() -> Vector3:
	return -camera.global_basis.z

## Origem do raio de mira: à frente da câmera, na altura do personagem.
func aim_origin() -> Vector3:
	return camera.global_position + aim_forward() * _arm.get_hit_length()

func _process(delta: float) -> void:
	if cfg == null:
		return
	var pivot := Vector3.ZERO
	var want_len := cfg.arm_length
	var want_x := cfg.shoulder_offset * shoulder
	var want_fov := cfg.fov
	if _ship_mode and is_instance_valid(ship):
		pivot = ship.global_position
		want_len = cfg.ship_orbit_distance
		want_x = 0.0
	elif is_instance_valid(target):
		var t := target.get_global_transform_interpolated().origin
		var drop := 0.0
		if target.stance == Actor.Stance.CROUCH:
			drop = cfg.crouch_drop
		elif target.stance == Actor.Stance.PRONE:
			drop = cfg.prone_drop
		if target.state == Actor.State.SKYDIVE or target.state == Actor.State.PARACHUTE:
			want_len = 5.5
			want_x = 0.0
			drop = -0.5
			# quanto mais rápido cai, mais o campo de visão abre (sensação de velocidade)
			if target.state == Actor.State.SKYDIVE:
				want_fov += clampf((target.velocity.length() - 14.0) / 24.0, 0.0, 1.0) * 10.0
				want_len = lerpf(5.5, 4.6, target.mergulho)
		if not target.alive:
			want_len = 6.0
		if target.veiculo:
			want_len = 6.2
			want_x = 0.0
			drop = -0.55
		if target.aiming and target.alive:
			drop += cfg.aim_drop
		# no ar segue bem mais rápido (a 38 m/s o atraso afastava a câmera do personagem)
		var seg := 60.0 if target.state == Actor.State.SKYDIVE else 14.0
		_pivot_y = lerpf(_pivot_y, t.y + cfg.pivot_height - drop, clampf(delta * seg, 0.0, 1.0))
		pivot = Vector3(t.x, _pivot_y, t.z)
		if target.aiming:
			want_len = cfg.aim_arm_length
			want_x = cfg.aim_shoulder_offset * shoulder
			want_fov = fov_mira(zoom)
			if scoped:
				want_len = 0.0
				want_x = 0.0
		elif sprint_fov:
			want_fov = cfg.fov_sprint
		target.visual.visible = not (scoped and target.aiming)
	global_position = pivot
	# respiração: só com luneta; amplitude angular cai com o zoom para o movimento na tela
	# ficar parecido (~1/3 do raio da mira em 8x), lento como um peito respirando
	var na_luneta := scoped and is_instance_valid(target) and target.aiming and target.alive
	_resp_t += delta
	var amp := 0.0
	if na_luneta:
		amp = deg_to_rad(0.35) * (1.0 if target.velocity.length() < 0.5 else 2.2) * (0.6 if target.stance != Actor.Stance.STAND else 1.0)
	var alvo_r := Vector2(sin(_resp_t * 0.9) + sin(_resp_t * 2.3) * 0.25, sin(_resp_t * 1.3 + 1.0) * 0.6) * amp
	_resp = _resp.lerp(alvo_r, clampf(delta * 4.0, 0.0, 1.0))
	rotation = Vector3(0, yaw + _resp.x, 0)
	_pitch_node.rotation.x = pitch + _resp.y
	var k := clampf(delta * cfg.arm_lerp, 0.0, 1.0)
	_arm_len = lerpf(_arm_len, want_len, k)
	_shoulder_x = lerpf(_shoulder_x, want_x, k)
	_arm.spring_length = _arm_len
	_arm.position.x = _shoulder_x
	camera.fov = lerpf(camera.fov, want_fov, clampf(delta * cfg.fov_lerp, 0.0, 1.0))
	shake = move_toward(shake, 0.0, delta * 2.5)
	camera.h_offset = randf_range(-1.0, 1.0) * shake * 0.06
	camera.v_offset = randf_range(-1.0, 1.0) * shake * 0.06
