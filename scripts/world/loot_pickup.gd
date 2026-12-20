class_name LootPickup
extends Node3D
## Item no chão. Não usa física: a coleta é por distância (mais barato).

enum Kind { WEAPON, AMMO, BANDAGE, MEDKIT, SHIELD }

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
			return "Poção de escudo"
	return "Item"

func _build() -> void:
	_t = randf() * 10.0
	_spin = Node3D.new()
	add_child(_spin)
	# Disco de raridade no chão: ajuda a ver o loot de longe.
	var ring := CylinderMesh.new()
	ring.top_radius = 0.45
	ring.bottom_radius = 0.45
	ring.height = 0.04
	var rc := Color(0.75, 0.75, 0.8)
	if kind == Kind.WEAPON:
		rc = [Color(0.8, 0.8, 0.85), Color(0.35, 0.9, 0.4), Color(0.3, 0.6, 1), Color(0.75, 0.35, 1), Color(1, 0.75, 0.2)][clampi(weapon.rarity, 0, 4)]
	Toon.mesh_instance(ring, Toon.mat(rc, 0.8, false), self, Vector3(0, 0.03, 0))
	# Feixe de luz vertical (cor da raridade): o loot aparece de longe, dentro e fora das casas.
	var feixe := CylinderMesh.new()
	feixe.top_radius = 0.04
	feixe.bottom_radius = 0.16
	feixe.height = 2.6
	feixe.radial_segments = 6
	feixe.rings = 1
	feixe.cap_top = false
	feixe.cap_bottom = false
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.albedo_color = Color(rc.r, rc.g, rc.b, 0.35)
	var fi := MeshInstance3D.new()
	fi.mesh = feixe
	fi.material_override = fm
	fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fi.position.y = 1.3
	add_child(fi)
	match kind:
		Kind.WEAPON:
			var m := WeaponModels.build(weapon)
			m.position = Vector3(0, 0.45, -0.25)
			_spin.add_child(m)
		Kind.AMMO:
			var b := BoxMesh.new()
			b.size = Vector3(0.35, 0.22, 0.25)
			Toon.mesh_instance(b, Toon.mat(AMMO_COLORS.get(ammo_type, Color.WHITE)), _spin, Vector3(0, 0.3, 0))
		Kind.BANDAGE:
			var c := CylinderMesh.new()
			c.top_radius = 0.13
			c.bottom_radius = 0.13
			c.height = 0.18
			Toon.mesh_instance(c, Toon.mat(Color(1, 0.95, 0.9)), _spin, Vector3(0, 0.3, 0))
		Kind.MEDKIT:
			var mb := BoxMesh.new()
			mb.size = Vector3(0.4, 0.28, 0.25)
			Toon.mesh_instance(mb, Toon.mat(Color(1, 0.3, 0.35)), _spin, Vector3(0, 0.32, 0))
			var cross := BoxMesh.new()
			cross.size = Vector3(0.24, 0.06, 0.27)
			Toon.mesh_instance(cross, Toon.mat(Color.WHITE), _spin, Vector3(0, 0.32, 0))
		Kind.SHIELD:
			var s := SphereMesh.new()
			s.radius = 0.17
			s.height = 0.34
			Toon.mesh_instance(s, Toon.mat(Color(0.3, 0.7, 1), 0.7), _spin, Vector3(0, 0.33, 0))
	Toon.set_range(self, 110.0)

func animate(delta: float) -> void:
	_t += delta
	_spin.rotation.y = _t * 1.5
	_spin.position.y = sin(_t * 2.0) * 0.05
