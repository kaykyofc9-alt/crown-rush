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

## O que ocupa uma casa: "arma", "granada", "drone", "kit", "energetico" ou "".
func conteudo(casa: int) -> String:
	if casa == granada_slot and granadas > 0:
		return "granada"
	if casa == drone_slot:
		return "drone"
	if casa >= 0 and casa < SLOTS:
		return "arma" if slots[casa] != null else ""
	if casa == KIT:
		return "kit" if bandages + medkits > 0 else ""
	if casa == ENERGETICO:
		return "energetico" if shield_potions > 0 else ""
	return ""

## Kit e energético têm casa própria; armas e drone usam as 3 primeiras; granada, qualquer uma.
func pode_trocar_casas(a: int, b: int) -> bool:
	if a == b or mini(a, b) < 0 or maxi(a, b) > ENERGETICO:
		return false
	var ca := conteudo(a)
	var cb := conteudo(b)
	return (ca != "" or cb != "") and _cabe(ca, b) and _cabe(cb, a)

func _cabe(que: String, casa: int) -> bool:
	match que:
		"arma", "drone":
			return casa < SLOTS
		"kit":
			return casa == KIT
		"energetico":
			return casa == ENERGETICO
	return true

func trocar_casas(a: int, b: int) -> bool:
	if not pode_trocar_casas(a, b):
		return false
	if maxi(a, b) < SLOTS:
		var w = slots[a]
		slots[a] = slots[b]
		slots[b] = w
	granada_slot = _outra(granada_slot, a, b)
	drone_slot = _outra(drone_slot, a, b)
	current = _outra(current, a, b)
	return true

static func _outra(v: int, a: int, b: int) -> int:
	return b if v == a else (a if v == b else v)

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
