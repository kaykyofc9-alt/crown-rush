extends SceneTree
## Refaz só as superfícies de água (lago.res, rio.res), sem tocar em relevo nem estradas.
## Uso: godot --headless --path . -s res://tools/yamato/refazer_agua.gd
func _initialize() -> void:
	var g = load("res://tools/yamato/gerar_malhas.gd").new()
	g.dir = "res://maps/yamato/"
	g.r = load("res://tools/yamato/gerar_relevo.gd").new()
	g._agua()
	print("AGUA_FIM")
	quit()
