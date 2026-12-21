class_name WeaponData
extends Resource
## Uma arma. Cada arma é um arquivo .tres em res://resources/weapons/.

enum Kind { RIFLE, SMG, SHOTGUN, SNIPER, PISTOL, MELEE }
enum Ammo { NONE, LIGHT, MEDIUM, SHELLS, HEAVY }

@export var id := "rifle"
@export var display_name := "Arma"
@export var kind: Kind = Kind.RIFLE
@export var ammo_type: Ammo = Ammo.MEDIUM
@export var color := Color(1, 0.55, 0.2)
@export_range(0, 4) var rarity := 1

@export_group("Dano")
@export var damage := 20.0
@export var pellets := 1
@export var headshot_mult := 1.8
@export var effective_range := 80.0
## Fração do dano mantida em 2× o alcance (queda linear a partir do alcance).
@export var falloff_min := 0.5

@export_group("Disparo")
@export var fire_rate := 8.0
@export var automatic := true
@export var magazine := 30
@export var reload_time := 2.0
@export var projectile := false
@export var projectile_speed := 500.0
@export var projectile_gravity := 9.8

@export_group("Precisão (graus)")
@export var spread_hip := 2.5
@export var spread_aim := 0.6
@export var spread_per_shot := 0.35
@export var spread_max_bloom := 3.0
@export var spread_recovery := 6.0
## Precisão do primeiro disparo: parado, mirando e sem atirar por este tempo (s), o próximo
## tiro vai exatamente no centro. 0 = desligado (escopeta).
@export var first_shot_time := 0.35
## Multiplicadores da dispersão: andando (no máximo), correndo e no ar.
@export var spread_move_mult := 0.6
@export var spread_sprint_mult := 1.2
@export var spread_air_mult := 1.8
@export var recoil_pitch := 0.6
@export var recoil_yaw := 0.2

@export_group("Mira")
@export var zoom := 1.5
@export var scope_overlay := false
