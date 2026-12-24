extends "res://tests/foto_agua.gd"
## Lago do centro e mar aberto: de cima, na linha d'água e mergulhado (uma água só em cada um).
## Uso: godot --path . res://tests/foto_lago.tscn -- <pasta> --sem-espera
func _cenas() -> void:
	_solta.fov = 70.0
	_solta.environment = null
	const L := preload("res://scripts/yamato/yamato_layout.gd")
	var c: Vector2 = L.px(L.LAKE_PX) + Vector2(-90, 0)
	_por(Vector3(c.x, L.LAKE_LEVEL + 3.0, c.y))
	m.set_process(false)
	_solta.current = true
	for cena in [["lago_cima", c, L.LAKE_LEVEL + 9.0, -0.35], ["lago_meio", c, L.LAKE_LEVEL - 1.6, 0.0], ["lago_meio_baixo", c, L.LAKE_LEVEL - 1.6, -0.5],
			["lago_fundo", c, L.LAKE_LEVEL - 6.5, 0.35], ["mar_cima", Vector2(-1250, 0), 6.0, -0.25], ["mar_raso", Vector2(-1190, 0), 3.0, -0.3], ["mar_meio", Vector2(-1250, 0), -2.0, 0.1]]:
		var q: Vector2 = cena[1]
		_solta.global_position = Vector3(q.x, cena[2], q.y)
		_solta.rotation = Vector3(cena[3], 0.6, 0)
		m.island.preload_around(_solta.global_position)
		for k in 25:
			m.island.update_streaming(_solta.global_position)
			await get_tree().process_frame
		await _tempo(0.6)
		await _foto(cena[0])
