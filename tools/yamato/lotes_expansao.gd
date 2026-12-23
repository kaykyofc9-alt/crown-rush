extends RefCounted
## Busca de lotes livres para os bairros e POIs grandes da expansão do mapa Yamatō.
## Livre = sem construção (pisos, paredes), sem estrada, fora d'água, fora dos POIs, do
## Bairro Central e dos lotes já usados. Árvores NÃO impedem (saem do lote depois).
## O lote é alinhado aos eixos (giro 0 ou 90°) e o relevo dele é aplainado depois, por
## isso a nota pune o volume de corte/aterro e premia ficar perto de uma estrada.

const L := preload("res://scripts/yamato/yamato_layout.gd")
const R := preload("res://tools/yamato/raster_mapa.gd")
const DIR := "res://maps/yamato/"
const C := 4.0            # célula da grade de ocupação (m)
const NC := 750           # 3000 / 4

var r: RefCounted
var ocupado := PackedByteArray()   # 1 = construção/estrada/água/POI, 2 = lote reservado
var estrada := PackedByteArray()
var n := L.GRID + 1

func carregar() -> void:
	r = R.new()
	r.carregar(false, true)
	estrada = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	ocupado.resize(NC * NC)
	for cz in NC:
		for cx in NC:
			var x := -1500.0 + (cx + 0.5) * C
			var z := -1500.0 + (cz + 0.5) * C
			var livre := true
			# construção: qualquer face para cima ou parede nos 16 m² da célula
			for o in [Vector2(-1.5, -1.5), Vector2(1.5, -1.5), Vector2(-1.5, 1.5), Vector2(1.5, 1.5), Vector2.ZERO]:
				var i: int = r.celula(x + o.x, z + o.y)
				if r.c_max[i] > -INF or r.m_max[i] > -INF:
					livre = false
					break
			if livre and (r.agua(x, z) or estrada[_vertice(Vector2(x, z))] > 10):
				livre = false
			if not livre:
				ocupado[cz * NC + cx] = 1
	# POIs, Bairro Central e locais existentes
	for id in L.POIS:
		var poi: Dictionary = L.POIS[id]
		_marcar_disco(L.px(poi.px), maxf(float(poi.r), 60.0) + 25.0)
	_marcar_ret(L.BAIRRO_RECT.grow(25.0), 1)
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	for loc in d.locais:
		_marcar_ret((loc.lote as Rect2).grow(10.0), 1)

func _marcar_disco(c: Vector2, raio: float) -> void:
	for cz in range(maxi(int((c.y - raio + 1500.0) / C), 0), mini(int((c.y + raio + 1500.0) / C) + 1, NC)):
		for cx in range(maxi(int((c.x - raio + 1500.0) / C), 0), mini(int((c.x + raio + 1500.0) / C) + 1, NC)):
			if Vector2(-1500.0 + (cx + 0.5) * C, -1500.0 + (cz + 0.5) * C).distance_to(c) < raio:
				ocupado[cz * NC + cx] = 1

func _marcar_ret(ret: Rect2, valor: int) -> void:
	for cz in range(maxi(int((ret.position.y + 1500.0) / C), 0), mini(int((ret.end.y + 1500.0) / C) + 1, NC)):
		for cx in range(maxi(int((ret.position.x + 1500.0) / C), 0), mini(int((ret.end.x + 1500.0) / C) + 1, NC)):
			ocupado[cz * NC + cx] = maxi(ocupado[cz * NC + cx], valor)

func reservar(ret: Rect2) -> void:
	_marcar_ret(ret.grow(30.0), 2)

## Procura o melhor lote de tamanho `tam` (já com margem) para o filtro de bioma.
## bioma: Callable(Vector2) -> float (0..1, quanto o centro combina); costa: exige mar perto.
func achar(tam: Vector2, bioma: Callable, minimo_bioma := 0.6, costa := false, desnivel_max := 9.0) -> Dictionary:
	var melhor := {}
	var nota_melhor := INF
	for giro_i in 2:
		var ext := (tam if giro_i == 0 else Vector2(tam.y, tam.x)) * 0.5
		var gz := -1340.0 + ext.y
		while gz < 1340.0 - ext.y:
			var gx := -1340.0 + ext.x
			while gx < 1340.0 - ext.x:
				var c := Vector2(gx, gz)
				gx += 12.0
				var afinidade: float = bioma.call(c)
				if afinidade < minimo_bioma:
					continue
				var ret := Rect2(c - ext, ext * 2.0)
				if not _ret_livre(ret.grow(6.0)):
					continue
				var info := _relevo(ret)
				if info.desnivel > desnivel_max or info.min < (5.0 if costa else 3.0):
					continue
				var mar := _dist_mar(c, ext) if costa else 0.0
				if costa and mar > 70.0:
					continue
				var via := _dist_estrada(ret)
				var nota: float = info.volume / (ret.get_area()) * 3.0 + info.desnivel * 0.6 + minf(via, 220.0) * 0.02 + (1.0 - afinidade) * 4.0 + mar * 0.05
				if nota < nota_melhor:
					nota_melhor = nota
					melhor = {"c": c, "giro": giro_i * PI * 0.5, "ret": ret, "piso": info.piso, "desnivel": info.desnivel, "estrada": via, "afinidade": afinidade, "nota": nota}
			gz += 12.0
	return melhor

func _ret_livre(ret: Rect2) -> bool:
	var x0 := int((ret.position.x + 1500.0) / C)
	var x1 := int((ret.end.x + 1500.0) / C)
	var z0 := int((ret.position.y + 1500.0) / C)
	var z1 := int((ret.end.y + 1500.0) / C)
	if x0 < 0 or z0 < 0 or x1 >= NC or z1 >= NC:
		return false
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			if ocupado[cz * NC + cx]:
				return false
	return true

## Altura do piso (mediana), desnível e volume de terra a mexer para aplainar.
func _relevo(ret: Rect2) -> Dictionary:
	var hs: Array = []
	var x := ret.position.x
	while x <= ret.end.x:
		var z := ret.position.y
		while z <= ret.end.y:
			hs.append(r.altura(x, z))
			z += 8.0
		x += 8.0
	hs.sort()
	var piso: float = hs[hs.size() / 2]
	var vol := 0.0
	for v in hs:
		vol += absf(v - piso) * 64.0
	return {"piso": piso, "desnivel": hs[-1] - hs[0], "volume": vol, "min": hs[0]}

func _dist_estrada(ret: Rect2) -> float:
	var c := ret.get_center()
	var raio := maxf(ret.size.x, ret.size.y) * 0.5
	for d in range(0, 240, 8):
		for k in 16:
			var p := c + Vector2.from_angle(TAU * k / 16.0) * (raio + d)
			if estrada[_vertice(p)] > 120:
				return float(d)
	return 999.0

func _dist_mar(c: Vector2, ext: Vector2) -> float:
	var raio := maxf(ext.x, ext.y)
	for d in range(0, 120, 6):
		for k in 16:
			var p := c + Vector2.from_angle(TAU * k / 16.0) * (raio + d)
			if r.altura(p.x, p.y) < L.LAKE_LEVEL or (absf(p.x) > 1440.0 or absf(p.y) > 1440.0):
				return float(d)
	return 999.0

func _vertice(p: Vector2) -> int:
	var ix := clampi(roundi((p.x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((p.y + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	return iz * n + ix
