extends RefCounted
## Espalha a vegetação do Yamatō e salva as malhas das espécies.
## Saída: veg/<especie>_perto.res, veg/<especie>_longe.res e vegetacao.dat:
##   {especie: PackedFloat32Array [x, y, z, giro, escala, tom] por instância}
const L := preload("res://scripts/yamato/yamato_layout.gd")
const Veg := preload("res://scripts/yamato/vegetacao_yamato.gd")

var n := L.GRID + 1
var h := PackedFloat32Array()
var splat := PackedByteArray()
var road := PackedByteArray()
var river := PackedFloat32Array()
var floresta := FastNoiseLite.new()
var mancha := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()

func gerar(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir + "veg"))
	for e in Veg.ESPECIES:
		ResourceSaver.save(Veg.malha(e, false), dir + "veg/%s_perto.res" % e, ResourceSaver.FLAG_COMPRESS)
		ResourceSaver.save(Veg.malha(e, true), dir + "veg/%s_longe.res" % e, ResourceSaver.FLAG_COMPRESS)
	_carregar(dir)
	floresta.seed = 9
	floresta.frequency = 1.0 / 420.0
	floresta.fractal_octaves = 3
	mancha.seed = 31
	mancha.frequency = 1.0 / 160.0
	rng.seed = 2024
	var out := {}
	for e in Veg.ESPECIES:
		out[e] = PackedFloat32Array()
	var passo := 8.5
	var x := -L.MAP_SIZE * 0.5 + 4.0
	while x < L.MAP_SIZE * 0.5 - 4.0:
		var z := -L.MAP_SIZE * 0.5 + 4.0
		while z < L.MAP_SIZE * 0.5 - 4.0:
			var px := x + rng.randf_range(-passo * 0.45, passo * 0.45)
			var pz := z + rng.randf_range(-passo * 0.45, passo * 0.45)
			var e := _escolher(px, pz)
			if e != "":
				var y := _altura(px, pz)
				var esc := rng.randf_range(0.8, 1.25)
				var tom := rng.randf()
				if e in ["arbusto", "flores", "arbusto_seco"]:
					esc = rng.randf_range(0.7, 1.4)
				elif e == "pedra" or e.begins_with("rocha"):
					esc = rng.randf_range(0.5, 2.2) if e == "pedra" else rng.randf_range(0.8, 1.5)
					y -= (0.3 if e == "pedra" else 0.45) * esc
					tom = L.bioma_dominante(px, pz) + rng.randf() * 0.99   # tinta por bioma
				out[e].append_array([px, y - 0.1, pz, rng.randf() * TAU, esc, tom])
			z += passo
		x += passo
	# marcos gigantes
	for c in L.SAKURAS_COLOSSAIS:
		var q := L.px(c)
		out["sakura_colossal"].append_array([q.x, _altura(q.x, q.y) - 0.3, q.y, rng.randf() * TAU, rng.randf_range(1.6, 1.9), rng.randf()])   # ~42–50 m
	for rc in L.ROCHAS_COLOSSAIS:
		var q := L.px(rc[0])
		out["rocha_colossal"].append_array([q.x, _altura(q.x, q.y) - 1.0, q.y, rng.randf() * TAU, float(rc[1]) * 1.3,
			L.bioma_dominante(q.x, q.y) + rng.randf() * 0.99])
	var total := 0
	for e in out:
		print("    %s: %d" % [e, out[e].size() / 6])
		total += out[e].size() / 6
	print("    vegetação total: %d" % total)
	var f := FileAccess.open(dir + "vegetacao.dat", FileAccess.WRITE)
	f.store_var(out)
	f.close()

func _carregar(dir: String) -> void:
	var f := FileAccess.open(dir + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	splat = FileAccess.get_file_as_bytes(dir + "splat.bin")
	road = FileAccess.get_file_as_bytes(dir + "estrada_mascara.bin")
	river = FileAccess.get_file_as_bytes(dir + "rio_nivel.bin").to_float32_array()

func _k(x: float, z: float) -> int:
	var ix := clampi(int((x + L.MAP_SIZE * 0.5) / L.CELL + 0.5), 0, n - 1)
	var iz := clampi(int((z + L.MAP_SIZE * 0.5) / L.CELL + 0.5), 0, n - 1)
	return iz * n + ix

func _altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(h[iz * n + ix], h[iz * n + ix + 1], tx), lerpf(h[(iz + 1) * n + ix], h[(iz + 1) * n + ix + 1], tx), tz)

## Espécie por bioma: sorteia o bioma pelo peso do ponto (transição gradual, sem linha)
## e usa a tabela dele. Planície = regras originais.
func _escolher(x: float, z: float) -> String:
	var p := Vector2(x, z)
	for c in L.SAKURAS_COLOSSAIS:
		if p.distance_to(L.px(c)) < 45.0:   # clareira em volta da sakura colossal
			return ""
	for rc in L.ROCHAS_COLOSSAIS:
		if p.distance_to(L.px(rc[0])) < 14.0 * float(rc[1]):
			return ""
	for lg in L.LAGOS_GELO:
		if p.distance_to(L.px(lg[0])) < float(lg[1]) + 5.0:
			return ""
	if p.distance_to(L.px(L.VULCAO_PX)) < L.VULCAO.w * 1.4:
		return ""
	var w := L.pesos_bioma(x, z)
	var sorteio := rng.randf()
	var b := 0
	for i in 8:
		sorteio -= w[i]
		if sorteio <= 0.0:
			b = i
			break
	if b == L.B_PLANICIE:
		var e0 := _escolher_planicie(x, z)
		if e0 == "" and rng.randf() < 0.012:
			e0 = "rocha_media" if rng.randf() < 0.75 else "rocha_grande"
			if not _livre(x, z):
				e0 = ""
		elif e0 == "" and rng.randf() < 0.01 and _livre(x, z):
			e0 = "flores"
		return e0
	if not _livre(x, z):
		return ""
	var hh := _altura(x, z)
	if b == L.B_PANTANO and hh < L.BREJO_NIVEL + 0.08 and p.distance_to(L.px(L.BREJO_PX)) < L.BREJO_RAIO:
		return ""   # dentro da poça
	var r := rng.randf()
	var tab: Array = TABELA_BIOMA[b]
	if r > float(tab[0]):
		return ""
	var e := rng.randf()
	for par in tab[1]:
		e -= float(par[1])
		if e <= 0.0:
			return par[0]
	return ""

