class_name Effects
extends Node3D
## Efeitos baratos com pool: trilhas de bala, impactos e números de dano.

const TRACER_POOL := 48
const NUMBER_POOL := 16

var _tracers: Array[MeshInstance3D] = []
var _tracer_life: Array[float] = []
var _next := 0
var _numbers: Array[Label3D] = []
var _number_life: Array[float] = []
var _next_num := 0
var _impacts: Array[MeshInstance3D] = []
var _impact_life: Array[float] = []
var _next_imp := 0

func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.035, 0.035, 1.0)
	for i in TRACER_POOL:
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tracers.append(mi)
		_tracer_life.append(0.0)
	for i in NUMBER_POOL:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0022
		l.font_size = 40
		l.outline_size = 12
		l.visible = false
		add_child(l)
		_numbers.append(l)
		_number_life.append(0.0)
	var s := SphereMesh.new()
	s.radius = 0.08
	s.height = 0.16
	for i in 16:
		var m := MeshInstance3D.new()
		m.mesh = s
		m.material_override = Toon.mat(Color(1, 0.95, 0.7), 1.5, false)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_impacts.append(m)
		_impact_life.append(0.0)

func tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var d := from.distance_to(to)
	if d < 0.3:
		return
	var mi := _tracers[_next]
	_tracer_life[_next] = 0.06
	_next = (_next + 1) % TRACER_POOL
	mi.material_override = Toon.mat(color.lerp(Color.WHITE, 0.4), 2.0, false)
	mi.visible = true
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	mi.scale = Vector3(1, 1, d)

func impact(pos: Vector3) -> void:
	var m := _impacts[_next_imp]
	_impact_life[_next_imp] = 0.12
	_next_imp = (_next_imp + 1) % _impacts.size()
	m.global_position = pos
	m.visible = true

func damage_number(pos: Vector3, amount: float, headshot: bool, shield: bool) -> void:
	var l := _numbers[_next_num]
	_number_life[_next_num] = 0.9
	_next_num = (_next_num + 1) % NUMBER_POOL
	l.text = str(roundi(amount))
	l.modulate = Color(1, 0.85, 0.2) if headshot else (Color(0.5, 0.8, 1) if shield else Color.WHITE)
	l.font_size = 56 if headshot else 40
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.4, randf_range(-0.3, 0.3))
	l.visible = true

func _process(delta: float) -> void:
	for i in TRACER_POOL:
		if _tracer_life[i] > 0.0:
			_tracer_life[i] -= delta
			if _tracer_life[i] <= 0.0:
				_tracers[i].visible = false
	for i in NUMBER_POOL:
		if _number_life[i] > 0.0:
			_number_life[i] -= delta
			_numbers[i].position.y += delta * 0.8
			_numbers[i].modulate.a = clampf(_number_life[i] * 2.0, 0.0, 1.0)
			if _number_life[i] <= 0.0:
				_numbers[i].visible = false
	for i in _impacts.size():
		if _impact_life[i] > 0.0:
			_impact_life[i] -= delta
			if _impact_life[i] <= 0.0:
				_impacts[i].visible = false
