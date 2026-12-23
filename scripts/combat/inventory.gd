class_name Inventory
extends RefCounted
## Inventário: 3 armas + corpo a corpo, munição por tipo e itens de cura.

const SLOTS := 3
const KIT := SLOTS
const ENERGETICO := KIT + 1
var slots: Array = [null, null, null]   # WeaponInstance ou null
var melee: WeaponInstance
var current := -1                       # -1 = picareta, 0..2 = armas, 3..4 = itens
var ammo := {1: 0, 2: 0, 3: 0, 4: 0}    # WeaponData.Ammo -> quantidade
var bandages := 0
var medkits := 0
var shield_potions := 0
## Granadas ocupam UMA casa qualquer da barra (arma, kit ou energético), empilhando.
const GRANADA_MAX := 6
const SEM_CASA := -2
var granadas := 0
var granada_slot := SEM_CASA
## Drone Crow Lift: ocupa uma casa de arma (reutilizável, com recarga).
var drone_slot := SEM_CASA
## Materiais de construção (índice = DestructiblePiece.MaterialType: madeira, pedra, metal).
var materiais := [0, 0, 0]

func ganhar_material(tipo: int, n: int) -> void:
	materiais[tipo] = mini(materiais[tipo] + n, DestruicaoDados.MATERIAL_MAX)

func _init(melee_data: WeaponData) -> void:
	melee = WeaponInstance.new(melee_data)

func held() -> WeaponInstance:
	if current == -1:
		return melee
	return slots[current] if current >= 0 and current < SLOTS else null

func held_item() -> String:
	if current == granada_slot and granadas > 0:
		return "granada"
	if current == KIT and medkits + bandages > 0:
		return "medkit"
	if current == ENERGETICO and shield_potions > 0:
		return "shield"
	return ""

func free_slot() -> int:
	for i in SLOTS:
		if slots[i] == null and i != granada_slot and i != drone_slot:
			return i
	return -1

## Casa onde uma granada nova entraria (a já usada, uma arma vazia, kit vazio ou
## energético vazio). SEM_CASA = barra cheia (precisa trocar pela casa selecionada).
func casa_para_granada() -> int:
	if granada_slot != SEM_CASA:
		return granada_slot
	var f := free_slot()
	if f >= 0:
		return f
	if bandages + medkits == 0:
		return KIT
	if shield_potions == 0:
		return ENERGETICO
	return SEM_CASA

func gastar_granada() -> void:
	granadas -= 1
	if granadas <= 0:
		granadas = 0
		granada_slot = SEM_CASA

func has_weapon_id(id: String) -> bool:
	for w in slots:
		if w != null and w.data.id == id:
			return true
	return false

func equip(i: int) -> void:
	if i >= -1 and i <= ENERGETICO:
		current = i

func cycle() -> void:
	var start := mini(current, SLOTS - 1)
	for k in range(1, SLOTS + 2):
		var i := ((start + 1 + k) % (SLOTS + 1)) - 1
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
