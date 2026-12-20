class_name CharacterVisual
extends Node3D
## Personagem provisório feito de primitivas (estilo cartoon), com animação
## procedural. O controlador (Actor) só chama update_pose(): trocar este nó
## por um modelo .glb com AnimationTree não exige mexer na movimentação.

const SKIN := Color(1.0, 0.82, 0.66)

var hoodie := Color(1.0, 0.54, 0.17)   # laranja da Kora
var pants := Color(0.2, 0.42, 0.95)
var boots := Color(0.97, 0.97, 1.0)

var _root: Node3D        # gira para deitar / queda livre
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _weapon_holder: Node3D
var _weapon_model: Node3D
var _crown: Node3D
var _canopy: Node3D
var _phase := 0.0
var _land_squash := 0.0
var _recoil := 0.0
var _lie := 0.0
var _current_weapon_id := ""

var skin := SKIN
var estilo := ""

## estilo "ghost": o personagem do jogador (cabelo cacheado escuro, jaqueta roxa de gola
## alta, calça cargo roxa com bolsos e coturnos pretos). Vazio = visual padrão dos bots.
func build(hoodie_color: Color, pants_color := Color(0.2, 0.42, 0.95), p_estilo := "") -> void:
	hoodie = hoodie_color
	pants = pants_color
	estilo = p_estilo
	if estilo == "ghost":
		hoodie = Color(0.25, 0.12, 0.36)
		pants = Color(0.33, 0.2, 0.46)
		boots = Color(0.08, 0.08, 0.09)
		skin = Color(0.62, 0.42, 0.3)
	_root = Node3D.new()
	add_child(_root)
	_hips = Node3D.new()
	_hips.position = Vector3(0, 0.78, 0)
	_root.add_child(_hips)

	# Pernas curtas (cartoon), pivô no quadril.
	_leg_l = _limb(_hips, Vector3(-0.13, 0, 0), 0.13, 0.62, pants)
	_leg_r = _limb(_hips, Vector3(0.13, 0, 0), 0.13, 0.62, pants)
	for leg in [_leg_l, _leg_r]:
		var b := BoxMesh.new()
		b.size = Vector3(0.2, 0.14, 0.3)
		Toon.mesh_instance(b, Toon.mat(boots), leg, Vector3(0, -0.66, 0.05))

	# Tronco (moletom) e mochila.
	_torso = Node3D.new()
	_hips.add_child(_torso)
	var t := CapsuleMesh.new()
	t.radius = 0.27
	t.height = 0.78
	Toon.mesh_instance(t, Toon.mat(hoodie), _torso, Vector3(0, 0.3, 0))
	if estilo != "ghost":
		var bag := BoxMesh.new()
		bag.size = Vector3(0.36, 0.4, 0.18)
		Toon.mesh_instance(bag, Toon.mat(hoodie.darkened(0.35)), _torso, Vector3(0, 0.35, -0.28))

	# Cabeça grande (×1,3) com capuz.
	_head = Node3D.new()
	_head.position = Vector3(0, 0.82, 0)
	_torso.add_child(_head)
	var hs := SphereMesh.new()
	hs.radius = 0.25
	hs.height = 0.5
	Toon.mesh_instance(hs, Toon.mat(skin), _head, Vector3(0, 0.05, 0))
	if estilo == "ghost":
		_ghost_detalhes()
	else:
		var hood := SphereMesh.new()
		hood.radius = 0.28
		hood.height = 0.5
		Toon.mesh_instance(hood, Toon.mat(hoodie), _head, Vector3(0, 0.1, -0.06))
	var eye := SphereMesh.new()
	eye.radius = 0.04
	eye.height = 0.08
	for x in [-0.09, 0.09]:
		Toon.mesh_instance(eye, Toon.mat(Color(0.08, 0.08, 0.12), 0.0, false), _head, Vector3(x, 0.08, 0.22))

	# Braços com mãos grandes, pivô no ombro.
	_arm_l = _limb(_torso, Vector3(-0.36, 0.58, 0), 0.09, 0.5, hoodie)
	_arm_r = _limb(_torso, Vector3(0.36, 0.58, 0), 0.09, 0.5, hoodie)
	var hand := SphereMesh.new()
	hand.radius = 0.11
	hand.height = 0.22
	for arm in [_arm_l, _arm_r]:
		Toon.mesh_instance(hand, Toon.mat(skin), arm, Vector3(0, -0.55, 0))
	_weapon_holder = Node3D.new()
	_weapon_holder.position = Vector3(0, -0.55, 0.05)
	# +Z da arma passa a apontar ao longo do braço (que aponta para -Y local).
	_weapon_holder.rotation.x = PI * 0.5
	_arm_r.add_child(_weapon_holder)

	# Coroa (líder de abates / vencedor) e paraquedas, escondidos.
	_crown = _make_crown()
	_crown.position = Vector3(0, 0.38, 0)
	_crown.visible = false
	_head.add_child(_crown)
	_canopy = _make_canopy()
	_canopy.visible = false
	_root.add_child(_canopy)

