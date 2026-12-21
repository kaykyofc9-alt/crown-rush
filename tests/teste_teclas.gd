extends Node
## Confere o mapa de teclas do PC: C desliza, Ctrl agacha (sem misturar).
func _ready() -> void:
	var falhas := 0
	for par in [[KEY_C, "slide", "crouch"], [KEY_CTRL, "crouch", "slide"], [KEY_X, "slide", "crouch"]]:
		var ev := InputEventKey.new()
		ev.physical_keycode = par[0]
		ev.pressed = true
		var sim := ev.is_action(par[1])
		var nao := not ev.is_action(par[2])
		print(("OK    " if sim and nao else "FALHA ") + "%s -> %s (não %s)" % [OS.get_keycode_string(par[0]), par[1], par[2]])
		if not (sim and nao):
			falhas += 1
	print("TECLAS_FIM falhas=%d" % falhas)
	get_tree().quit(falhas)
