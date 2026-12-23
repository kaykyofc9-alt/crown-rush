extends SceneTree
## Liga as pontas soltas de estrada à estrada mais próxima (até 70 m), quando a ponta não
## termina num ponto de interesse. Tira a vegetação do trecho novo e refaz as malhas.
## Uso: godot --headless --path . --script res://tools/yamato/ligar_pontas.gd [-- --seco]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const Relevo := preload("res://tools/yamato/gerar_relevo.gd")
const DIR := "res://maps/yamato/"
const MAX_LIGA := 70.0
var n := L.GRID + 1
var h := PackedFloat32Array()

func altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	return lerpf(lerpf(h[iz*n+ix], h[iz*n+ix+1], fx-ix), lerpf(h[(iz+1)*n+ix], h[(iz+1)*n+ix+1], fx-ix), fz-iz)

func _initialize() -> void:
	var seco := "--seco" in OS.get_cmdline_user_args()
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	var estradas: Array = e.estradas
	var novos: Array = []   # trechos novos [a, b, largura]
	for i in estradas.size():
		for ponta in [0, 1]:
			var pts: PackedVector3Array = estradas[i].pts
			var idx := 0 if ponta == 0 else pts.size() - 1
			var p := Vector2(pts[idx].x, pts[idx].z)
			# direção para fora da ponta
			var dentro := Vector2(pts[mini(idx + 3, pts.size()-1) if ponta == 0 else maxi(idx - 3, 0)].x, pts[mini(idx + 3, pts.size()-1) if ponta == 0 else maxi(idx - 3, 0)].z)
			var fora := (p - dentro).normalized()
			# já encosta noutra estrada?
			var melhor := INF
			var alvo := Vector2.ZERO
			for j in estradas.size():
				var q: PackedVector3Array = estradas[j].pts
				for k in q.size() - 1:
					if j == i and absi(k - idx) < 12:
						continue
					var c := Geometry2D.get_closest_point_to_segment(p, Vector2(q[k].x, q[k].z), Vector2(q[k+1].x, q[k+1].z))
					var dd := p.distance_to(c)
					if dd < melhor:
						melhor = dd
						alvo = c
			var poi := ""
			for id in L.POIS:
				var pd: Dictionary = L.POIS[id]
				if p.distance_to(L.px(pd.px)) < float(pd.r) + 25.0:
					poi = id
			var larg: float = estradas[i].width
			if melhor < larg:
				continue
			var ok := melhor < MAX_LIGA and poi == "" and (alvo - p).normalized().dot(fora) > 0.2
			print("estrada %d ponta %d %s: estrada mais perto a %.0f m, poi=%s -> %s" % [i, ponta, str(p.round()), melhor, poi, "LIGA" if ok else "fica"])
			if not ok:
				continue
			var add := PackedVector3Array()
			var passos := int(ceil(melhor / 4.0))
			for s in range(1, passos + 1):
				var q := p.lerp(alvo + (alvo - p).normalized() * 1.5, float(s) / passos)
				add.append(Vector3(q.x, altura(q.x, q.y), q.y))
			if ponta == 0:
				add.reverse()
				add.append_array(pts)
				pts = add
			else:
				pts.append_array(add)
			estradas[i].pts = pts
			novos.append([p, alvo, larg])
	if seco or novos.is_empty():
		print("LIGAR_FIM %d" % novos.size())
		quit()
		return
	# vegetação e enfeites fora do trecho novo
	var veg: Dictionary = FileAccess.open(DIR + "vegetacao.dat", FileAccess.READ).get_var()
	var tirados := 0
	for esp in veg:
		var arr: PackedFloat32Array = veg[esp]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 6):
			var q := Vector2(arr[i], arr[i + 2])
			var perto := false
			for t in novos:
				if Geometry2D.get_closest_point_to_segment(q, t[0], t[1]).distance_to(q) < float(t[2]) * 0.5 + 2.5:
					perto = true
			if perto:
				tirados += 1
			else:
				out.append_array(arr.slice(i, i + 6))
		veg[esp] = out
	FileAccess.open(DIR + "vegetacao.dat", FileAccess.WRITE).store_var(veg)
	FileAccess.open(DIR + "estradas.dat", FileAccess.WRITE).store_var({"estradas": estradas, "pontes": e.pontes})
	var r = Relevo.new()
	r.h = h
	r.river_level = FileAccess.get_file_as_bytes(DIR + "rio_nivel.bin").to_float32_array()
	r.splat = FileAccess.get_file_as_bytes(DIR + "splat.bin")
	r.road_mask = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	r.road_profiles = estradas
	r.bridges = e.pontes
	load("res://tools/yamato/gerar_malhas.gd").new().gerar(r, DIR)
	print("LIGAR_FIM %d vegetação tirada %d" % [novos.size(), tirados])
	quit()