## Detalhes do Ghost: cabelo de cachos (esferas), gola alta, zíper, bolsos da cargo, coturnos.
func _ghost_detalhes() -> void:
	var cabelo := Toon.mat(Color(0.07, 0.05, 0.05))
	var cacho := SphereMesh.new()
	cacho.radius = 0.085
	cacho.height = 0.17
	cacho.radial_segments = 8
	cacho.rings = 4
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# calota de cachos no topo, laterais e nuca (a testa fica livre)
	for i in 46:
		var a := rng.randf() * TAU
		var e := rng.randf_range(0.05, 1.0)
		var dirv := Vector3(sin(a) * sqrt(1.0 - e * e), e, cos(a) * sqrt(1.0 - e * e))
		if dirv.z > 0.45 and dirv.y < 0.55:
			continue
		var m := Toon.mesh_instance(cacho, cabelo, _head, Vector3(0, 0.06, -0.01) + dirv * 0.255)
		m.scale = Vector3.ONE * rng.randf_range(0.8, 1.25)
	var topete := SphereMesh.new()
	topete.radius = 0.2
	topete.height = 0.24
	Toon.mesh_instance(topete, cabelo, _head, Vector3(0, 0.25, -0.02))
	# gola alta da jaqueta + zíper
	var gola := CylinderMesh.new()
	gola.top_radius = 0.15
	gola.bottom_radius = 0.2
	gola.height = 0.16
	Toon.mesh_instance(gola, Toon.mat(hoodie.darkened(0.15)), _torso, Vector3(0, 0.72, 0))
	var ziper := BoxMesh.new()
	ziper.size = Vector3(0.025, 0.62, 0.02)
	Toon.mesh_instance(ziper, Toon.mat(Color(0.75, 0.75, 0.8), 0.6), _torso, Vector3(0, 0.33, 0.27))
	var barra := CylinderMesh.new()
	barra.top_radius = 0.28
	barra.bottom_radius = 0.29
	barra.height = 0.08
	Toon.mesh_instance(barra, Toon.mat(hoodie.darkened(0.25)), _torso, Vector3(0, -0.04, 0))
	# bolsos laterais da calça cargo e coturnos de cano alto
	var bolso := BoxMesh.new()
	bolso.size = Vector3(0.06, 0.17, 0.17)
	var cano := CylinderMesh.new()
	cano.top_radius = 0.12
	cano.bottom_radius = 0.12
	cano.height = 0.2
	for leg in [_leg_l, _leg_r]:
		var lado := -1.0 if leg == _leg_l else 1.0
		Toon.mesh_instance(bolso, Toon.mat(pants.darkened(0.12)), leg, Vector3(lado * 0.13, -0.34, 0.0))
		Toon.mesh_instance(cano, Toon.mat(boots), leg, Vector3(0, -0.56, 0))

