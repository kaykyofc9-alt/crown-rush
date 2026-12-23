extends SceneTree
## Gera a vegetação V2 (texturas + malhas de cada espécie, variante e LOD) em maps/yamato/veg_v2/.
## Não toca na V1 (maps/yamato/veg/). Uso: godot --headless --path . -s res://tools/yamato/gerar_vegetacao_v2.gd
const V2 := preload("res://scripts/yamato/vegetacao_v2.gd")

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	V2.gerar_texturas()
	for e in V2.ESPECIES:
		var linha := "%-14s" % e
		for v in V2.VARIANTES:
			for lod in V2.LODS:
				var m := V2.malha(e, lod, v)
				ResourceSaver.save(m, V2.DIR + "%s_v%d_l%d.res" % [e, v, lod], ResourceSaver.FLAG_COMPRESS)
				if v == 0:
					linha += " L%d=%5d" % [lod, _tris(m)]
				if v == 0 and lod == 0:
					ResourceSaver.save(m, V2.DIR + "%s_perto.res" % e, ResourceSaver.FLAG_COMPRESS)
				if v == 0 and lod == 3:
					ResourceSaver.save(m, V2.DIR + "%s_longe.res" % e, ResourceSaver.FLAG_COMPRESS)
		var aabb := V2.malha(e, 0, 0).get_aabb()
		print("TRIS ", linha, "  caixa=", aabb.size.snapped(Vector3.ONE * 0.1))
	print("VEG_V2_FIM %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()

func _tris(m: ArrayMesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var ix = a[Mesh.ARRAY_INDEX]
		n += (ix.size() if ix != null and ix.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n
