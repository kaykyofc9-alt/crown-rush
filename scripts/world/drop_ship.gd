class_name DropShip
extends Node3D
## Bondinho-balão que cruza a ilha. Os personagens saltam dele.

signal finished

var start_point := Vector3.ZERO
var end_point := Vector3.ZERO
var speed := 32.0
var progress := 0.0       # 0..1
var running := false
var _length := 1.0

func setup(from: Vector3, to: Vector3, p_speed: float) -> void:
	start_point = from
	end_point = to
	speed = p_speed
	_length = from.distance_to(to)
	global_position = from
	look_at(to, Vector3.UP)
	_build()
	running = true

## Veículo original: bondinho japonês (vermelho e creme, janelas, faróis, lanternas)
## pendurado num balão de gomos listrados, com maçarico, cordas e duas hélices laterais.
## Tudo numa malha com cores por vértice (+ uma de brilho), feita uma vez e reaproveitada.
static var _malha: ArrayMesh
var _helices: Array[Node3D] = []
var _chama: MeshInstance3D

func _build() -> void:
	if _malha == null:
		_malha = _montar()
	var mi := MeshInstance3D.new()
	mi.mesh = _malha
	var corpo := StandardMaterial3D.new()
	corpo.vertex_color_use_as_albedo = true
	corpo.vertex_color_is_srgb = true
	corpo.roughness = 0.6
	corpo.metallic = 0.15
	corpo.rim_enabled = true
	corpo.rim = 0.12
	mi.set_surface_override_material(0, corpo)
	var luz := StandardMaterial3D.new()
	luz.vertex_color_use_as_albedo = true
	luz.vertex_color_is_srgb = true
	luz.emission_enabled = true
	luz.emission = Color(1.0, 0.8, 0.45)
	luz.emission_energy_multiplier = 1.6
	mi.set_surface_override_material(1, luz)
	add_child(mi)
	# hélices (giram) nas laterais
	for x in [-3.6, 3.6]:
		var h := Node3D.new()
		h.position = Vector3(x, -1.0, -5.6)
		add_child(h)
		for k in 3:
			var p := BoxMesh.new()
			p.size = Vector3(0.28, 1.5, 0.06)
			var braco := Node3D.new()
			braco.rotation.z = TAU * k / 3.0
			h.add_child(braco)
			var lamina := MeshInstance3D.new()
			lamina.mesh = p
			lamina.material_override = Toon.mat(Color(0.2, 0.2, 0.22))
			lamina.position = Vector3(0, 0.75, 0)
			braco.add_child(lamina)
		_helices.append(h)
	# chama do maçarico (pulsa)
	var fm := SphereMesh.new()
	fm.radius = 0.5
	fm.height = 1.6
	_chama = MeshInstance3D.new()
	_chama.mesh = fm
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(1.0, 0.62, 0.2)
	_chama.material_override = cm
	_chama.position = Vector3(0, 6.2, 0)
	add_child(_chama)

