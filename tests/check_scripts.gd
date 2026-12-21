extends Node
## Carrega todos os scripts e cenas para achar erros de compilação.
func _ready() -> void:
	var bad := 0
	for dir in ["res://scripts/config", "res://scripts/autoload", "res://scripts/actors", "res://scripts/camera", "res://scripts/combat", "res://scripts/world", "res://scripts/match", "res://scripts/ui", "res://scripts/ui/telas", "res://scripts/yamato", "res://scripts/yamato/kit", "res://scripts/destruicao", "res://scripts/buildings", "res://scenes/teste"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s = load(dir + "/" + f)
				if s == null or not s.can_instantiate():
					print("FALHOU: ", dir + "/" + f)
					bad += 1
	for r in ["res://config/movement_default.tres", "res://config/camera_default.tres", "res://config/zone_default.tres", "res://config/match_default.tres", "res://resources/weapons/agulha.tres", "res://scenes/match.tscn", "res://scenes/main_menu.tscn"]:
		if load(r) == null:
			print("FALHOU recurso: ", r)
			bad += 1
	print("CHECK_OK" if bad == 0 else "CHECK_FALHAS=%d" % bad)
	get_tree().quit(bad)
