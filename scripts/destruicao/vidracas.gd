class_name Vidracas
extends StaticBody3D
## Vidraças das janelas de um ladrilho do mapa (maps/yamato/vidros.dat). Cada painel tem
## colisão própria numa camada só dele (Actor.LAYER_VIDRO):
##  - bloqueia o corpo e as balas, mas não a visão dos bots (vidro é transparente: eles
##    enxergam e atiram, e o tiro quebra o vidro antes de seguir);
##  - quebra com tiro, golpe de picareta, granada, carro ou ao atravessar correndo.
## Visual: um MultiMesh por ladrilho (uma chamada de desenho); quebrar some com a instância.
const ESPESSURA := 0.06
const COR_CACOS := Color(0.72, 0.86, 0.95)

static var _formas := {}     # tamanho -> BoxShape3D compartilhada
static var _mat: Material
static var _quad: QuadMesh
## Efeitos da partida (cacos); a partida preenche ao começar.
static var efeitos: Node = null

var _n := 0
var _quebrado := PackedByteArray()
var _xf: Array[Transform3D] = []
var _donos := PackedInt32Array()
var _mm: MultiMesh

func montar(lista: PackedFloat32Array, alcance: float) -> void:
	collision_layer = Actor.LAYER_VIDRO
	collision_mask = 0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_n = lista.size() / 14
	_quebrado.resize(_n)
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
		var m := (load("res://scripts/yamato/kit/materiais_kit.gd").mat("vidro") as Material).duplicate()
		if m is BaseMaterial3D:
			(m as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat = m
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = _quad
	_mm.instance_count = _n
	for i in _n:
		var o := i * 14
		var b := Basis(Vector3(lista[o], lista[o + 1], lista[o + 2]), Vector3(lista[o + 3], lista[o + 4], lista[o + 5]),
			Vector3(lista[o + 6], lista[o + 7], lista[o + 8]))
		var c := Vector3(lista[o + 9], lista[o + 10], lista[o + 11])
		var tam := Vector2(lista[o + 12], lista[o + 13])
		var xf := Transform3D(b, c)
		_xf.append(xf)
		_mm.set_instance_transform(i, Transform3D(Basis(b.x * tam.x, b.y * tam.y, b.z), c))
		var chave := Vector3(tam.x, tam.y, ESPESSURA).snapped(Vector3.ONE * 0.02)
		if not _formas.has(chave):
			var bx := BoxShape3D.new()
			bx.size = chave
			_formas[chave] = bx
		var dono := create_shape_owner(self)
		_donos.append(dono)
		shape_owner_add_shape(dono, _formas[chave])
		shape_owner_set_transform(dono, xf)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = alcance
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mmi)

func quantos() -> int:
	return _n

func inteiro(i: int) -> bool:
	return i >= 0 and i < _n and _quebrado[i] == 0

func centro(i: int) -> Vector3:
	return _xf[i].origin

## Quebra o painel i (índice da forma atingida = índice do painel). dir: para onde os cacos voam.
func quebrar(i: int, ponto: Vector3, dir := Vector3.ZERO) -> bool:
	if not inteiro(i):
		return false
	_quebrado[i] = 1
	shape_owner_set_disabled(_donos[i], true)
	_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), _xf[i].origin))
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(ponto) < 90.0 * 90.0:
		var fx := efeitos
		if is_instance_valid(fx) and fx.has_method("estilhacos"):
			var c := _xf[i].origin
			var d := dir if dir.length_squared() > 0.01 else _xf[i].basis.z
			# cacos pelo painel inteiro, empurrados para o lado de quem quebrou
			for k in 3:
				var p := c + _xf[i].basis.x * randf_range(-0.4, 0.4) + _xf[i].basis.y * randf_range(-0.4, 0.4)
				fx.estilhacos(p + d.normalized() * 0.1, COR_CACOS, 6, 3.5, 0.07)
		Sfx.play_at("vidro_quebra", ponto, 0.0)
	return true

## Se o acerto (resultado de intersect_ray/shape) foi numa vidraça, quebra. Devolve true se era vidro.
static func tentar(hit: Dictionary, dir := Vector3.ZERO) -> bool:
	if hit.is_empty() or not (hit.get("collider") is Vidracas):
		return false
	(hit.collider as Vidracas).quebrar(int(hit.get("shape", 0)), hit.get("position", Vector3.ZERO), dir)
	return true

## Quebra todas as vidraças inteiras numa esfera (granada, carro).
static func quebrar_raio(mundo: World3D, c: Vector3, raio: float) -> void:
	var esf := SphereShape3D.new()
	esf.radius = raio
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = esf
	pq.transform = Transform3D(Basis(), c)
	pq.collision_mask = Actor.LAYER_VIDRO
	for r: Dictionary in mundo.direct_space_state.intersect_shape(pq, 16):
		if r.collider is Vidracas:
			var v := r.collider as Vidracas
			var i := int(r.shape)
			if v.inteiro(i):
				v.quebrar(i, v.centro(i), (v.centro(i) - c).normalized())
