extends SceneTree
## Tira das malhas e colisões dos ladrilhos o que sobrou do mapa antigo de 4 km (outra origem,
## 500 m de diferença): casas inteiras apareciam no céu. construir_expansao.gd somava as
## construções novas num arquivo antigo que ninguém usava mais.
## Só mexe no que está a mais de LIMITE metros do próprio ladrilho; o resto fica idêntico.
## Uso: godot --headless --path . --script res://tools/yamato/limpar_malhas_antigas.gd [-- --conferir]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const TILE := 125.0
const LIMITE := 150.0

func _init() -> void:
	var gravar := not "--conferir" in OS.get_cmdline_user_args()
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var intrusos := 0
	for par in [["n", d.tiles], ["f", d.far]]:
		for t: Vector2i in par[1]:
			var caminho := DIR + "construcoes/%s_%02d_%02d.res" % [par[0], t.x, t.y]
			var m: ArrayMesh = load(caminho)
			var area := _area(t)
			var tirar: Array[int] = []
			for s in m.get_surface_count():
				var vs: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				var fora := 0
				for v in vs:
					if not area.has_point(Vector2(v.x, v.z)):
						fora += 1
				if fora == vs.size() and fora > 0:
					tirar.append(s)
				elif fora > 0:
					print("MISTURADA %s superfície %d: %d de %d (não mexi)" % [caminho, s, fora, vs.size()])
					intrusos += 1
			if tirar.is_empty():
				continue
			intrusos += tirar.size()
			var antes := m.get_surface_count()
			tirar.reverse()
			for s in tirar:
				m.surface_remove(s)
			# a caixa da malha encolhe junto (senão o ladrilho nunca saía do recorte da câmera)
			m.custom_aabb = AABB()
			print("MALHA %s: %d de %d superfícies eram do mapa antigo%s" % [caminho.get_file(), tirar.size(), antes, "" if not gravar else " (gravado: %d)" % ResourceSaver.save(m, caminho, ResourceSaver.FLAG_COMPRESS)])
	for t: Vector2i in d.tiles:
		var caminho := DIR + "colisao/s_%02d_%02d.res" % [t.x, t.y]
		if not ResourceLoader.exists(caminho):
			continue
		var forma := load(caminho) as ConcavePolygonShape3D
		if forma == null:
			continue
		var area := _area(t)
		var faces := forma.get_faces()
		var ficam := PackedVector3Array()
		for i in range(0, faces.size() - 2, 3):
			var c := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
			if area.has_point(Vector2(c.x, c.z)):
				ficam.append_array(faces.slice(i, i + 3))
		if ficam.size() == faces.size():
			continue
		intrusos += 1
		if gravar:
			forma.set_faces(ficam)
			ResourceSaver.save(forma, caminho, ResourceSaver.FLAG_COMPRESS)
		print("COLISAO %s: %d de %d triângulos eram do mapa antigo" % [caminho.get_file(), (faces.size() - ficam.size()) / 3, faces.size() / 3])
	# vidros e caixas de colisão: só confere
	var vidros: Dictionary = FileAccess.open(DIR + "vidros.dat", FileAccess.READ).get_var()
	for par in [["vidro", vidros, 14], ["caixa", d.colisoes, 15]]:
		for t: Vector2i in par[1]:
			var a: PackedFloat32Array = par[1][t]
			for i in range(0, a.size(), par[2]):
				if not _area(t).has_point(Vector2(a[i + 9], a[i + 11])):
					intrusos += 1
					print("FORA %s %s (%.0f, %.0f, %.0f)" % [par[0], t, a[i + 9], a[i + 10], a[i + 11]])
	print("LIMPAR_FIM intrusos=%d" % intrusos)
	quit(1 if intrusos > 0 and not gravar else 0)

func _area(t: Vector2i) -> Rect2:
	return Rect2(Vector2(t) * TILE - Vector2.ONE * L.MAP_SIZE * 0.5, Vector2.ONE * TILE).grow(LIMITE)
