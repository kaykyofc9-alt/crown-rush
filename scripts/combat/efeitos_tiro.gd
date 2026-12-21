class_name EfeitosTiro
extends Node3D
## Efeitos de tiro e de corpo, todos em pool (nada é criado durante a partida):
## fogo do cano (pétalas + estrela), fumaça do cano, cápsulas que quicam,
## traçante que viaja, poeira (deslize/pouso/impacto) e sangue (gotas + névoa).
## Sem luz dinâmica e sem sombra: barato no celular.

const N_NUVENS := 110
const N_CAPSULAS := 36
const N_TRACANTES := 32
const N_FOGOS := 6
const VEL_TRACANTE := 320.0       # m/s (visual)

var _mat_luz_petala: ShaderMaterial
var _mat_luz_estrela: ShaderMaterial
var _mat_luz_tracante: ShaderMaterial
var _mat_nuvem: ShaderMaterial
var _mat_gota: ShaderMaterial

# nuvens/partículas: [mesh, pos, vel, vida, vida_max, tam0, tam1, arrasto, gravidade, cor]
var _nuv: Array[MeshInstance3D] = []
var _nuv_pos: Array[Vector3] = []
var _nuv_vel: Array[Vector3] = []
var _nuv_vida := PackedFloat32Array()
var _nuv_max := PackedFloat32Array()
var _nuv_t0 := PackedFloat32Array()
var _nuv_t1 := PackedFloat32Array()
var _nuv_arr := PackedFloat32Array()
var _nuv_g := PackedFloat32Array()
var _nuv_cheia := PackedFloat32Array()
var _prox_nuv := 0

var _cap: Array[MeshInstance3D] = []
var _cap_vel: Array[Vector3] = []
var _cap_giro: Array[Vector3] = []
var _cap_chao := PackedFloat32Array()
var _cap_vida := PackedFloat32Array()
var _prox_cap := 0

var _tra: Array[MeshInstance3D] = []
var _tra_de: Array[Vector3] = []
var _tra_ate: Array[Vector3] = []
var _tra_t := PackedFloat32Array()
var _tra_dur := PackedFloat32Array()
var _tra_comp := PackedFloat32Array()
var _prox_tra := 0

var _fogo_p: Array[MeshInstance3D] = []
var _fogo_e: Array[MeshInstance3D] = []
var _fogo_vida := PackedFloat32Array()
var _prox_fogo := 0

func _ready() -> void:
	# tudo aqui é movido no _process: sem interpolação de física (senão o efeito
	# aparece um quadro na posição antiga — o fogo do cano "pulava" para o tiro anterior)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var luz := load("res://shaders/fx_luz.gdshader") as Shader
	_mat_luz_petala = ShaderMaterial.new()
	_mat_luz_petala.shader = luz
	_mat_luz_petala.set_shader_parameter("modo", 0)
	_mat_luz_estrela = ShaderMaterial.new()
	_mat_luz_estrela.shader = luz
	_mat_luz_estrela.set_shader_parameter("modo", 1)
	_mat_luz_tracante = ShaderMaterial.new()
	_mat_luz_tracante.shader = luz
	_mat_luz_tracante.set_shader_parameter("modo", 2)
	_mat_luz_tracante.set_shader_parameter("largura", 0.06)
	var fum := load("res://shaders/fx_fumaca.gdshader") as Shader
	_mat_nuvem = ShaderMaterial.new()
	_mat_nuvem.shader = fum
	_mat_gota = ShaderMaterial.new()
	_mat_gota.shader = fum
	_mat_gota.set_shader_parameter("dureza", 1.0)

	var quad := QuadMesh.new()
	for i in N_NUVENS:
		var m := _mi(quad, _mat_nuvem)
		_nuv.append(m)
		_nuv_pos.append(Vector3.ZERO)
		_nuv_vel.append(Vector3.ZERO)
	for arr in [_nuv_vida, _nuv_max, _nuv_t0, _nuv_t1, _nuv_arr, _nuv_g, _nuv_cheia]:
		arr.resize(N_NUVENS)
	_nuv_vida.fill(0.0)

	var cil := CylinderMesh.new()
	cil.top_radius = 0.0075
	cil.bottom_radius = 0.0075
	cil.height = 0.032
	cil.radial_segments = 6
	cil.rings = 1
	var latao := StandardMaterial3D.new()
	latao.albedo_color = Color(0.86, 0.66, 0.27)
	latao.metallic = 0.85
	latao.roughness = 0.3
	for i in N_CAPSULAS:
		var m := _mi(cil, latao)
		_cap.append(m)
		_cap_vel.append(Vector3.ZERO)
		_cap_giro.append(Vector3.ZERO)
	_cap_chao.resize(N_CAPSULAS)
	_cap_vida.resize(N_CAPSULAS)
	_cap_vida.fill(0.0)

	for i in N_TRACANTES:
		var m := _mi(quad, _mat_luz_tracante)
		m.custom_aabb = AABB(Vector3(-1, -1, -0.6), Vector3(2, 2, 1.2))
		_tra.append(m)
		_tra_de.append(Vector3.ZERO)
		_tra_ate.append(Vector3.ZERO)
	for arr in [_tra_t, _tra_dur, _tra_comp]:
		arr.resize(N_TRACANTES)
	_tra_t.fill(-1.0)

	var petalas := _malha_petalas()
	var estrela := QuadMesh.new()
	for i in N_FOGOS:
		_fogo_p.append(_mi(petalas, _mat_luz_petala))
		_fogo_e.append(_mi(estrela, _mat_luz_estrela))
	_fogo_vida.resize(N_FOGOS)
	_fogo_vida.fill(0.0)

