extends SceneTree
## Auditoria do mapa Yamatō (não altera nada): procura construções em cima das estradas,
## estradas cortadas (sem pintura/máscara, enterradas ou flutuando no relevo, pontas soltas)
## e pontes fora do rio ou desalinhadas com a estrada.
## Uso: godot --headless --path . --script res://tools/yamato/auditar_mapa.gd
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"

var n := L.GRID + 1
var h := PackedFloat32Array()
var mascara := PackedByteArray()
var estradas: Array = []
var pontes: Array = []
var rio := PackedVector2Array()

func _init() -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	mascara = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	estradas = e.estradas
	pontes = e.pontes
	print("estradas=%d pontes=%d mascara=%d bytes (n²=%d)" % [estradas.size(), pontes.size(), mascara.size(), n * n])
	for p in L.RIVER_PX:
		rio.append(L.px(p))
	rio = _chaikin(rio, 3)
	_auditar_construcoes()
	_auditar_estradas()
	_auditar_pontes()
	quit()

func altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(h[iz * n + ix], h[iz * n + ix + 1], tx), lerpf(h[(iz + 1) * n + ix], h[(iz + 1) * n + ix + 1], tx), tz)

func masc(x: float, z: float) -> int:
	if mascara.size() < n * n:
		return -1
	var ix := clampi(roundi((x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((z + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	return mascara[iz * n + ix]

func _chaikin(pts: PackedVector2Array, iters: int) -> PackedVector2Array:
	var out := pts
	for it in iters:
		var nx := PackedVector2Array()
		nx.append(out[0])
		for i in out.size() - 1:
			nx.append(out[i].lerp(out[i + 1], 0.25))
			nx.append(out[i].lerp(out[i + 1], 0.75))
		nx.append(out[out.size() - 1])
		out = nx
	return out

## Distância do ponto à estrada mais próxima: [dist, índice da estrada, largura, y da estrada].
func estrada_perto(p: Vector2) -> Array:
	var melhor := [INF, -1, 0.0, 0.0]
	for i in estradas.size():
		var pts: PackedVector3Array = estradas[i].pts
		for k in pts.size() - 1:
			var a := Vector2(pts[k].x, pts[k].z)
			var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			if p.distance_squared_to(a) > 2500.0 and p.distance_squared_to(b) > 2500.0:
				continue
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := p.distance_to(q)
			if d < melhor[0]:
				var t := 0.0 if a.distance_squared_to(b) < 0.01 else clampf((q - a).dot(b - a) / a.distance_squared_to(b), 0.0, 1.0)
				melhor = [d, i, float(estradas[i].width), lerpf(pts[k].y, pts[k + 1].y, t)]
	return melhor

func poi_de(p: Vector2) -> String:
	var melhor := ""
	var md := INF
	for id in L.POIS:
		var d := p.distance_to(L.px(L.POIS[id].px))
		if d < md:
			md = d
			melhor = "%s(%.0fm)" % [id, d]
	return melhor

# ------------------------------------------------------------ construções na estrada
func _auditar_construcoes() -> void:
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var cols: Dictionary = d.colisoes
	var achados: Array = []   # [centro2d, tamanho, dist, largura, tile]
	var total := 0
	for t in cols:
		var arr: PackedFloat32Array = cols[t]
		var k := 0
		while k + 15 <= arr.size():
			var b := Basis(Vector3(arr[k], arr[k + 1], arr[k + 2]), Vector3(arr[k + 3], arr[k + 4], arr[k + 5]), Vector3(arr[k + 6], arr[k + 7], arr[k + 8]))
			var o := Vector3(arr[k + 9], arr[k + 10], arr[k + 11])
			var tam := Vector3(arr[k + 12], arr[k + 13], arr[k + 14])
			k += 15
			total += 1
			var alt := tam.y * absf(b.y.y) + absf(b.x.y) * tam.x + absf(b.z.y) * tam.z
			if alt < 1.0 or tam.x * tam.z < 0.8:
				continue
			# cantos da base
			var p2 := Vector2(o.x, o.z)
			var r := estrada_perto(p2)
			if r[1] < 0:
				continue
			var meia: float = float(r[2]) * 0.5
			# raio da base (meia diagonal projetada)
			var ex := Vector2(b.x.x, b.x.z) * tam.x * 0.5
			var ez := Vector2(b.z.x, b.z.z) * tam.z * 0.5
			var invade := false
			for c in [p2, p2 + ex + ez, p2 + ex - ez, p2 - ex + ez, p2 - ex - ez, p2 + ex, p2 - ex, p2 + ez, p2 - ez]:
				var rc := estrada_perto(c)
				if float(rc[0]) < meia - 0.8 and o.y + alt * 0.5 > float(rc[3]) + 0.3 and o.y - alt * 0.5 < float(rc[3]) + 2.0:
					invade = true
					break
			if invade:
				achados.append([p2, tam, r[0], r[2], t, o.y])
	print("CONSTRUCOES colisões=%d na estrada=%d" % [total, achados.size()])
	# agrupa por proximidade (12 m)
	var grupos: Array = []
	for a in achados:
		var ok := false
		for g in grupos:
			if (g[0] as Vector2).distance_to(a[0]) < 14.0:
				g[1].append(a)
				ok = true
				break
		if not ok:
			grupos.append([a[0], [a]])
	for g in grupos:
		var maior := Vector3.ZERO
		for a in g[1]:
			if (a[1] as Vector3).length() > maior.length():
				maior = a[1]
		print("  NA_ESTRADA %s y=%.1f peças=%d maior=%s larg=%.0f %s" % [str((g[0] as Vector2).snapped(Vector2.ONE)), float(g[1][0][5]), g[1].size(), str(maior.snapped(Vector3.ONE * 0.1)), float(g[1][0][3]), poi_de(g[0])])

# ------------------------------------------------------------ estradas cortadas
func _auditar_estradas() -> void:
	for i in estradas.size():
		var e: Dictionary = estradas[i]
		var pts: PackedVector3Array = e.pts
		var sem_masc := 0
		var enterrada := 0
		var no_ar := 0
		var agua := 0
		var trechos: Array = []
		var ini_trecho := -1
		for k in pts.size():
			var p := pts[k]
			var ruim := ""
			var m := masc(p.x, p.z)
			var hy := altura(p.x, p.z)
			if m == 0:
				sem_masc += 1
				ruim = "sem pintura"
			if hy > p.y + 1.2:
				enterrada += 1
				ruim = "enterrada %.1fm" % (hy - p.y)
			elif hy < p.y - 1.5 and not _sobre_ponte(Vector2(p.x, p.z)):
				no_ar += 1
				ruim = "no ar %.1fm" % (p.y - hy)
			if hy < L.LAKE_LEVEL + 0.2 and not _sobre_ponte(Vector2(p.x, p.z)) and hy < 1.0:
				agua += 1
			if ruim != "":
				if ini_trecho < 0:
					ini_trecho = k
			elif ini_trecho >= 0:
				trechos.append([ini_trecho, k - 1])
				ini_trecho = -1
		if ini_trecho >= 0:
			trechos.append([ini_trecho, pts.size() - 1])
		# pontas soltas
		var pontas := ""
		for k in [0, pts.size() - 1]:
			var p2 := Vector2(pts[k].x, pts[k].z)
			var liga := false
			for j in estradas.size():
				if j == i:
					continue
				var o: PackedVector3Array = estradas[j].pts
				for q in o:
					if p2.distance_to(Vector2(q.x, q.z)) < 25.0:
						liga = true
						break
				if liga:
					break
			if not liga:
				pontas += " ponta%d=%s(%s)" % [k, str(p2.snapped(Vector2.ONE)), poi_de(p2)]
		print("ESTRADA %d %s larg=%.0f pts=%d sem_pintura=%d enterrada=%d no_ar=%d agua=%d%s" % [i, e.kind, e.width, pts.size(), sem_masc, enterrada, no_ar, agua, pontas])
		for tr in trechos:
			if tr[1] - tr[0] >= 1:
				var a := pts[tr[0]]
				var b := pts[tr[1]]
				print("    trecho ruim %d-%d (%s -> %s) %s" % [tr[0], tr[1], str(Vector2(a.x, a.z).snapped(Vector2.ONE)), str(Vector2(b.x, b.z).snapped(Vector2.ONE)), poi_de(Vector2(a.x, a.z))])

func _sobre_ponte(p: Vector2) -> bool:
	for pt in pontes:
		var a := Vector2(pt.a.x, pt.a.z)
		var b := Vector2(pt.b.x, pt.b.z)
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(q) < float(pt.width) and (q - a).length() > -1.0:
			var ext := (b - a).normalized() * 13.0
			if Geometry2D.get_closest_point_to_segment(p, a - ext, b + ext).distance_to(p) < float(pt.width):
				return true
	return false

# ------------------------------------------------------------ pontes
func _auditar_pontes() -> void:
	for i in pontes.size():
		var pt: Dictionary = pontes[i]
		var a: Vector3 = pt.a
		var b: Vector3 = pt.b
		var meio := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
		var d_rio := INF
		for k in rio.size() - 1:
			d_rio = minf(d_rio, meio.distance_to(Geometry2D.get_closest_point_to_segment(meio, rio[k], rio[k + 1])))
		var ra := estrada_perto(Vector2(a.x, a.z))
		var rb := estrada_perto(Vector2(b.x, b.z))
		var y_deck := maxf(altura(a.x, a.z), altura(b.x, b.z)) + 0.1
		# a ponte prolonga 13 m além de a e b (comp + 26): pontas
		var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
		var pa := Vector2(a.x, a.z) - dir * 13.0
		var pb := Vector2(b.x, b.z) + dir * 13.0
		print("PONTE %d meio=%s rio=%.1fm est_a=%.1fm est_b=%.1fm deck=%.1f est_y=%.1f/%.1f chão_pontas=%.1f/%.1f larg=%.0f %s" % [i, str(meio.snapped(Vector2.ONE)), d_rio, ra[0], rb[0], y_deck, ra[3], rb[3], altura(pa.x, pa.y), altura(pb.x, pb.y), pt.width, poi_de(meio)])
