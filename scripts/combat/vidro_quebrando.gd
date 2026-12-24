class_name VidroQuebrando
extends Node3D
## Vidraça estilhaçando: o painel é cortado em cacos que encaixam entre si (trincas em raio a
## partir do ponto do golpe), que caem, deitam no chão e somem; alguns ficam presos no caixilho.
## Leve: cada painel é UM MultiMesh (uma chamada de desenho, ~80 triângulos) reaproveitado de um
## pool e o movimento é feito no shader — na CPU só muda o tempo de cada painel ativo.
const PAINEIS := 5
const RAIOS := 12
const ANEIS := [0.13, 0.36, 0.66, 0.9, 1.0]
const CACOS := RAIOS * 9            # 1 triângulo no miolo + 2 por anel seguinte
const VIDA := 5.0

var _nos: Array[MultiMeshInstance3D] = []
var _t := PackedFloat32Array()
var _prox := 0
var _aquecer := 3

func _ready() -> void:
	var malha := _triangulo()
	var sh: Shader = load("res://scripts/combat/vidro_quebrando.gdshader")
	for i in PAINEIS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = malha
		mm.instance_count = CACOS
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("vida", VIDA)
		var no := MultiMeshInstance3D.new()
		no.multimesh = mm
		no.material_override = mat
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		no.top_level = true
		no.visible = false
		add_child(no)
		_nos.append(no)
		_t.append(-1.0)
	# desenha uma vez (tamanho zero) para o celular compilar o shader na carga e não no 1º tiro
	for k in CACOS:
		_nos[0].multimesh.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3.ZERO))
	_nos[0].custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	_nos[0].visible = true

func _triangulo() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0) / 3.0, Vector3(2, -1, 0) / 3.0, Vector3(-1, 2, 0) / 3.0])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

## xf: centro e orientação do painel; tam: largura × altura; ponto: onde bateu; dir: sentido do golpe.
func quebrar(xf: Transform3D, tam: Vector2, ponto: Vector3, dir: Vector3) -> void:
	var i := _prox
	_prox = (_prox + 1) % PAINEIS
	if i == 0:
		_aquecer = 0
	var no := _nos[i]
	var mm := no.multimesh
	var n := xf.basis.z.normalized()
	var empurra := dir.normalized() if dir.length_squared() > 0.01 else n
	var m := tam * 0.5
	var l := ponto - xf.origin
	var c := Vector2(clampf(l.dot(xf.basis.x), -m.x * 0.8, m.x * 0.8), clampf(l.dot(xf.basis.y), -m.y * 0.8, m.y * 0.8))
	# raios das trincas: os 4 cantos (para cobrir o painel todo) e os demais sorteados entre eles
	var ang: Array[float] = []
	for q: Vector2 in [Vector2(m.x, m.y), Vector2(-m.x, m.y), Vector2(-m.x, -m.y), Vector2(m.x, -m.y)]:
		ang.append(fposmod((q - c).angle(), TAU))
	ang.sort()
	var cantos := ang.duplicate()
	for k in 4:
		var de: float = cantos[k]
		var ate: float = cantos[(k + 1) % 4] + (TAU if k == 3 else 0.0)
		ang.append(lerpf(de, ate, randf_range(0.25, 0.42)))
		ang.append(lerpf(de, ate, randf_range(0.58, 0.78)))
	ang.sort()
	var pts: Array[PackedVector2Array] = []
	for a: float in ang:
		var d := Vector2.from_angle(a)
		var alc := INF
		if absf(d.x) > 0.0001:
			alc = minf(alc, ((m.x if d.x > 0.0 else -m.x) - c.x) / d.x)
		if absf(d.y) > 0.0001:
			alc = minf(alc, ((m.y if d.y > 0.0 else -m.y) - c.y) / d.y)
		var linha := PackedVector2Array()
		for r: float in ANEIS:
			var f := r if r == 1.0 else r * randf_range(0.8, 1.1)
			linha.append(c + d * alc * f)
		pts.append(linha)
	var k := 0
	for r in RAIOS:
		var a := pts[r]
		var b := pts[(r + 1) % RAIOS]
		_caco(mm, k, xf, c, a[0], b[0], c, empurra, 0)
		k += 1
		for j in range(1, ANEIS.size()):
			# diagonal alternada: os cacos não ficam todos iguais
			if (r + j) % 2 == 0:
				_caco(mm, k, xf, a[j - 1], a[j], b[j], c, empurra, j)
				_caco(mm, k + 1, xf, a[j - 1], b[j], b[j - 1], c, empurra, j)
			else:
				_caco(mm, k, xf, b[j - 1], a[j - 1], a[j], c, empurra, j)
				_caco(mm, k + 1, xf, b[j - 1], a[j], b[j], c, empurra, j)
			k += 2
	no.global_transform = Transform3D(Basis(), xf.origin)
	# chão do lado para onde os cacos caem
	var pe := xf.origin + Vector3(empurra.x, 0, empurra.z) * 0.6
	var h := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(pe, pe + Vector3.DOWN * 14.0, Actor.LAYER_WORLD))
	var chao: float = h.position.y if h else xf.origin.y - 14.0
	var mat := no.material_override as ShaderMaterial
	mat.set_shader_parameter("chao", chao)
	mat.set_shader_parameter("normal_painel", n)
	mat.set_shader_parameter("t", 0.0)
	var baixo := xf.origin.y - chao + 0.5
	no.custom_aabb = AABB(Vector3(-5, -baixo, -5), Vector3(10, baixo + 3.0, 10))
	_t[i] = 0.0
	no.visible = true

func _caco(mm: MultiMesh, k: int, xf: Transform3D, a: Vector2, b: Vector2, c: Vector2, golpe: Vector2, dir: Vector3, anel: int) -> void:
	var g := (a + b + c) / 3.0
	var bx := xf.basis.x
	var by := xf.basis.y
	var e1 := b - a
	var e2 := c - a
	mm.set_instance_transform(k, Transform3D(Basis(bx * e1.x + by * e1.y, bx * e2.x + by * e2.y, xf.basis.z), bx * g.x + by * g.y))
	var dist := g.distance_to(golpe)
	var fora := (g - golpe).normalized()
	# perto do golpe voa forte; longe quase só despenca
	var forca := 4.2 * exp(-dist * 1.7) + randf_range(0.25, 0.9)
	var v := dir * forca + (bx * fora.x + by * fora.y) * randf_range(0.1, 0.8) + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.5), randf_range(-0.3, 0.3))
	var atraso := 0.015 + dist * 0.07 + (randf_range(0.0, 0.16) if anel >= 2 else 0.0)
	if anel == ANEIS.size() - 1 and randf() < 0.55:
		atraso = -1.0      # ponta que fica presa no caixilho
	mm.set_instance_custom_data(k, Color(v.x, v.y, v.z, atraso))

func _process(delta: float) -> void:
	if _aquecer > 0:
		_aquecer -= 1
		if _aquecer == 0:
			_nos[0].visible = false
	for i in PAINEIS:
		if _t[i] < 0.0:
			continue
		_t[i] += delta
		if _t[i] >= VIDA:
			_t[i] = -1.0
			_nos[i].visible = false
		else:
			(_nos[i].material_override as ShaderMaterial).set_shader_parameter("t", _t[i])
