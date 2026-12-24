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
var tiro: EfeitosTiro
var vidro: Node3D      # vidraças estilhaçando

func _ready() -> void:
	tiro = EfeitosTiro.new()
	add_child(tiro)
	vidro = preload("res://scripts/combat/vidro_quebrando.gd").new()
	add_child(vidro)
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

# ---------------------------------------------------------------- estilhaços (picareta)
const CACOS := 48
var _cacos: Array[MeshInstance3D] = []
var _caco_v: Array[Vector3] = []
var _caco_w: Array[Vector3] = []
var _caco_vida: Array[float] = []
var _caco_esc: Array[float] = []
var _prox_caco := 0

func _criar_cacos() -> void:
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	for i in CACOS:
		var m := MeshInstance3D.new()
		m.mesh = b
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_cacos.append(m)
		_caco_v.append(Vector3.ZERO)
		_caco_w.append(Vector3.ZERO)
		_caco_vida.append(0.0)
		_caco_esc.append(0.1)

## Lascas voando do ponto do golpe (cor do material), com gravidade e giro.
func estilhacos(pos: Vector3, cor: Color, n: int, forca := 4.0, tam := 0.1) -> void:
	if _cacos.is_empty():
		_criar_cacos()
	for k in n:
		var i := _prox_caco
		_prox_caco = (_prox_caco + 1) % CACOS
		var m := _cacos[i]
		m.material_override = Toon.mat(cor.darkened(float(randi() % 3) * 0.1), 0.0, false)
		m.global_position = pos + Vector3(randf_range(-0.15, 0.15), randf_range(-0.1, 0.2), randf_range(-0.15, 0.15))
		_caco_v[i] = Vector3(randf_range(-1, 1), randf_range(0.6, 1.6), randf_range(-1, 1)).normalized() * forca * randf_range(0.5, 1.2)
		_caco_w[i] = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
		_caco_vida[i] = randf_range(0.5, 0.9)
		_caco_esc[i] = tam * randf_range(0.6, 1.4)
		m.scale = Vector3.ONE * _caco_esc[i]
		m.visible = true

## Árvore destruída: tomba para o lado oposto ao golpe, quica e afunda.
## CORREÇÃO DE CRASH: a malha da vegetação usa um shader que lê INSTANCE_CUSTOM (dado de
## MultiMesh). Desenhar essa malha num MeshInstance3D comum lia dados de instância que não
## existem — no renderizador Mobile/GLES do Android isso derrubava o jogo ao quebrar árvores.
## Agora a árvore que cai é um MultiMesh de 1 instância, com o mesmo dado de cor/vento.
func queda_arvore(malha: Mesh, xf: Transform3D, dir: Vector3, custom := Color(0.5, 0.5, 0.5, 0.0)) -> void:
	var pivo := Node3D.new()
	add_child(pivo)
	pivo.global_position = xf.origin
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = malha
	mm.instance_count = 1
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivo.add_child(mi)
	mm.set_instance_transform(0, Transform3D(xf.basis, Vector3.ZERO))
	mm.set_instance_custom_data(0, custom)
	var d := Vector3(dir.x, 0, dir.z)
	if d.length() < 0.01:
		d = Vector3.FORWARD
	var eixo := Vector3.UP.cross(d.normalized()).normalized()
	var tw := pivo.create_tween()
	tw.tween_method(func(a: float) -> void: pivo.basis = Basis(eixo, a), 0.0, PI * 0.5, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(a: float) -> void: pivo.basis = Basis(eixo, a), PI * 0.5, PI * 0.44, 0.12)
	tw.tween_method(func(a: float) -> void: pivo.basis = Basis(eixo, a), PI * 0.44, PI * 0.5, 0.12)
	tw.tween_interval(0.5)
	tw.tween_property(pivo, "scale", Vector3(0.01, 0.01, 0.01), 0.45).set_ease(Tween.EASE_IN)
	tw.tween_callback(pivo.queue_free)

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

## Cores do número de dano:
##  dourado = crítico (cabeça), seja no escudo ou na vida;
##  azul = dano que caiu no escudo;  branco = dano direto na vida.
const COR_CRITICO := Color(1.0, 0.8, 0.15)
const COR_ESCUDO := Color(0.35, 0.72, 1.0)
const COR_VIDA := Color(1, 1, 1)

