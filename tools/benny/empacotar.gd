extends SceneTree
## Junta os cálculos de buraco_negro.py em recursos do jogo.
##   godot --headless --path . --script tools/benny/empacotar.gd -- <pasta>
func _init() -> void:
	var de: String = OS.get_cmdline_user_args()[0]
	for n: Array in [["a", Image.FORMAT_RGBAH], ["b", Image.FORMAT_RGBAH], ["c", Image.FORMAT_RGH]]:
		var im := Image.create_from_data(512, 512, false, n[1], FileAccess.get_file_as_bytes("%s/bn_%s.bin" % [de, n[0]]))
		print(n[0], " ", ResourceSaver.save(im, "res://assets/benny/entrada/luz_%s.res" % n[0], ResourceSaver.FLAG_COMPRESS))
	var r := Image.load_from_file(de + "/bn_ruido.png")
	r.convert(Image.FORMAT_RGB8)
	r.generate_mipmaps()
	print("ruido ", ResourceSaver.save(r, "res://assets/benny/entrada/materia.res", ResourceSaver.FLAG_COMPRESS))
	quit()
