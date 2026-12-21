class_name PontoFraco
extends Node3D
## Ponto fraco da picareta (estilo coleta): no 1º golpe num objeto destrutível aparece um
## marcador redondo na superfície, perto de onde bateu. Acertar dentro de
## DestruicaoDados.RAIO_PONTO_FRACO dele dá dano dobrado e o marcador pula para outro lugar
## da mesma face. Só o jogador vê/usa (os bots batem normal).

var _alvo_id := 0
var _forma := -1
var _ativo := false
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _anel: MeshInstance3D

func _ready() -> void:
	top_level = true
	visible = false
	_rng.randomize()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.35, 0.85, 1.0)
	mat.no_depth_test = false   # não aparece por cima do personagem
	mat.render_priority = 2
	var toro := TorusMesh.new()
	toro.inner_radius = 0.11
	toro.outer_radius = 0.17
	toro.rings = 20
	toro.ring_segments = 6
	toro.material = mat
	_anel = MeshInstance3D.new()
	_anel.mesh = toro
	_anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_anel)
	var mat2 := mat.duplicate() as StandardMaterial3D
	mat2.albedo_color = Color(1, 1, 1)
	var disco := CylinderMesh.new()
	disco.top_radius = 0.06
	disco.bottom_radius = 0.06
	disco.height = 0.01
	disco.radial_segments = 12
	disco.material = mat2
	var mi := MeshInstance3D.new()
	mi.mesh = disco
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _process(delta: float) -> void:
	if not _ativo:
		return
	_t += delta
	if instance_from_id(_alvo_id) == null:
		esconder()
		return
	# pulsa (mais forte ao aparecer)
	var k := 1.0 + sin(_t * 7.0) * 0.1 + maxf(0.4 - _t, 0.0) * 1.5
	_anel.scale = Vector3.ONE * k

## Golpe do jogador num objeto destrutível. Devolve true se acertou o ponto fraco.
func golpe(collider: Object, forma: int, ponto: Vector3, normal: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var id := collider.get_instance_id() if collider != null else 0
	var mesmo := _ativo and id == _alvo_id and forma == _forma
	var critico := mesmo and ponto.distance_to(global_position) <= DestruicaoDados.RAIO_PONTO_FRACO
	if not mesmo or critico:
		_alvo_id = id
		_forma = forma
		_reposicionar(collider, ponto, normal, space)
	return critico

func esconder() -> void:
	_ativo = false
	visible = false

func ativo() -> bool:
	return _ativo

## Escolhe um ponto da mesma face, a 0,5–0,85 m do golpe, e confirma com um raio que ele
## está mesmo na superfície do objeto (não no ar nem em outro objeto).
func _reposicionar(collider: Object, ponto: Vector3, normal: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var n := normal.normalized() if normal.length() > 0.1 else Vector3.UP
	var lado := n.cross(Vector3.UP)
	if lado.length() < 0.1:
		lado = n.cross(Vector3.RIGHT)
	lado = lado.normalized()
	var cima := lado.cross(n).normalized()
	for tentativa in 10:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(DestruicaoDados.PONTO_FRACO_MIN, DestruicaoDados.PONTO_FRACO_MAX)
		# troncos/pilares são estreitos: espalha mais na vertical que na horizontal
		var cand := ponto + cima * sin(ang) * r + lado * cos(ang) * r * 0.6
		var q := PhysicsRayQueryParameters3D.create(cand + n * 0.6, cand - n * 0.6, 1)
		var h := space.intersect_ray(q)
		if h and h.collider == collider and (_forma < 0 or int(h.shape) == _forma) and (h.normal as Vector3).dot(n) > 0.5:
			_colocar(h.position, h.normal)
			return
	_colocar(ponto, n)

func _colocar(p: Vector3, n: Vector3) -> void:
	var y := n.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(x, y, x.cross(y)), p + y * 0.03)
	_ativo = true
	visible = true
	_t = 0.0
