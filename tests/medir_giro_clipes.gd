extends SceneTree
## Mede o giro (yaw) do quadril e do peito (SPINE2) nos clipes de locomoção.
func _init() -> void:
	var tmp := []
	tmp.resize(22)
	for nome in ["andar", "correr", "andar_esq", "andar_dir", "andar_tras", "correr_tras", "agachado_esq", "agachado_dir", "agachado_frente", "correr_rapido"]:
		var c: ClipeMixamo = load("res://assets/ghost/mixamo/%s.res" % nome) if ResourceLoader.exists("res://assets/ghost/mixamo/%s.res" % nome) else null
		if c == null:
			print(nome, " ausente")
			continue
		var mn := 99.0; var mx := -99.0; var mn2 := 99.0; var mx2 := -99.0; var soma := 0.0; var soma2 := 0.0
		for k in 20:
			c.amostrar(c.duracao() * k / 20.0, tmp)
			var z: Vector3 = Basis(tmp[0] as Quaternion).z
			var z2: Vector3 = Basis(tmp[3] as Quaternion).z
			var y1 := rad_to_deg(atan2(z.x, z.z)); var y2 := rad_to_deg(atan2(z2.x, z2.z))
			mn = minf(mn, y1); mx = maxf(mx, y1); mn2 = minf(mn2, y2); mx2 = maxf(mx2, y2); soma += y1; soma2 += y2
		print("%s quadril %.0f..%.0f media %.0f | peito %.0f..%.0f media %.0f" % [nome, mn, mx, soma/20, mn2, mx2, soma2/20])
	quit()
