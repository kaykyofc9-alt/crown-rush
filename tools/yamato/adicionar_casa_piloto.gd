extends SceneTree
## Etapa 3 da expansão: coloca a casa piloto (Sunset Hills, 2 andares, explorável) num
## terreno livre SEM regerar nada do mapa. Procura automaticamente um lote:
##   - plano (desnível <= 1,6 m sob o lote), fora d'água, sem estrada nem construção
##     (máscara da grama), sem árvore natural ou decorativa a menos de 4 m do lote,
##   - perto de uma estrada (acesso: 6..30 m da borda do lote), fora dos POIs,
##   - em bioma quente (planície ou campos floridos).
## Acrescenta um registro em construcoes.dat["locais"] (mesmo formato dos pilotos) e, com
## --gravar, salva. Depois rode tools/yamato/gerar_mascara_grama.gd (a grama sai do lote).
## Uso: godot --headless --path . -s res://tools/yamato/adicionar_casa_piloto.gd [-- --gravar]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const TIPO := "casa_sunset"
const MEIA := Vector2(8.0, 7.0)        # meia planta da casa (16 × 14 m)
const FOLGA := Vector2(3.0, 9.0)       # quintal: lados/fundo 3 m, frente (pórtico) 9 m
var h: PackedFloat32Array
var n := L.GRID + 1
var mascara: PackedByteArray
var estrada: PackedByteArray
var rio: PackedFloat32Array
var arvores := {}   # Vector2i (célula de 16 m) -> Array[Vector2]

func _initialize() -> void:
	var gravar := "--gravar" in OS.get_cmdline_user_args()
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	mascara = FileAccess.get_file_as_bytes(DIR + "grama_mascara.bin").decompress(3000 * 3000 / 8, FileAccess.COMPRESSION_ZSTD)
	estrada = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	rio = FileAccess.get_file_as_bytes(DIR + "rio_nivel.bin").to_float32_array()
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	for loc in d.locais:
		if loc.tipo == TIPO:
			print("CASA_PILOTO já existe em ", loc.pos)
			quit()
			return
	var veg: Dictionary = FileAccess.open(DIR + "vegetacao.dat", FileAccess.READ).get_var()
	for fonte in [veg, d.decor]:
		for e in fonte:
			var arr = fonte[e]
			for i in range(0, arr.size(), 6):
				var pa := Vector2(arr[i], arr[i + 2])
				var cel := Vector2i(floori(pa.x / 16.0), floori(pa.y / 16.0))
				if not arvores.has(cel):
					arvores[cel] = []
				arvores[cel].append(pa)
	print("células com árvores: ", arvores.size())
	# candidatos: grade de 6 m pela ilha, 4 giros; o melhor = mais plano e mais perto da estrada
	var melhor := {}
	var melhor_nota := INF
	for gz in range(-1350, 1350, 6):
		for gx in range(-1350, 1350, 6):
			var c := Vector2(gx, gz)
			if not _fora_de_poi(c):
				continue
			# Sunset Hills: subúrbio de clima quente (planície ou campos floridos)
			var w := L.pesos_bioma(c.x, c.y)
			if w[L.B_PLANICIE] + w[L.B_FLORES] < 0.75:
				continue
			for k in 4:
				var giro := k * PI * 0.5
				var r := _avaliar(c, giro)
				if r.is_empty():
					continue
				var nota: float = r.desnivel * 4.0 + r.estrada * 0.15
				if nota < melhor_nota:
					melhor_nota = nota
					melhor = r
	if melhor.is_empty():
		print("CASA_PILOTO sem lote livre")
		quit()
		return
	var c: Vector2 = melhor.c
	var giro: float = melhor.giro
	var y: float = melhor.topo + 0.035
	var ext := _extensao(giro)
	var reg := {"tipo": TIPO, "nome": "Casa de Sunset Hills", "regiao": "sunset_hills",
		"pos": Vector3(c.x, y, c.y), "giro": giro, "lote": Rect2(c - ext, ext * 2.0)}
	print("CASA_PILOTO lote em %s giro=%d° desnível=%.2f m estrada a %.0f m chão %.2f..%.2f" % [c, roundi(rad_to_deg(giro)), melhor.desnivel, melhor.estrada, melhor.base, melhor.topo])
	if gravar:
		d.locais.append(reg)
		var out := FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE)
		out.store_var(d)
		out.close()
		print("CASA_PILOTO gravada (%d locais)" % d.locais.size())
	quit()

func _fora_de_poi(c: Vector2) -> bool:
	for id in L.POIS:
		var poi: Dictionary = L.POIS[id]
		if c.distance_to(L.px(poi.px)) < float(poi.r) + 40.0:
			return false
	return not L.BAIRRO_RECT.grow(40.0).has_point(c)

## Meia extensão (eixos do mundo) do lote com o quintal, para o giro dado.
func _extensao(giro: float) -> Vector2:
	var a := Vector2(MEIA.x + FOLGA.x, MEIA.y + FOLGA.y)
	return Vector2(a.x, a.y) if is_equal_approx(fmod(giro, PI), 0.0) else Vector2(a.y, a.x)

func _avaliar(c: Vector2, giro: float) -> Dictionary:
	var ext := _extensao(giro)
	var base := INF
	var topo := -INF
	# relevo, água, máscara (pisos/ruas), estrada a cada 2 m dentro do lote
	var x := -ext.x
	while x <= ext.x:
		var z := -ext.y
		while z <= ext.y:
			var p := c + Vector2(x, z)
			var hy := _altura(p.x, p.y)
			base = minf(base, hy)
			topo = maxf(topo, hy)
			if topo - base > 1.6 or hy < 2.0:
				return {}
			var k := _vertice(p)
			if estrada[k] > 20 or (rio[k] > -100.0 and hy < rio[k] + 1.5):
				return {}
			var mk := clampi(int(p.y + 1500.0), 0, 2999) * 3000 + clampi(int(p.x + 1500.0), 0, 2999)
			if mascara[mk >> 3] & (1 << (mk & 7)):
				return {}
			z += 2.0
		x += 2.0
	var lote := Rect2(c - ext, ext * 2.0).grow(4.0)
	for cz in range(floori(lote.position.y / 16.0), floori(lote.end.y / 16.0) + 1):
		for cx in range(floori(lote.position.x / 16.0), floori(lote.end.x / 16.0) + 1):
			for a: Vector2 in arvores.get(Vector2i(cx, cz), []):
				if lote.has_point(a):
					return {}
	# estrada mais próxima à frente do lote (o pórtico fica em +Z local)
	var frente := Vector2(0, 1).rotated(-giro)
	var dist := INF
	for s in range(int(MEIA.y + FOLGA.y), 40, 2):
		var p := c + frente * s
		if estrada[_vertice(p)] > 120:
			dist = s - (MEIA.y + FOLGA.y)
			break
	if dist > 30.0:
		return {}
	return {"c": c, "giro": giro, "desnivel": topo - base, "estrada": dist, "base": base, "topo": topo}

func _vertice(p: Vector2) -> int:
	var ix := clampi(roundi((p.x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((p.y + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	return iz * n + ix

func _altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := h[j * n + i]
	var h10 := h[j * n + i + 1]
	var h01 := h[(j + 1) * n + i]
	var h11 := h[(j + 1) * n + i + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)
