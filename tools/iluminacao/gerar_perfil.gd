extends SceneTree
func _initialize() -> void:
	print("perfil salvo: ", ResourceSaver.save(load("res://scripts/world/iluminacao/day_night_profile.gd").padrao(), "res://resources/iluminacao/dia_padrao.tres"))
	quit()