func _limb(parent: Node3D, pos: Vector3, radius: float, length: float, color: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = length
	Toon.mesh_instance(c, Toon.mat(color), pivot, Vector3(0, -length * 0.5, 0))
	return pivot

func _make_crown() -> Node3D:
	var n := Node3D.new()
	var gold := Toon.mat(Color(1.0, 0.79, 0.24), 0.6)
	var band := CylinderMesh.new()
	band.top_radius = 0.17
	band.bottom_radius = 0.17
	band.height = 0.1
	Toon.mesh_instance(band, gold, n)
	var spike := PrismMesh.new()
	spike.size = Vector3(0.1, 0.16, 0.05)
	for i in 5:
		var a := TAU * i / 5.0
		var m := Toon.mesh_instance(spike, gold, n, Vector3(sin(a) * 0.16, 0.12, cos(a) * 0.16))
		m.rotation.y = a
	return n

func _make_canopy() -> Node3D:
	var n := Node3D.new()
	var dome := SphereMesh.new()
	dome.radius = 2.2
	dome.height = 1.6
	dome.is_hemisphere = true
	var mi := Toon.mesh_instance(dome, Toon.mat(hoodie.lerp(Color.WHITE, 0.25)), n, Vector3(0, 3.4, 0))
	mi.scale = Vector3(1, 0.6, 0.8)
	var line := CylinderMesh.new()
	line.top_radius = 0.015
	line.bottom_radius = 0.015
	line.height = 2.6
	for x in [-1.3, 1.3]:
		var l := Toon.mesh_instance(line, Toon.mat(Color(0.95, 0.95, 0.95), 0.0, false), n, Vector3(x * 0.5, 2.3, 0))
		l.rotation.z = -x * 0.22
	return n

func set_weapon(data: WeaponData) -> void:
	var id := data.id if data != null else ""
	if id == _current_weapon_id:
		return
	_current_weapon_id = id
	if _weapon_model:
		_weapon_model.queue_free()
		_weapon_model = null
	if data == null:
		return
	_weapon_model = WeaponModels.build(data)
	_weapon_holder.add_child(_weapon_model)

func set_crown(on: bool) -> void:
	if _crown:
		_crown.visible = on

func muzzle_position() -> Vector3:
	if _weapon_model and _weapon_model.has_node("Muzzle"):
		return _weapon_model.get_node("Muzzle").global_position
	return _weapon_holder.global_position

func kick() -> void:
	_recoil = 1.0

func land() -> void:
	_land_squash = 1.0

## Pose procedural. state/stance usam os enums do Actor.
func update_pose(delta: float, speed: float, on_floor: bool, state: int, stance: int, pitch: float, aiming: bool, has_gun: bool, alive: bool) -> void:
	if _root == null:
		return
	_recoil = move_toward(_recoil, 0.0, delta * 8.0)
	_land_squash = move_toward(_land_squash, 0.0, delta * 5.0)
	var moving := clampf(speed / 6.0, 0.0, 1.0)
	_phase += delta * (4.0 + speed * 1.6) * (1.0 if speed > 0.2 else 0.0)
	var swing := sin(_phase) * 0.9 * moving
	var target_lie := 0.0
	var hips_y := 0.78
	var leg_l := swing
	var leg_r := -swing
	var arm_l := -swing * 0.6
	var arm_r := swing * 0.6
	var arms_side := 0.12
	_canopy.visible = false

	if not alive:
		target_lie = 1.0
		leg_l = 0.1
		leg_r = -0.1
		arm_l = -2.6
		arm_r = -2.6
	elif state == Actor.State.SKYDIVE:
		target_lie = 0.85
		leg_l = 0.35 + sin(_phase * 0.5) * 0.1
		leg_r = 0.35
		arm_l = -1.4
		arm_r = -1.4
		arms_side = 1.0
		_phase += delta * 3.0
	elif state == Actor.State.PARACHUTE:
		_canopy.visible = true
		arm_l = -2.8
		arm_r = -2.8
		arms_side = 0.35
		leg_l = 0.25
		leg_r = -0.1
	else:
		if stance == Actor.Stance.CROUCH:
			hips_y = 0.5
			leg_l = -1.1 + swing * 0.5
			leg_r = -1.1 - swing * 0.5
		elif stance == Actor.Stance.PRONE:
			target_lie = 1.0
			leg_l = swing * 0.3
			leg_r = -swing * 0.3
		if not on_floor:
			leg_l = -0.6
			leg_r = 0.3
		if has_gun:
			# Pose de mira: braços apontam para onde a câmera olha.
			var aim_x := -1.45 - pitch * 0.9 + _recoil * 0.25
			arm_r = aim_x
			arm_l = aim_x + 0.15
			arms_side = -0.35

	_lie = lerpf(_lie, target_lie, clampf(delta * 8.0, 0.0, 1.0))
	_root.rotation.x = _lie * PI * 0.5
	_root.position.y = _lie * 0.3
	_hips.position.y = lerpf(_hips.position.y, hips_y, clampf(delta * 12.0, 0.0, 1.0)) - _land_squash * 0.08
	_hips.position.y += absf(sin(_phase)) * 0.04 * moving
	var k := clampf(delta * 14.0, 0.0, 1.0)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, leg_l, k)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, leg_r, k)
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, arm_l, k)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_r, k)
	_arm_l.rotation.z = lerpf(_arm_l.rotation.z, -arms_side, k)
	_arm_r.rotation.z = lerpf(_arm_r.rotation.z, arms_side if not has_gun else 0.1, k)
	_torso.rotation.x = lerpf(_torso.rotation.x, (0.12 * moving if has_gun else 0.06 * moving) - _recoil * 0.05, k)
	_head.rotation.x = lerpf(_head.rotation.x, -pitch * 0.5 * (1.0 - _lie), k)
