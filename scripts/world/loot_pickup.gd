class_name LootPickup
extends Node3D
## Item no chão. Não usa física: a coleta é por distância (mais barato).

enum Kind { WEAPON, AMMO, BANDAGE, MEDKIT, SHIELD, GRENADE, NUCLEO, DRONE }

const AMMO_COLORS := {1: Color(1, 0.9, 0.35), 2: Color(1, 0.6, 0.2), 3: Color(0.4, 0.8, 1), 4: Color(0.7, 0.4, 1)}
const AMMO_NAMES := {1: "Munição leve", 2: "Munição média", 3: "Cartuchos", 4: "Munição pesada"}

var kind: Kind = Kind.AMMO
var weapon: WeaponData
var ammo_type := 1
var amount := 1
var taken := false
var _spin: Node3D
var _t := 0.0

func setup_weapon(d: WeaponData) -> void:
	kind = Kind.WEAPON
	weapon = d
	_build()

func setup_item(k: Kind, p_amount: int, p_ammo := 1) -> void:
	kind = k
	amount = p_amount
	ammo_type = p_ammo
	_build()

func label() -> String:
	match kind:
		Kind.WEAPON:
			return weapon.display_name
		Kind.AMMO:
			return "%s ×%d" % [AMMO_NAMES.get(ammo_type, "Munição"), amount]
		Kind.BANDAGE:
			return "Bandagem ×%d" % amount
		Kind.MEDKIT:
			return "Kit médico"
		Kind.SHIELD:
			return "Energético ×%d" % amount if amount > 1 else "Energético"
		Kind.GRENADE:
			return "Granada ×%d" % amount if amount > 1 else "Granada"
		Kind.NUCLEO:
			return "Núcleo de Escudo"
		Kind.DRONE:
			return "Drone Crow Lift"
	return "Item"

func _build() -> void:
	set_process(false)
	_t = randf() * 10.0
	_spin = Node3D.new()
	add_child(_spin)
	# Disco de raridade no chão + feixe de luz vertical (o loot aparece de longe).
	# Malhas e materiais compartilhados por cor: criar ~900 itens fica barato.
	var rc := Color(0.75, 0.75, 0.8)
	if kind == Kind.NUCLEO:
		rc = Color(0.3, 0.8, 1.0)
	elif kind == Kind.DRONE:
		rc = Color(1.0, 0.75, 0.2)
	if kind == Kind.WEAPON:
		rc = [Color(0.8, 0.8, 0.85), Color(0.35, 0.9, 0.4), Color(0.3, 0.6, 1), Color(0.75, 0.35, 1), Color(1, 0.75, 0.2)][clampi(weapon.rarity, 0, 4)]
	_compartilhados()
	var raro := clampi(weapon.rarity, 0, 4) if kind == Kind.WEAPON else 0
	var ch := MeshInstance3D.new()
	ch.mesh = _disco
	ch.material_override = _mat_shader(_sh_chao, rc, 0.8 + raro * 0.15)
	ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ch.position.y = 0.04
	add_child(ch)
	var fi := MeshInstance3D.new()
	fi.mesh = _feixe
	fi.material_override = _mat_shader(_sh_feixe, rc, 0.75 + raro * 0.2)
	fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fi.scale = Vector3(1.0, 1.0 + raro * 0.3, 1.0)       # armas raras: feixe mais alto
	fi.position.y = 1.3 * fi.scale.y
	add_child(fi)
	match kind:
		Kind.WEAPON:
			var m := WeaponModels.build(weapon)
			m.position = Vector3(0, 0.45, -0.25)
			_spin.add_child(m)
		_:
			Toon.mesh_instance(malha_item(kind, ammo_type), material_item(), _spin)
	Toon.set_range(self, 110.0)

static var _disco: PlaneMesh
static var _feixe: CylinderMesh
static var _mats_feixe := {}
static var _sh_chao: Shader
static var _sh_feixe: Shader

static func _compartilhados() -> void:
	if _disco != null:
		return
	_sh_chao = load("res://shaders/loot_chao.gdshader")
	_sh_feixe = load("res://shaders/loot_feixe.gdshader")
	var pl := PlaneMesh.new()
	pl.size = Vector2(1.7, 1.7)
	_disco = pl
	_feixe = CylinderMesh.new()
	_feixe.top_radius = 0.07
	_feixe.bottom_radius = 0.2
	_feixe.height = 2.6
	_feixe.radial_segments = 10
	_feixe.rings = 1
	_feixe.cap_top = false
	_feixe.cap_bottom = false

