extends RefCounted
## Atualiza os registros das cenas exploráveis. As rampas e a mobília ficam nas cenas
## originais, sem a conversão para caixas dos ladrilhos estáticos.
const L := preload("res://scripts/yamato/yamato_layout.gd")
const LOTES := [
	["biblioteca", "Biblioteca de Kyoto", "kyoto", Vector2(165, 147), PI, Rect2(-11, -8, 22, 18)],
	["escola", "Escola de Kyoto", "kyoto", Vector2(-165, -153), 0.0, Rect2(-13, -8, 26, 27)],
	["castelo", "Castelo Kamakura", "kamakura", Vector2(75, -82), 0.0, Rect2(-14, -12, 28, 27)],
	["hospital", "Hospital de Kyoto", "kyoto", Vector2(-55, -160), 0.0, Rect2(-13, -8, 26, 19)],
	["hotel", "Hotel Sakura", "kyoto", Vector2(165, -151), 0.0, Rect2(-12, -8, 24, 19)],
	["delegacia", "Delegacia de Kyoto", "kyoto", Vector2(-55, 55), PI, Rect2(-11, -8, 22, 19)],
	["bombeiros", "Corpo de Bombeiros", "kyoto", Vector2(55, 55), 0.0, Rect2(-13, -8, 26, 19)],
	["prefeitura", "Prefeitura de Kyoto", "kyoto", Vector2(-55, -55), 0.0, Rect2(-13, -8, 26, 19)],
	["residencial", "Residencial Ume", "kyoto", Vector2(-165, 55), PI, Rect2(-10, -8, 20, 19)],
	["residencial_grande", "Residencial Aoi", "kyoto", Vector2(-55, 160), PI, Rect2(-12, -8, 24, 19)],
	["arranha_ceu", "Torre Kyoto", "kyoto", Vector2(55, -55), PI, Rect2(-12, -8, 24, 19)],
]

func gerar(dir: String) -> void:
	var caminho := dir + "construcoes.dat"
	if not FileAccess.file_exists(caminho):
		return # primeira geração da vegetação, antes das construções
	var dados: Dictionary = FileAccess.open(caminho, FileAccess.READ).get_var()
	var h := FileAccess.open(dir + "alturas.bin", FileAccess.READ)
	var n := h.get_32()
	var alturas := h.get_buffer(n * n * 4).to_float32_array()
	var lotes: Array[Rect2] = []
	dados.locais = []
	for spec in LOTES:
		var p: Vector2 = L.poi_position(spec[2]) + spec[3]
		var r: Rect2 = spec[5]
		r.position = p + (r.position if spec[4] == 0 else -r.end)
		var a := (r.position + Vector2.ONE * L.MAP_SIZE * 0.5) / L.CELL
		var b := a + r.size / L.CELL
		var menor := INF
		var maior := -INF
		for z in range(floori(a.y), ceili(b.y) + 1):
			for x in range(floori(a.x), ceili(b.x) + 1):
				menor = minf(menor, alturas[z*n+x])
				maior = maxf(maior, alturas[z*n+x])
		assert(maior - menor < 0.05, "Lote desnivelado: " + spec[0])
		# Folga para a laje não disputar profundidade com o terreno.
		var pos := Vector3(p.x, maior + 0.035, p.y)
		dados.locais.append({"tipo":spec[0], "nome":spec[1], "regiao":spec[2],
			"pos":pos, "giro":spec[4], "lote":r})
		lotes.append(r.grow(5.0))
		print("    ", spec[0], " ", pos, " desnível=", maior-menor)
	_limpar_lotes(dados.decor, lotes)
	FileAccess.open(caminho, FileAccess.WRITE).store_var(dados)
	var veg := dir + "vegetacao.dat"
	if FileAccess.file_exists(veg):
		var plantas: Dictionary = FileAccess.open(veg, FileAccess.READ).get_var()
		if _limpar_lotes(plantas, lotes):
			FileAccess.open(veg, FileAccess.WRITE).store_var(plantas)

func _limpar_lotes(grupos: Dictionary, lotes: Array[Rect2]) -> bool:
	var removidos := 0
	for especie in grupos:
		var itens: PackedFloat32Array = grupos[especie]
		for i in range(itens.size()-6, -1, -6):
			for r in lotes:
				if r.has_point(Vector2(itens[i], itens[i+2])):
					for k in 6:
						itens.remove_at(i)
					removidos += 1
					break
		grupos[especie] = itens
	print("    Vegetação retirada dos lotes: ", removidos)
	return removidos > 0