func _mi(malha: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = malha
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m

## 3 pétalas cruzadas (60° entre si) saindo para -Z (frente do cano).
func _malha_petalas() -> ArrayMesh:
	var vs := PackedVector3Array()
	var uvs := PackedVector2Array()
	for k in 3:
		var b := Basis(Vector3.FORWARD, k * PI / 3.0)
		var v := [b * Vector3(-0.5, 0, 0), b * Vector3(0.5, 0, 0), b * Vector3(0.5, 0, -1), b * Vector3(-0.5, 0, -1)]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in [0, 1, 2, 0, 2, 3]:
			vs.append(v[i])
			uvs.append(uv[i])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# ---------------------------------------------------------------- API
## Fogo do cano + fumaça + cápsula. "tipo" = WeaponData.Kind; "lado" = direita da arma.
func tiro(cano: Vector3, dir: Vector3, lado: Vector3, tipo: int, chao_y: float) -> void:
	var tam := 1.0
	var cor := Color(1.0, 0.6, 0.2)
	match tipo:
		WeaponData.Kind.SNIPER:
			tam = 1.7
		WeaponData.Kind.SHOTGUN:
			tam = 1.6
			cor = Color(1.0, 0.5, 0.15)
		WeaponData.Kind.SMG:
			tam = 0.75
		WeaponData.Kind.PISTOL:
			tam = 0.7
	# fogo
	var i := _prox_fogo
	_prox_fogo = (_prox_fogo + 1) % N_FOGOS
	var f := dir.normalized()
	var x := f.cross(Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT).normalized()
	var y := x.cross(f).normalized()
	var giro := Basis(x, y, -f) * Basis(Vector3.FORWARD, randf() * TAU)   # -Z = frente
	var comp := randf_range(0.28, 0.42) * tam
	var larg := randf_range(0.12, 0.17) * tam
	var p := _fogo_p[i]
	p.global_transform = Transform3D(giro * Basis.from_scale(Vector3(larg, larg, comp)), cano)
	var e := _fogo_e[i]
	e.global_transform = Transform3D(giro * Basis.from_scale(Vector3.ONE * randf_range(0.16, 0.22) * tam), cano + f * 0.03)
	p.visible = true
	e.visible = true
	for m: GeometryInstance3D in [p, e]:
		m.set_instance_shader_parameter("cor", cor)
		m.set_instance_shader_parameter("semente", randf() * 10.0)
		m.set_instance_shader_parameter("fade", 1.0)
	_fogo_vida[i] = 0.05
	# fumaça do cano (sobe e espalha)
	var nf := 2 if tipo == WeaponData.Kind.SHOTGUN or tipo == WeaponData.Kind.SNIPER else 1
	for k in nf:
		_nuvem(cano + dir * 0.12, dir * randf_range(1.2, 2.4) + Vector3(0, 0.5, 0), randf_range(0.5, 0.8),
			0.07 * tam, 0.45 * tam, 3.5, -0.6, Color(0.82, 0.82, 0.8, 0.22), _mat_nuvem)
	# cápsula (escopeta: cartucho vermelho maior; sniper: maior)
	if tipo != WeaponData.Kind.MELEE:
		_capsula(cano - dir * 0.35 + lado * 0.05 + Vector3(0, 0.04, 0), lado, tipo, chao_y)

func tracante(de: Vector3, ate: Vector3, tipo: int) -> void:
	var d := de.distance_to(ate)
	if d < 1.0:
		return
	var i := _prox_tra
	_prox_tra = (_prox_tra + 1) % N_TRACANTES
	_tra_de[i] = de
	_tra_ate[i] = ate
	_tra_t[i] = 0.0
	var vel := VEL_TRACANTE * (1.6 if tipo == WeaponData.Kind.SNIPER else 1.0)
	_tra_dur[i] = maxf(d / vel, 0.03)
	_tra_comp[i] = minf(d * 0.6, 7.0 if tipo == WeaponData.Kind.SNIPER else 4.0)
	var m := _tra[i]
	m.set_instance_shader_parameter("cor", Color(1.0, 0.58, 0.2) if tipo != WeaponData.Kind.SNIPER else Color(1.0, 0.85, 0.6))
	m.set_instance_shader_parameter("fade", 1.0)
	_posicionar_tracante(i)
	m.visible = true

## Impacto no cenário: poeira da cor do material + faíscas curtas.
func impacto(pos: Vector3, normal: Vector3, cor := Color(0.62, 0.58, 0.52, 0.6)) -> void:
	var n := normal if normal.length() > 0.1 else Vector3.UP
	_nuvem(pos + n * 0.05, n * 1.2, 0.45, 0.08, 0.5, 4.0, -0.4, cor, _mat_nuvem)
	for k in 3:
		var v := (n + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 0.9), randf_range(-0.8, 0.8))).normalized() * randf_range(3.0, 6.0)
		_nuvem(pos, v, randf_range(0.1, 0.18), 0.03, 0.015, 1.0, 9.0, Color(1.0, 0.82, 0.45, 1.0), _mat_gota)