## Um material por (shader, cor, força): compartilhado entre os ~900 itens.
static func _mat_shader(sh: Shader, rc: Color, forca: float) -> ShaderMaterial:
	var k := "%d|%s|%.2f" % [sh.get_instance_id(), rc.to_html(), forca]
	if not _mats_feixe.has(k):
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("cor", rc)
		m.set_shader_parameter("forca", forca)
		_mats_feixe[k] = m
	return _mats_feixe[k]

# ---------------------------------------------------------------- voo ao ser derrubado
## Loot de quem foi eliminado: sai do corpo num arco, quica e para no lugar final (o nó já
## está registrado na posição final; aqui só a animação). Dá para pegar depois que assenta.
var _voo_t := -1.0
var _voo_de := Vector3.ZERO
var _voo_para := Vector3.ZERO
var _voo_dur := 0.6
var _voo_alt := 1.4
var _voo_atraso := 0.0

func voar(origem: Vector3, atraso: float) -> void:
	_voo_para = global_position
	_voo_de = origem
	_voo_atraso = atraso
	_voo_t = 0.0
	var dist := Vector2(_voo_para.x - origem.x, _voo_para.z - origem.z).length()
	_voo_dur = 0.45 + dist * 0.09
	_voo_alt = 0.9 + dist * 0.35 + randf() * 0.4
	global_position = origem
	scale = Vector3.ONE * 0.4
	set_process(true)

func em_voo() -> bool:
	return _voo_t >= 0.0

func _process(delta: float) -> void:
	if _voo_t < 0.0:
		set_process(false)
		return
	if _voo_atraso > 0.0:
		_voo_atraso -= delta
		return
	_voo_t += delta
	var dur_quique := 0.28
	var k := clampf(_voo_t / _voo_dur, 0.0, 1.0)
	var p := _voo_de.lerp(_voo_para, k)
	p.y += _voo_alt * 4.0 * k * (1.0 - k)
	if k >= 1.0:
		# quique pequeno no chão
		var q := clampf((_voo_t - _voo_dur) / dur_quique, 0.0, 1.0)
		p = _voo_para + Vector3(0, 0.22 * 4.0 * q * (1.0 - q), 0)
		if q >= 1.0:
			global_position = _voo_para
			scale = Vector3.ONE
			_spin.rotation = Vector3(0, _spin.rotation.y, 0)
			_voo_t = -1.0
			set_process(false)
			return
	global_position = p
	scale = Vector3.ONE * lerpf(0.4, 1.0, minf(k * 2.0, 1.0))
	# gira tombando no ar
	_spin.rotation = Vector3(sin(_voo_t * 9.0) * 0.6 * (1.0 - k), _voo_t * 10.0, cos(_voo_t * 7.0) * 0.4 * (1.0 - k))

func animate(delta: float) -> void:
	if _voo_t >= 0.0:
		return
	_t += delta
	_spin.rotation.y = _t * 1.5
	_spin.position.y = sin(_t * 2.0) * 0.05


# ---------------------------------------------------------------- modelos dos itens
## Cada item é UMA malha (peças juntadas com cor por vértice): 1 draw call por item.
static var _malhas := {}
static var _mat_item: StandardMaterial3D

class _Junta:
	var st := SurfaceTool.new()
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	func add(m: PrimitiveMesh, cor: Color, xf: Transform3D) -> void:
		var a := m.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in idx:
			st.set_color(cor)
			st.set_normal((xf.basis * n[i]).normalized())
			st.add_vertex(xf * v[i])

static func material_item() -> StandardMaterial3D:
	if _mat_item == null:
		_mat_item = StandardMaterial3D.new()
		_mat_item.vertex_color_use_as_albedo = true
		_mat_item.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		_mat_item.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_mat_item.rim_enabled = true
		_mat_item.rim = 0.25
		_mat_item.rim_tint = 0.6
	return _mat_item

static func malha_item(k: Kind, tipo: int) -> ArrayMesh:
	if k == Kind.GRENADE:
		return Granada.malha()
	var chave := "%d|%d" % [k, tipo]
	if not _malhas.has(chave):
		var j := _Junta.new()
		match k:
			Kind.AMMO:
				_caixa_municao(j, tipo)
			Kind.BANDAGE:
				_bandagem(j)
			Kind.MEDKIT:
				_kit_medico(j)
			Kind.SHIELD:
				_energetico(j)
			Kind.NUCLEO:
				_nucleo(j)
			Kind.DRONE:
				_drone_item(j)
		_malhas[chave] = j.st.commit()
	return _malhas[chave]

