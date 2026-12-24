extends SceneTree
## Tira de vidros.dat as vidraças de ladrilhos que o mapa não usa. A pasta construcoes/ guarda
## arquivos do mapa antigo de 4 km (outra numeração); o extrator lia todos e deixava centenas
## de vidros flutuando onde não há casa nenhuma. Vale só o que está em construcoes.dat ("tiles").
## Uso: godot --headless --path . --script res://tools/yamato/limpar_vidros_soltos.gd [-- --seco]
const DIR := "res://maps/yamato/"

func _init() -> void:
	var vidros: Dictionary = FileAccess.open(DIR + "vidros.dat", FileAccess.READ).get_var()
	var usados: Array = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var().tiles
	var antes := 0
	var fica := 0
	for t in vidros.keys():
		var n: int = vidros[t].size() / 14
		antes += n
		if t in usados:
			fica += n
		else:
			vidros.erase(t)
	print("VIDROS antes=%d ficam=%d tirados=%d" % [antes, fica, antes - fica])
	if not "--seco" in OS.get_cmdline_user_args():
		var f := FileAccess.open(DIR + "vidros.dat", FileAccess.WRITE)
		f.store_var(vidros)
		f.close()
	quit()