## Sangue: jato de gotas na direção do tiro + névoa vermelha rápida.
func sangue(pos: Vector3, dir: Vector3, forte := false) -> void:
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	var n := 9 if forte else 6
	for k in n:
		var v := (d * randf_range(0.6, 1.0) + Vector3(randf_range(-0.5, 0.5), randf_range(-0.1, 0.6), randf_range(-0.5, 0.5))) * randf_range(2.0, 4.5)
		_nuvem(pos, v, randf_range(0.35, 0.6), randf_range(0.05, 0.09), 0.04, 0.6, 9.8,
			Color(0.55, 0.02, 0.03, 1.0).lerp(Color(0.35, 0.0, 0.02, 1.0), randf()), _mat_gota)
	_nuvem(pos, d * 1.4, 0.35, 0.16, 0.75 if forte else 0.55, 5.0, 0.0, Color(0.62, 0.04, 0.05, 0.6), _mat_nuvem)

## Poeira de pés (deslize) ou anel de pouso. "forca" 0..1.
func poeira(pos: Vector3, forca: float, anel := false, cor := Color(0.74, 0.66, 0.54, 0.5)) -> void:
	if anel:
		var n := 7 + int(forca * 5.0)
		for k in n:
			var a := TAU * k / n + randf() * 0.4
			var v := Vector3(cos(a), 0.12, sin(a)) * randf_range(1.6, 2.8) * (0.6 + forca)
			_nuvem(pos + Vector3(cos(a), 0.1, sin(a)) * 0.25, v, randf_range(0.7, 1.1), 0.25, 0.9 + forca * 0.5, 3.2, -0.15, cor, _mat_nuvem)
	else:
		_nuvem(pos + Vector3(randf_range(-0.2, 0.2), 0.08, randf_range(-0.2, 0.2)), Vector3(randf_range(-0.4, 0.4), randf_range(0.3, 0.8), randf_range(-0.4, 0.4)),
			randf_range(0.6, 0.9), 0.22, 0.8 + forca * 0.4, 2.5, -0.2, cor, _mat_nuvem)

# ---------------------------------------------------------------- interno
func _nuvem(pos: Vector3, vel: Vector3, vida: float, t0: float, t1: float, arrasto: float, g: float, cor: Color, mat: Material) -> void:
	var i := _prox_nuv
	_prox_nuv = (_prox_nuv + 1) % N_NUVENS
	var m := _nuv[i]
	if m.material_override != mat:
		m.material_override = mat
	m.set_instance_shader_parameter("cor", cor)
	m.set_instance_shader_parameter("semente", randf() * 50.0)
	m.set_instance_shader_parameter("fade", 1.0)
	_nuv_pos[i] = pos
	_nuv_vel[i] = vel
	_nuv_vida[i] = vida
	_nuv_max[i] = vida
	_nuv_t0[i] = t0
	_nuv_t1[i] = t1
	_nuv_arr[i] = arrasto
	_nuv_g[i] = g
	m.global_position = pos
	m.scale = Vector3.ONE * t0
	m.visible = true