static func _montar() -> ArrayMesh:
	var k := WeaponModels.Kit.new()
	var vermelho := Color(0.72, 0.1, 0.1)
	var creme := Color(0.95, 0.9, 0.78)
	var escuro := Color(0.14, 0.14, 0.16)
	var vidro := Color(0.25, 0.4, 0.5)
	var dourado := Color(0.85, 0.66, 0.25)
	var madeira := Color(0.42, 0.27, 0.15)
	# --- cabine do bondinho (comprimento ao longo de Z; frente = -Z, sentido do voo)
	var L := 10.0
	k.caixa(Vector3(0, -2.6, 0), Vector3(4.0, 1.4, L), vermelho, Basis(), false, 0.06)          # saia inferior
	k.caixa(Vector3(0, -1.85, 0), Vector3(4.06, 0.12, L + 0.06), dourado, Basis(), false, 0.0)  # friso
	k.caixa(Vector3(0, -0.85, 0), Vector3(4.0, 1.9, L), creme, Basis(), false, 0.05)            # faixa das janelas
	k.caixa(Vector3(0, 0.2, 0), Vector3(4.06, 0.22, L + 0.06), vermelho, Basis(), false, 0.0)
	# janelas laterais (com montantes)
	for lado in [-1.0, 1.0]:
		for i in 6:
			var z := -3.9 + i * 1.56
			k.caixa(Vector3(lado * 2.01, -0.8, z), Vector3(0.04, 1.15, 1.2), vidro, Basis(), false, 0.0)
			k.caixa(Vector3(lado * 2.03, -0.8, z + 0.78), Vector3(0.05, 1.3, 0.12), escuro, Basis(), false, 0.0)
		# porta aberta no meio (de onde se salta) e degrau
		k.caixa(Vector3(lado * 2.02, -1.6, 0.0), Vector3(0.05, 2.2, 1.3), escuro, Basis(), false, 0.0)
		k.caixa(Vector3(lado * 2.25, -3.2, 0.0), Vector3(0.45, 0.1, 1.4), dourado, Basis(), false, 0.0)
		# letreiro lateral
		k.caixa(Vector3(lado * 2.03, -2.6, 0.0), Vector3(0.04, 0.5, 4.0), creme, Basis(), false, 0.0)
		k.caixa(Vector3(lado * 2.05, -2.6, 0.0), Vector3(0.03, 0.3, 3.6), dourado, Basis(), false, 0.0)
	# teto arredondado
	k.cil(Vector3(0, 0.3, -L * 0.5), L, 2.05, creme.darkened(0.08), 16, -1.0, false, Basis(Vector3.RIGHT, 0.0).scaled(Vector3(1, 0.32, 1)))
	k.caixa(Vector3(0, 0.95, 0), Vector3(1.6, 0.3, L * 0.8), escuro, Basis(), false, 0.1)       # claraboia / suporte
	# frente e traseira: para-brisa, faróis, letreiro luminoso, para-choque
	for sz in [-1.0, 1.0]:
		var zf: float = sz * (L * 0.5 + 0.02)
		k.caixa(Vector3(0, -0.75, zf), Vector3(3.4, 1.2, 0.05), vidro, Basis(), false, 0.0)
		k.caixa(Vector3(0, -0.12, zf), Vector3(2.4, 0.4, 0.06), Color(1, 0.85, 0.5), Basis(), true, 0.0)
		for x in [-1.4, 1.4]:
			k.cil(Vector3(x, -2.3, zf - sz * 0.05), 0.15, 0.24, Color(1, 0.95, 0.8), 12, -1.0, true, Basis(Vector3.UP, 0.0 if sz > 0 else PI))
		k.caixa(Vector3(0, -3.2, zf + sz * 0.15), Vector3(3.8, 0.3, 0.3), escuro, Basis(), false, 0.1)
	# lanternas de papel penduradas nos cantos
	for x in [-2.2, 2.2]:
		for z in [-4.6, 4.6]:
			k.caixa(Vector3(x, 0.0, z), Vector3(0.04, 0.5, 0.04), escuro, Basis(), false, 0.0)
			k.cil(Vector3(x, -0.6, z - 0.22), 0.44, 0.22, Color(1, 0.45, 0.25), 10, -1.0, true)
	# --- armação do maçarico e cordas até o balão
	k.caixa(Vector3(0, 5.1, 0), Vector3(2.6, 0.2, 2.6), escuro, Basis(), false, 0.1)
	k.cil(Vector3(0, 5.3, -0.4), 0.8, 0.45, Color(0.55, 0.56, 0.58), 12)
	var cantos := [Vector3(-1.9, 0.9, -4.6), Vector3(1.9, 0.9, -4.6), Vector3(-1.9, 0.9, 4.6), Vector3(1.9, 0.9, 4.6)]
	var anel := [Vector3(-1.2, 5.1, -1.2), Vector3(1.2, 5.1, -1.2), Vector3(-1.2, 5.1, 1.2), Vector3(1.2, 5.1, 1.2)]
	for i in 4:
		var a: Vector3 = cantos[i]
		var b: Vector3 = anel[i]
		var d := b - a
		k.caixa((a + b) * 0.5, Vector3(0.07, d.length(), 0.07), madeira, _alinhar(d), false, 0.0)
		var topo := Vector3(b.x * 2.6, 7.3, b.z * 2.6)
		var d2 := topo - b
		k.caixa((b + topo) * 0.5, Vector3(0.06, d2.length(), 0.06), madeira, _alinhar(d2), false, 0.0)
	# braços das hélices
	for x in [-1.0, 1.0]:
		k.caixa(Vector3(x * 2.8, -1.0, -5.0), Vector3(1.6, 0.2, 0.2), escuro, Basis(), false, 0.1)
		k.cil(Vector3(x * 3.6, -1.0, -5.5), 0.5, 0.35, escuro, 12, 0.2)
	# --- balão: gomos alternados vermelho/creme com faixa dourada
	var gomos := 24
	var perfil := []   # [altura, raio]
	for j in 15:
		var t := float(j) / 14.0
		var ang := lerpf(-0.55 * PI, 0.5 * PI, t)
		var r := 7.6 * cos(ang) * (1.0 - 0.25 * smoothstep(0.0, -0.55 * PI, ang))
		var y := 15.2 + sin(ang) * 8.2
		perfil.append([y, maxf(r, 0.05)])
	perfil[0] = [7.4, 2.6]
	for g in gomos:
		var a0 := TAU * g / gomos
		var a1 := TAU * (g + 1) / gomos
		for j in perfil.size() - 1:
			var y0: float = perfil[j][0]
			var r0: float = perfil[j][1]
			var y1: float = perfil[j + 1][0]
			var r1: float = perfil[j + 1][1]
			var cor := vermelho if g % 2 == 0 else creme
			if j == 7 or j == 8:
				cor = dourado if g % 2 == 0 else vermelho
			var p := [Vector3(cos(a0) * r0, y0, sin(a0) * r0), Vector3(cos(a1) * r0, y0, sin(a1) * r0),
				Vector3(cos(a1) * r1, y1, sin(a1) * r1), Vector3(cos(a0) * r1, y1, sin(a0) * r1)]
			var c0 := Vector3(0, 15.2, 0)
			var ns := [(p[0] - c0).normalized(), (p[1] - c0).normalized(), (p[2] - c0).normalized(), (p[3] - c0).normalized()]
			k._quad_n(k.corpo, Vector3.ZERO, Basis(), p, ns, cor)
	# saia (boca do balão)
	k.cil(Vector3(0, 7.1, 0), 0.5, 2.7, dourado, 24, 2.6, false, Basis(Vector3.RIGHT, -PI * 0.5))
	return k.malha()

static func _alinhar(d: Vector3) -> Basis:
	var y := d.normalized()
	var x := y.cross(Vector3.BACK).normalized() if absf(y.dot(Vector3.BACK)) < 0.95 else y.cross(Vector3.RIGHT).normalized()
	return Basis(x, y, x.cross(y))

func drop_position() -> Vector3:
	return global_position + Vector3(0, -4.5, 0)

func _process(delta: float) -> void:
	for h in _helices:
		h.rotation.z += delta * 18.0
	if _chama:
		_chama.scale = Vector3.ONE * (0.8 + 0.25 * sin(Time.get_ticks_msec() * 0.02))
	if not running:
		return
	progress = minf(progress + speed * delta / _length, 1.0)
	global_position = start_point.lerp(end_point, progress)
	if progress >= 1.0:
		running = false
		finished.emit()
		var tw := create_tween()
		tw.tween_property(self, "global_position", end_point + (end_point - start_point).normalized() * 250.0, 8.0)
		tw.tween_callback(queue_free)
