extends Node
## Nada solto no ar: cada peça das construções (de perto e de longe) precisa tocar o chão, ou
## tocar outra que toque. Também confere se cada malha está no próprio ladrilho.
## A versão de longe não desenha pilares e suportes finos (LOD): lá basta a peça coincidir com uma
## construção de perto que esteja apoiada. Lâmpadas de até 0,5 m no alto de torres não contam.
## Uso: godot --headless --path . res://tests/teste_apoio.tscn
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const FOLGA := 0.35        ## distância (m) em que duas peças contam como encostadas
const LAMPADA := 0.5       ## peça solta menor que isto é lâmpada/enfeite, não construção
const NO_CHAO := 0.8       ## base até esta altura do chão conta como apoiada

var _perto := {}           ## grade -> caixas de perto que estão apoiadas

func _ready() -> void:
	var mapa := YamatoMap.new()
	mapa._load_heights()
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var total := 0
	var soltas := 0
	var fora := 0
	for par in [["n", d.tiles], ["f", d.far]]:
		var caixas: Array[AABB] = []
		for t: Vector2i in par[1]:
			var m: Mesh = load(DIR + "construcoes/%s_%02d_%02d.res" % [par[0], t.x, t.y])
			if m.get_surface_count() == 0:
				continue
			var area := Rect2(Vector2(t) * 125.0 - Vector2.ONE * L.MAP_SIZE * 0.5, Vector2.ONE * 125.0).grow(150.0)
			var ab := m.get_aabb()
			if not area.encloses(Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z)):
				fora += 1
				print("FORA %s_%02d_%02d %s" % [par[0], t.x, t.y, ab])
			for s in m.get_surface_count():
				_pecas(m.surface_get_arrays(s), caixas)
		total += caixas.size()
		soltas += _soltas(caixas, mapa, par[0])
	print("APOIO_FIM pecas=%d falhas=%d (fora do ladrilho=%d, grupos soltos=%d)" % [total, fora + soltas, fora, soltas])
	mapa.free()
	get_tree().quit(1 if fora + soltas > 0 else 0)

## Junta triângulos que dividem vértices (pela posição) numa peça e guarda a caixa dela.
func _pecas(arr: Array, saida: Array[AABB]) -> void:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix = arr[Mesh.ARRAY_INDEX]
	var n: int = ix.size() if ix != null else vs.size()
	var pai := PackedInt32Array()
	var de := {}
	var id := PackedInt32Array()
	id.resize(vs.size())
	for i in vs.size():
		var k := vs[i].snapped(Vector3.ONE * 0.01)
		if not de.has(k):
			de[k] = pai.size()
			pai.append(pai.size())
		id[i] = de[k]
	for i in range(0, n - 2, 3):
		var a := _raiz(pai, id[ix[i] if ix != null else i])
		for j in [1, 2]:
			var b := _raiz(pai, id[ix[i + j] if ix != null else i + j])
			pai[b] = a
	var cx := {}
	# só os vértices que algum triângulo usa: peça retirada do mapa deixa pontos sem uso na lista
	for j in n:
		var i: int = ix[j] if ix != null else j
		var r := _raiz(pai, id[i])
		cx[r] = (cx[r] as AABB).expand(vs[i]) if cx.has(r) else AABB(vs[i], Vector3.ZERO)
	for r in cx:
		saida.append(cx[r])

static func _raiz(pai: PackedInt32Array, i: int) -> int:
	while pai[i] != i:
		i = pai[i]
	return i

func _soltas(cx: Array[AABB], mapa: YamatoMap, k: String) -> int:
	# grade de 8 m para achar vizinhas
	var grade := {}
	for i in cx.size():
		var c := cx[i].grow(FOLGA)
		for x in range(floori(c.position.x / 8.0), floori(c.end.x / 8.0) + 1):
			for z in range(floori(c.position.z / 8.0), floori(c.end.z / 8.0) + 1):
				var q := Vector2i(x, z)
				if not grade.has(q):
					grade[q] = []
				(grade[q] as Array).append(i)
	var visto := PackedByteArray()
	visto.resize(cx.size())
	var fila: Array[int] = []
	for i in cx.size():
		var c := cx[i]
		var chao := -INF
		for p in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0.5)]:
			chao = maxf(chao, mapa.height_at(c.position.x + c.size.x * p.x, c.position.z + c.size.z * p.y))
		if c.position.y - chao < NO_CHAO:
			visto[i] = 1
			fila.append(i)
	while not fila.is_empty():
		var i: int = fila.pop_back()
		var c := cx[i].grow(FOLGA)
		for x in range(floori(c.position.x / 8.0), floori(c.end.x / 8.0) + 1):
			for z in range(floori(c.position.z / 8.0), floori(c.end.z / 8.0) + 1):
				for j: int in grade[Vector2i(x, z)]:
					if visto[j] == 0 and c.intersects(cx[j]):
						visto[j] = 1
						fila.append(j)
	if k == "n":
		for q in grade:
			_perto[q] = (grade[q] as Array).filter(func(i: int) -> bool: return visto[i] == 1).map(func(i: int) -> AABB: return cx[i])
	var grupos := {}
	for i in cx.size():
		if visto[i] == 0 and cx[i].get_longest_axis_size() > LAMPADA and not (k == "f" and _tem_perto(cx[i])):
			var q := Vector2i(roundi(cx[i].get_center().x / 20.0), roundi(cx[i].get_center().z / 20.0))
			if not grupos.has(q):
				grupos[q] = [0, cx[i]]
			grupos[q][0] += 1
			grupos[q][1] = (grupos[q][1] as AABB).merge(cx[i])
	for q in grupos:
		var ab: AABB = grupos[q][1]
		print("SOLTO %s: %d peças em (%.0f, %.0f, %.0f) tamanho %s, chão %.1f" % [k, grupos[q][0], ab.get_center().x, ab.position.y, ab.get_center().z, ab.size.snapped(Vector3.ONE * 0.1), mapa.height_at(ab.get_center().x, ab.get_center().z)])
	return grupos.size()

func _tem_perto(caixa: AABB) -> bool:
	var c := caixa.grow(FOLGA)
	for x in range(floori(c.position.x / 8.0), floori(c.end.x / 8.0) + 1):
		for z in range(floori(c.position.z / 8.0), floori(c.end.z / 8.0) + 1):
			for o: AABB in _perto.get(Vector2i(x, z), []):
				if c.intersects(o):
					return true
	return false