func _capsula(pos: Vector3, lado: Vector3, tipo: int, chao_y: float) -> void:
	var i := _prox_cap
	_prox_cap = (_prox_cap + 1) % N_CAPSULAS
	var m := _cap[i]
	var esc := 1.0
	if tipo == WeaponData.Kind.SNIPER:
		esc = 1.6
	elif tipo == WeaponData.Kind.SHOTGUN:
		esc = 2.0
	elif tipo == WeaponData.Kind.PISTOL or tipo == WeaponData.Kind.SMG:
		esc = 0.8
	m.scale = Vector3(1.0, 1.0, 1.0) * esc * 1.3     # um pouco maior que o real p/ ler em 3ª pessoa
	m.global_position = pos
	m.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	_cap_vel[i] = lado * randf_range(2.2, 3.4) + Vector3(0, randf_range(1.8, 2.8), 0) + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	_cap_giro[i] = Vector3(randf_range(-25, 25), randf_range(-25, 25), randf_range(-25, 25))
	_cap_chao[i] = chao_y + 0.01
	_cap_vida[i] = 2.2
	m.visible = true

func _posicionar_tracante(i: int) -> void:
	var t := clampf(_tra_t[i] / _tra_dur[i], 0.0, 1.0)
	var de := _tra_de[i]
	var ate := _tra_ate[i]
	var d := (ate - de).normalized()
	var cabeca := de.lerp(ate, t)
	var comp := minf(_tra_comp[i], de.distance_to(cabeca) + 0.3)
	var centro := cabeca - d * comp * 0.5
	var x := d.cross(Vector3.UP)
	if x.length_squared() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := x.cross(d).normalized()
	# eixo Z = direção do voo (cabeça em UV.y = 1)
	_tra[i].global_transform = Transform3D(Basis(x, y, d * comp), centro)

func _process(delta: float) -> void:
	for i in N_FOGOS:
		if _fogo_vida[i] > 0.0:
			_fogo_vida[i] -= delta
			if _fogo_vida[i] <= 0.0:
				_fogo_p[i].visible = false
				_fogo_e[i].visible = false
	for i in N_TRACANTES:
		if _tra_t[i] >= 0.0:
			_tra_t[i] += delta
			var fim := _tra_dur[i] + 0.04
			if _tra_t[i] >= fim:
				_tra_t[i] = -1.0
				_tra[i].visible = false
			else:
				_posicionar_tracante(i)
				if _tra_t[i] > _tra_dur[i]:
					_tra[i].set_instance_shader_parameter("fade", 1.0 - (_tra_t[i] - _tra_dur[i]) / 0.04)
	for i in N_NUVENS:
		if _nuv_vida[i] > 0.0:
			_nuv_vida[i] -= delta
			var m := _nuv[i]
			if _nuv_vida[i] <= 0.0:
				m.visible = false
				continue
			var v := _nuv_vel[i]
			v *= exp(-_nuv_arr[i] * delta)
			v.y -= _nuv_g[i] * delta
			_nuv_vel[i] = v
			_nuv_pos[i] += v * delta
			var u := 1.0 - _nuv_vida[i] / _nuv_max[i]
			m.global_position = _nuv_pos[i]
			m.scale = Vector3.ONE * lerpf(_nuv_t0[i], _nuv_t1[i], 1.0 - (1.0 - u) * (1.0 - u))
			m.set_instance_shader_parameter("fade", (1.0 - u) * minf(u * 8.0, 1.0) if m.material_override == _mat_nuvem else 1.0 - u * u)
	for i in N_CAPSULAS:
		if _cap_vida[i] > 0.0:
			_cap_vida[i] -= delta
			var m := _cap[i]
			if _cap_vida[i] <= 0.0:
				m.visible = false
				continue
			if _cap_vel[i] != Vector3.ZERO:
				_cap_vel[i].y -= 14.0 * delta
				var p := m.global_position + _cap_vel[i] * delta
				if p.y <= _cap_chao[i]:
					p.y = _cap_chao[i]
					if _cap_vida[i] > 1.6:
						# primeiro toque no chão: "tlim" do latão (só bem perto da câmera)
						var cam := get_viewport().get_camera_3d()
						if cam and cam.global_position.distance_squared_to(p) < 14.0 * 14.0:
							Sfx.play_at("capsula", p, -12.0)
						_cap_vida[i] = 1.6
					if absf(_cap_vel[i].y) > 1.2:
						# quica perdendo energia
						_cap_vel[i] = Vector3(_cap_vel[i].x * 0.45, -_cap_vel[i].y * 0.35, _cap_vel[i].z * 0.45)
						_cap_giro[i] *= 0.5
					else:
						_cap_vel[i] = Vector3.ZERO
						m.rotation = Vector3(PI * 0.5, m.rotation.y, 0)   # deitada no chão
				m.global_position = p
				if _cap_vel[i] != Vector3.ZERO:
					m.rotation += _cap_giro[i] * delta
			if _cap_vida[i] < 0.3:
				m.scale = m.scale * (1.0 - delta * 3.0)