static func _peca(pai: _Junta, malha: PrimitiveMesh, cor: Color, pos: Vector3, rot := Vector3.ZERO, brilho := 0.0) -> void:
	pai.add(malha, cor.lightened(brilho * 0.25), Transform3D(Basis.from_euler(rot), pos))

static func _bx(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

static func _cl(r: float, h: float, lados := 12, r2 := -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r if r2 < 0.0 else r2
	c.bottom_radius = r
	c.height = h
	c.radial_segments = lados
	c.rings = 1
	return c

## Caixa de munição militar (lata com tampa, alça e faixa da cor do calibre) com balas em cima.
static func _caixa_municao(pai: _Junta, tipo: int) -> void:
	var faixa: Color = AMMO_COLORS.get(tipo, Color.WHITE)
	var verde := Color(0.32, 0.38, 0.22)
	_peca(pai, _bx(0.42, 0.22, 0.22), verde, Vector3(0, 0.22, 0))
	_peca(pai, _bx(0.44, 0.05, 0.24), verde.darkened(0.25), Vector3(0, 0.355, 0))
	_peca(pai, _bx(0.43, 0.06, 0.225), faixa, Vector3(0, 0.2, 0), Vector3.ZERO, 0.3)
	_peca(pai, _bx(0.14, 0.03, 0.04), Color(0.15, 0.15, 0.16), Vector3(0, 0.395, 0))
	for lado in [-1.0, 1.0]:
		_peca(pai, _bx(0.04, 0.05, 0.05), Color(0.6, 0.6, 0.62), Vector3(0.17 * lado, 0.33, 0.12))
	# balas em pé (latão com ponta da cor do calibre; cartucho vermelho na escopeta)
	var n := 3 if tipo != 3 else 2
	for i in n:
		var x := -0.09 + i * 0.09
		if tipo == 3:
			_peca(pai, _cl(0.035, 0.12), Color(0.85, 0.15, 0.12), Vector3(x + 0.04, 0.44, 0))
			_peca(pai, _cl(0.037, 0.03), Color(0.85, 0.7, 0.3), Vector3(x + 0.04, 0.395, 0))
		else:
			var r := 0.018 if tipo == 1 else (0.024 if tipo == 2 else 0.032)
			_peca(pai, _cl(r, 0.1), Color(0.88, 0.7, 0.3), Vector3(x, 0.43, 0), Vector3.ZERO, 0.15)
			_peca(pai, _cl(r, 0.04, 12, 0.004), faixa, Vector3(x, 0.5, 0))

## Rolo de bandagem com fita.
static func _bandagem(pai: _Junta) -> void:
	_peca(pai, _cl(0.11, 0.16, 16), Color(0.97, 0.95, 0.9), Vector3(0, 0.3, 0), Vector3(0, 0, PI * 0.5))
	_peca(pai, _cl(0.112, 0.04, 16), Color(0.95, 0.3, 0.3), Vector3(0, 0.3, 0), Vector3(0, 0, PI * 0.5))
	_peca(pai, _cl(0.04, 0.165, 10), Color(0.75, 0.72, 0.68), Vector3(0, 0.3, 0), Vector3(0, 0, PI * 0.5))
	_peca(pai, _bx(0.12, 0.012, 0.09), Color(0.97, 0.95, 0.9), Vector3(0.0, 0.19, 0.1), Vector3(0.3, 0, 0))

## Maleta de kit médico: vermelha, cruz branca nas duas faces, alça e travas.
static func _kit_medico(pai: _Junta) -> void:
	var verm := Color(0.88, 0.16, 0.18)
	_peca(pai, _bx(0.46, 0.32, 0.18), verm, Vector3(0, 0.33, 0))
	_peca(pai, _bx(0.47, 0.04, 0.19), Color(0.92, 0.92, 0.94), Vector3(0, 0.33, 0))
	for z in [-1.0, 1.0]:
		_peca(pai, _bx(0.16, 0.05, 0.01), Color.WHITE, Vector3(0, 0.33, 0.092 * z), Vector3.ZERO, 0.4)
		_peca(pai, _bx(0.05, 0.16, 0.01), Color.WHITE, Vector3(0, 0.33, 0.092 * z), Vector3.ZERO, 0.4)
	_peca(pai, _bx(0.16, 0.03, 0.05), Color(0.18, 0.18, 0.2), Vector3(0, 0.52, 0))
	for x in [-0.07, 0.07]:
		_peca(pai, _bx(0.025, 0.06, 0.04), Color(0.18, 0.18, 0.2), Vector3(x, 0.49, 0))
		_peca(pai, _bx(0.04, 0.05, 0.03), Color(0.75, 0.75, 0.78), Vector3(x * 2.2, 0.47, 0.095))

## Lata de energético (azul com faixa amarela e raio), em pé.
static func _energetico(pai: _Junta) -> void:
	_peca(pai, _cl(0.07, 0.26, 16), Color(0.1, 0.62, 0.95), Vector3(0, 0.33, 0), Vector3.ZERO, 0.15)
	_peca(pai, _cl(0.072, 0.08, 16), Color(1.0, 0.82, 0.1), Vector3(0, 0.33, 0), Vector3.ZERO, 0.3)
	_peca(pai, _cl(0.06, 0.02, 16, 0.07), Color(0.82, 0.84, 0.86), Vector3(0, 0.47, 0))
	_peca(pai, _cl(0.07, 0.02, 16, 0.06), Color(0.82, 0.84, 0.86), Vector3(0, 0.19, 0))
	_peca(pai, _bx(0.03, 0.006, 0.045), Color(0.7, 0.72, 0.75), Vector3(0.01, 0.485, 0))
	_peca(pai, _bx(0.03, 0.09, 0.01), Color(0.1, 0.3, 0.6), Vector3(0.0, 0.33, 0.073), Vector3(0, 0, 0.5), 0.2)

## Núcleo de Escudo: esfera de energia azul presa num anel dourado com três placas
## (uma para cada escudo).
static func _nucleo(pai: _Junta) -> void:
	var esf := SphereMesh.new()
	esf.radius = 0.11
	esf.height = 0.22
	esf.radial_segments = 16
	esf.rings = 8
	_peca(pai, esf, Color(0.35, 0.85, 1.0), Vector3(0, 0.36, 0), Vector3.ZERO, 0.8)
	var anel := TorusMesh.new()
	anel.inner_radius = 0.13
	anel.outer_radius = 0.17
	anel.rings = 20
	anel.ring_segments = 8
	_peca(pai, anel, Color(1.0, 0.78, 0.2), Vector3(0, 0.36, 0), Vector3(PI * 0.5, 0, 0), 0.2)
	for k in 3:
		var a := TAU * k / 3.0
		_peca(pai, _bx(0.07, 0.1, 0.025), Color(0.16, 0.2, 0.3), Vector3(cos(a) * 0.17, 0.36 + sin(a) * 0.17, 0), Vector3(0, 0, a))
	_peca(pai, _cl(0.09, 0.05, 12, 0.12), Color(0.16, 0.2, 0.3), Vector3(0, 0.15, 0))

## Drone Crow Lift dobrado: corpo escuro, quatro braços com motores amarelos.
static func _drone_item(pai: _Junta) -> void:
	_peca(pai, _bx(0.26, 0.08, 0.26), Color(0.14, 0.15, 0.19), Vector3(0, 0.3, 0))
	_peca(pai, _cl(0.08, 0.05, 12, 0.11), Color(1.0, 0.78, 0.15), Vector3(0, 0.36, 0), Vector3.ZERO, 0.2)
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		var d := Vector3(cos(a), 0, sin(a))
		_peca(pai, _bx(0.04, 0.03, 0.2), Color(0.14, 0.15, 0.19), Vector3(0, 0.3, 0) + d * 0.17, Vector3(0, -a + PI * 0.5, 0))
		_peca(pai, _cl(0.04, 0.05, 10), Color(1.0, 0.78, 0.15), Vector3(0, 0.32, 0) + d * 0.27)
		_peca(pai, _bx(0.2, 0.008, 0.03), Color(0.85, 0.88, 0.95), Vector3(0, 0.355, 0) + d * 0.27, Vector3(0, a, 0))
	_peca(pai, _cl(0.03, 0.03, 8), Color(0.3, 0.85, 1.0), Vector3(0, 0.29, 0.13), Vector3(PI * 0.5, 0, 0), 0.8)
