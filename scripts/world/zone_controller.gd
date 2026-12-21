class_name ZoneController
extends Node3D
## Zona segura em fases (dados em ZoneConfig). Dano 1×/s fora do círculo.

signal phase_started(index: int, waiting: bool)
signal warning(text: String)

enum Phase { IDLE, WAIT, SHRINK, DONE }

var config: ZoneConfig
var island: GameMap
var center := Vector2.ZERO
var radius := 320.0
var next_center := Vector2.ZERO
var next_radius := 320.0
var phase_index := -1
var phase: Phase = Phase.IDLE
var time_left := 0.0
var _from_center := Vector2.ZERO
var _from_radius := 0.0
var _phase_total := 1.0
var _damage_timer := 0.0
var _wall: MeshInstance3D
var _rng := RandomNumberGenerator.new()

func setup(p_config: ZoneConfig, p_island: GameMap, seed_value: int) -> void:
	config = p_config
	island = p_island
	_rng.seed = seed_value + 77
	radius = config.start_radius
	next_radius = radius
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1100.0
	cyl.radial_segments = 64
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_wall = MeshInstance3D.new()
	_wall.mesh = cyl
	_wall.material_override = Toon.transparent(Color(0.64, 0.3, 1.0, 0.28))
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	_update_wall()

func start(delay: float) -> void:
	phase = Phase.WAIT
	phase_index = -1
	time_left = delay
	_phase_total = delay
	next_center = center
	next_radius = radius

func current_damage() -> float:
	if phase_index < 0:
		return 0.0
	return config.phases[mini(phase_index, config.phases.size() - 1)].damage_per_second

func is_inside(pos: Vector3) -> bool:
	return Vector2(pos.x, pos.z).distance_to(center) <= radius

func _advance() -> void:
	if phase == Phase.WAIT:
		if phase_index < 0:
			# Fim do atraso inicial: escolhe o primeiro círculo.
			phase_index = 0
			_pick_next()
			time_left = config.phases[0].wait_time
			_phase_total = time_left
			phase_started.emit(phase_index, true)
			warning.emit("A tempestade vai fechar!")
			return
		phase = Phase.SHRINK
		_from_center = center
		_from_radius = radius
		time_left = config.phases[phase_index].shrink_time
		_phase_total = time_left
		phase_started.emit(phase_index, false)
		warning.emit("A tempestade está fechando!")
		Sfx.play("zone", -4.0)
	elif phase == Phase.SHRINK:
		center = next_center
		radius = next_radius
		if phase_index + 1 >= config.phases.size():
			phase = Phase.DONE
			return
		phase_index += 1
		phase = Phase.WAIT
		_pick_next()
		time_left = config.phases[phase_index].wait_time
		_phase_total = time_left
		phase_started.emit(phase_index, true)

func _pick_next() -> void:
	var r_next := config.phases[phase_index].end_radius
	for k in 30:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * maxf(radius - r_next, 0.0) * 0.45   # centro anda pouco: a parede não corre mais que o jogador
		var c := center + Vector2(cos(a), sin(a)) * d
		if island.is_land(c.x, c.y) or k == 29:
			next_center = c
			break
	next_radius = r_next

func _process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.DONE:
		_update_wall()
		return
	time_left -= delta
	if phase == Phase.SHRINK:
		var t := 1.0 - clampf(time_left / _phase_total, 0.0, 1.0)
		center = _from_center.lerp(next_center, t)
		radius = lerpf(_from_radius, next_radius, t)
	if time_left <= 0.0:
		_advance()
	_update_wall()

func _update_wall() -> void:
	if _wall:
		_wall.position = Vector3(center.x, 300.0, center.y)
		var r := maxf(radius, 0.5)
		_wall.scale = Vector3(r, 1.0, r)

## Aplica o dano da tempestade a quem está fora (chamado pela partida).
func tick_damage(delta: float, actors: Array) -> void:
	if phase_index < 0:
		return
	_damage_timer -= delta
	if _damage_timer > 0.0:
		return
	_damage_timer = 1.0
	var dmg := current_damage()
	for a in actors:
		if a.alive and a.state == Actor.State.GROUND and not is_inside(a.global_position):
			a.take_damage(dmg, null, false, "Tempestade", true)

func status_text() -> String:
	match phase:
		Phase.WAIT:
			if phase_index < 0:
				return "Tempestade em %ds" % ceili(time_left)
			return "Fase %d • fecha em %ds" % [phase_index + 1, ceili(time_left)]
		Phase.SHRINK:
			return "Fase %d • FECHANDO %ds" % [phase_index + 1, ceili(time_left)]
		Phase.DONE:
			return "Zona final"
	return ""
