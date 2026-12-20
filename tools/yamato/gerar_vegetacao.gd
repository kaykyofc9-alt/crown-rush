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
				if e == "arbusto":
					esc = rng.randf_range(0.7, 1.4)
				elif e == "pedra":
					esc = rng.randf_range(0.5, 2.2)
					y -= 0.3 * esc
				out[e].append_array([px, y - 0.1, pz, rng.randf() * TAU, esc, rng.randf()])
			z += passo
		x += passo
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

## Espécie para o ponto (ou "" = nada). As regras seguem a imagem de referência:
## florestas densas a oeste e no pé do Fuji, cerejeiras perto das vilas e do lago.
func _escolher(x: float, z: float) -> String:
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
	var perto_vila := 0.0
	for id in L.POIS:
		var p: Dictionary = L.POIS[id]
		if p.r <= 0.0:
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