## Por bioma: [densidade, [[espécie, chance]...]].
const TABELA_BIOMA := [
	[0.0, []],
	[0.3, [["pinheiro_neve", 0.78], ["conifera", 0.1], ["rocha_media", 0.08], ["rocha_grande", 0.04]]],
	[0.07, [["cacto", 0.38], ["arbusto_seco", 0.42], ["rocha_media", 0.13], ["rocha_grande", 0.05], ["palmeira", 0.02]]],
	[0.62, [["folhosa", 0.5], ["conifera", 0.18], ["pinheiro", 0.1], ["arbusto", 0.14], ["rocha_media", 0.05], ["cogumelo", 0.03]]],
	[0.32, [["salgueiro", 0.42], ["arvore_morta", 0.24], ["cogumelo", 0.08], ["arbusto", 0.22], ["rocha_media", 0.04]]],
	[0.36, [["arvore_mistica", 0.55], ["cogumelo", 0.22], ["flores", 0.1], ["rocha_media", 0.1], ["rocha_grande", 0.03]]],
	[0.06, [["arvore_morta", 0.55], ["rocha_media", 0.3], ["rocha_grande", 0.15]]],
	[0.3, [["flores", 0.62], ["sakura", 0.2], ["arbusto", 0.1], ["folhosa", 0.08]]],
]

## Fora de estrada, rio, lago e do miolo das vilas.
func _livre(x: float, z: float) -> bool:
	var hh := _altura(x, z)
	if hh < 1.0:
		return false
	var k := _k(x, z)
	if road[k] > 0 or river[k] > -100.0:
		return false
	for o in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
		if road[_k(x + o.x, z + o.y)] > 0:
			return false
	var dl := Vector2(x, z) - L.px(L.LAKE_PX)
	if sqrt(pow(dl.x / L.LAKE_RX, 2.0) + pow(dl.y / L.LAKE_RZ, 2.0)) < 1.08:
		return false
	for id in L.POIS:
		var pp: Dictionary = L.POIS[id]
		if pp.r > 0.0 and not pp.has("forma") and Vector2(x, z).distance_to(L.px(pp.px)) < pp.r * 0.95:
			return false
	if L.no_bairro(x, z, 10.0):
		return false
	return true

## Regras originais (planície): florestas em manchas, cerejeiras perto das vilas.
func _escolher_planicie(x: float, z: float) -> String:
	var hh := _altura(x, z)
	if hh < 1.0:
		return ""
	var k := _k(x, z)
	if road[k] > 0 or river[k] > -100.0:
		return ""
	# vizinhos da estrada (margem de 6 m)
	for o in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
		if road[_k(x + o.x, z + o.y)] > 0:
			return ""
	var lake := L.px(L.LAKE_PX)
	var dl := Vector2(x, z) - lake
	var lq := sqrt(pow(dl.x / L.LAKE_RX, 2.0) + pow(dl.y / L.LAKE_RZ, 2.0))
	if lq < 1.08:
		return ""
	var areia := splat[k * 4] / 255.0
	var rocha := splat[k * 4 + 1] / 255.0
	var neve := splat[k * 4 + 2] / 255.0
	if neve > 0.3:
		return ""
	# miolo dos pontos de interesse fica livre (as construções e os enfeites vêm depois)
	if L.no_bairro(x, z, 10.0):
		return ""
	var perto_vila := 0.0
	for id in L.POIS:
		var p: Dictionary = L.POIS[id]
		if p.r <= 0.0 or p.has("forma"):
			continue
		var d := Vector2(x, z).distance_to(L.px(p.px))
		if d < p.r * 0.95:
			return ""
		perto_vila = maxf(perto_vila, 1.0 - smoothstep(p.r, p.r + 160.0, d))
	var f := floresta.get_noise_2d(x, z) * 0.5 + 0.5
	var m := mancha.get_noise_2d(x, z) * 0.5 + 0.5
	var r := rng.randf()
	if rocha > 0.5:
		return "pedra" if r < 0.12 else ""
	if areia > 0.5:
		return "pinheiro" if r < 0.06 else ""
	# densidade: floresta em manchas grandes; campo aberto ralo
	var dens := lerpf(0.07, 0.5, smoothstep(0.46, 0.66, f))
	if hh > 30.0 and hh < 110.0 and Vector2(x, z).distance_to(L.px(L.FUJI_PX)) < L.FUJI_RADIUS + 150.0:
		dens = maxf(dens, 0.4)
	if r > dens:
		if r < dens + 0.025:
			return "arbusto"
		return "pedra" if rng.randf() < 0.004 else ""
	var e := rng.randf()
	if hh > 70.0:
		return "conifera"
	if hh > 35.0:
		return "conifera" if e < 0.65 else "pinheiro"
	if m > 0.7 and hh < 40.0:
		return "bambu"
	if perto_vila > 0.2 and e < 0.45 * perto_vila + 0.05:
		return "sakura"
	if e < 0.08:
		return "sakura"
	if e < 0.2:
		return "pinheiro"
	if e < 0.3:
		return "arbusto"
	return "folhosa"
