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
var pente := -1              # balas no pente de uma arma largada (-1 = cheia)
## Quem jogou fora: não volta a pegar sozinho enquanto não se afastar do item.
var largado_por: Node3D = null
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
			return "Cápsula de escudo ×%d" % amount if amount > 1 else "Cápsula de escudo"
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
	if CenarioRede.sem_visual:
		return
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
			var m := WeaponModels.build(weapon, 0.6)
			m.position = Vector3(0, 0.45, -0.25)
			_spin.add_child(m)
		_:
			Toon.mesh_instance(malha_item(kind, ammo_type), material_item() if kind == Kind.GRENADE else material_realista(), _spin)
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

const ITENS := {Kind.BANDAGE: "bandagem", Kind.MEDKIT: "kit", Kind.SHIELD: "capsula", Kind.NUCLEO: "nucleo", Kind.DRONE: "drone_item"}

## Malhas prontas (tools/itens/gerar_itens.gd), com LODs: de longe caem para poucos triângulos.
static func malha_item(k: Kind, tipo: int) -> Mesh:
	if k == Kind.GRENADE:
		return Granada.malha()
	return malha_pronta("municao_%d" % clampi(tipo, 1, 4) if k == Kind.AMMO else str(ITENS[k]))

static func malha_pronta(nome: String) -> Mesh:
	if not _malhas.has(nome):
		_malhas[nome] = load("res://assets/itens/%s.res" % nome)
	return _malhas[nome]

static var _mat_real: ShaderMaterial
## Metal, vidro, borracha e etiquetas num material só (dados por vértice + atlas).
static func material_realista() -> ShaderMaterial:
	if _mat_real == null:
		_mat_real = ShaderMaterial.new()
		_mat_real.shader = load("res://shaders/item.gdshader")
		_mat_real.set_shader_parameter("atlas", load("res://assets/itens/atlas.png"))
	return _mat_real
