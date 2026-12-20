class_name WeaponInstance
extends RefCounted
## Estado de uma arma carregada por alguém (munição no pente, recarga, dispersão).

var data: WeaponData
var mag := 0
var cooldown := 0.0
var reloading := 0.0     # > 0 enquanto recarrega (tempo restante)
var bloom := 0.0         # dispersão extra acumulada (graus)

func _init(d: WeaponData, full := true) -> void:
	data = d
	mag = d.magazine if full else 0

func is_melee() -> bool:
	return data.kind == WeaponData.Kind.MELEE

func current_spread(aiming: bool, moving: float, airborne: bool) -> float:
	var base := data.spread_aim if aiming else data.spread_hip
	base += bloom
	base *= 1.0 + moving * 0.6 + (1.5 if airborne else 0.0)
	return base