func damage_number(pos: Vector3, amount: float, headshot: bool, shield: bool, desloca := 0.0) -> void:
	if amount < 0.5:
		return
	var l := _numbers[_next_num]
	_number_life[_next_num] = 0.9
	_next_num = (_next_num + 1) % NUMBER_POOL
	l.text = str(roundi(amount))
	l.modulate = COR_CRITICO if headshot else (COR_ESCUDO if shield else COR_VIDA)
	l.outline_modulate = Color(0.35, 0.2, 0.0) if headshot else (Color(0.0, 0.12, 0.3) if shield else Color(0, 0, 0))
	l.font_size = 58 if headshot else 40
	l.scale = Vector3.ONE * 1.6
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3) + desloca, 0.4 + absf(desloca) * 0.5, randf_range(-0.3, 0.3))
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
			# "pulo" ao aparecer: começa grande e assenta
			_numbers[i].scale = _numbers[i].scale.lerp(Vector3.ONE, 1.0 - exp(-delta * 14.0))
			_numbers[i].modulate.a = clampf(_number_life[i] * 2.0, 0.0, 1.0)
			if _number_life[i] <= 0.0:
				_numbers[i].visible = false
	for i in _cacos.size():
		if _caco_vida[i] > 0.0:
			_caco_vida[i] -= delta
			_caco_v[i].y -= 16.0 * delta
			var m := _cacos[i]
			m.global_position += _caco_v[i] * delta
			m.rotation += _caco_w[i] * delta
			m.scale = Vector3.ONE * _caco_esc[i] * clampf(_caco_vida[i] * 4.0, 0.0, 1.0)
			if _caco_vida[i] <= 0.0:
				m.visible = false
	for i in _impacts.size():
		if _impact_life[i] > 0.0:
			_impact_life[i] -= delta
			if _impact_life[i] <= 0.0:
				_impacts[i].visible = false

# ---------------------------------------------------------------- explosão (granada)
## Clarão + bola de fogo + fumaça + lascas. Tudo em pool (sem luz dinâmica, sem sombra).
const EXPLOSOES := 3
var _expl: Array = []          # cada item: [clarao, fogo, fumaca(Array)]
var _prox_expl := 0

func _criar_explosoes() -> void:
	var esf := SphereMesh.new()
	esf.radius = 1.0
	esf.height = 2.0
	esf.radial_segments = 12
	esf.rings = 6
	for i in EXPLOSOES:
		var clarao := MeshInstance3D.new()
		clarao.mesh = esf
		var mc := StandardMaterial3D.new()
		mc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mc.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mc.albedo_color = Color(1.0, 0.85, 0.5, 1.0)
		clarao.material_override = mc
		var fogo := MeshInstance3D.new()
		fogo.mesh = esf
		var mf := StandardMaterial3D.new()
		mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mf.albedo_color = Color(1.0, 0.45, 0.1, 0.9)
		fogo.material_override = mf
		var fumaca: Array[MeshInstance3D] = []
		for k in 6:
			var f := MeshInstance3D.new()
			f.mesh = esf
			var mm := StandardMaterial3D.new()
			mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mm.albedo_color = Color(0.32, 0.3, 0.3, 0.0)
			mm.roughness = 1.0
			f.material_override = mm
			fumaca.append(f)
		for n: MeshInstance3D in [clarao, fogo] + fumaca:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visible = false
			add_child(n)
		_expl.append([clarao, fogo, fumaca])

func explosao(pos: Vector3) -> void:
	if _expl.is_empty():
		_criar_explosoes()
	var e: Array = _expl[_prox_expl]
	_prox_expl = (_prox_expl + 1) % EXPLOSOES
	var clarao: MeshInstance3D = e[0]
	var fogo: MeshInstance3D = e[1]
	var fumaca: Array = e[2]
	var tw := create_tween().set_parallel(true)
	clarao.global_position = pos
	clarao.scale = Vector3.ONE * 0.5
	clarao.visible = true
	(clarao.material_override as StandardMaterial3D).albedo_color.a = 1.0
	tw.tween_property(clarao, "scale", Vector3.ONE * 4.2, 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_property(clarao.material_override, "albedo_color:a", 0.0, 0.18)
	fogo.global_position = pos
	fogo.scale = Vector3.ONE * 0.6
	fogo.visible = true
	(fogo.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.55, 0.12, 0.95)
	tw.tween_property(fogo, "scale", Vector3.ONE * 2.8, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(fogo.material_override, "albedo_color", Color(0.55, 0.15, 0.05, 0.0), 0.45)
	for k in fumaca.size():
		var f: MeshInstance3D = fumaca[k]
		var a := TAU * k / fumaca.size()
		var dir := Vector3(cos(a), 0.6 + 0.3 * sin(a * 2.0), sin(a)).normalized()
		f.global_position = pos + dir * 0.4
		f.scale = Vector3.ONE * 0.5
		f.visible = true
		var m := f.material_override as StandardMaterial3D
		m.albedo_color = Color(0.36, 0.33, 0.32, 0.75)
		var dur := randf_range(1.4, 2.1)
		tw.tween_property(f, "global_position", pos + dir * 3.2 + Vector3(0, 2.0, 0), dur).set_ease(Tween.EASE_OUT)
		tw.tween_property(f, "scale", Vector3.ONE * randf_range(1.8, 2.6), dur).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		clarao.visible = false
		fogo.visible = false
		for f: MeshInstance3D in fumaca:
			f.visible = false)
	estilhacos(pos, Color(0.35, 0.3, 0.25), 14, 9.0, 0.12)
	estilhacos(pos, Color(1.0, 0.6, 0.2), 8, 11.0, 0.07)
