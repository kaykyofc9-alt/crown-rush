class_name Inventory
extends RefCounted
## Inventário: 3 armas + corpo a corpo, munição por tipo e itens de cura.

const SLOTS := 3
var slots: Array = [null, null, null]   # WeaponInstance ou null
var melee: WeaponInstance
var current := -1                       # -1 = corpo a corpo
var ammo := {1: 0, 2: 0, 3: 0, 4: 0}    # WeaponData.Ammo -> quantidade
var bandages := 0
var medkits := 0
var shield_potions := 0

func _init(melee_data: WeaponData) -> void:
	melee = WeaponInstance.new(melee_data)

func held() -> WeaponInstance:
	if current >= 0 and slots[current] != null:
		return slots[current]
	return melee

func free_slot() -> int:
	for i in SLOTS:
		if slots[i] == null:
			return i
	return -1

func has_weapon_id(id: String) -> bool:
	for w in slots:
		if w != null and w.data.id == id:
			return true
	return false

func equip(i: int) -> void:
	if i < 0 or (i < SLOTS and slots[i] != null):
		current = i

func cycle() -> void:
	for k in range(1, SLOTS + 2):
		var i := ((current + 1 + k) % (SLOTS + 1)) - 1
		if i == -1 or slots[i] != null:
			current = i
			return

func best_slot() -> int:
	var best := -1
	var best_score := -1.0
	for i in SLOTS:
		var w: WeaponInstance = slots[i]
		if w == null:
			continue
		var score := w.data.damage * w.data.pellets * w.data.fire_rate + w.data.rarity * 10.0
		if w.mag <= 0 and ammo.get(w.data.ammo_type, 0) <= 0:
			score *= 0.1
		if score > best_score:
			best_score = score
			best = i
	return best

func heal_count() -> int:
	return bandages + medkits + shield_potions
