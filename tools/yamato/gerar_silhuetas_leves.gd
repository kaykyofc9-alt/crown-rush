extends SceneTree
## Gera só as silhuetas leves (maps/yamato/veg_v2/<espécie>_longe_leve.res) sem refazer o resto
## da vegetação V2. Uso: godot --headless --path . -s res://tools/yamato/gerar_silhuetas_leves.gd
const V2 := preload("res://scripts/yamato/vegetacao_v2.gd")

func _initialize() -> void:
	for e in V2.LEVES:
		var m := V2.silhueta_leve(e)
		ResourceSaver.save(m, V2.DIR + "%s_longe_leve.res" % e, ResourceSaver.FLAG_COMPRESS)
		var n := 0
		for si in m.get_surface_count():
			var a := m.surface_get_arrays(si)
			n += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print("LEVE %s tris=%d caixa=%s (L3 %s)" % [e, n, m.get_aabb().size.snapped(Vector3.ONE * 0.1), (load(V2.DIR + "%s_longe.res" % e) as Mesh).get_aabb().size.snapped(Vector3.ONE * 0.1)])
	quit()
