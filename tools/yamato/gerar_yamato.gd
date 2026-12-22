extends SceneTree
## Gerador offline do mapa Yamatō. Salva tudo em res://maps/yamato/ (o jogo só carrega).
## Uso: godot_console --headless --path . --script res://tools/yamato/gerar_yamato.gd -- <etapas>
## Etapas: relevo, vegetacao, construcoes, locais, nav, tudo
## Depois de "construcoes" ou "relevo", rode também (com janela) tools/yamato/gerar_colisao_visual.gd.
const L := preload("res://scripts/yamato/yamato_layout.gd")
const Relevo := preload("res://tools/yamato/gerar_relevo.gd")
const DIR := "res://maps/yamato/"

var relevo: Relevo

func _initialize() -> void:
	var etapas := OS.get_cmdline_user_args()
	if etapas.is_empty():
		etapas = PackedStringArray(["tudo"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + "terreno"))
	var tudo := "tudo" in etapas
	var t0 := Time.get_ticks_msec()
	if tudo or "relevo" in etapas:
		print("Relevo...")
		relevo = Relevo.new()
		relevo.gerar()
		_salvar_relevo()
		_texturas_bioma()
		_previa()
		_etapa("res://tools/yamato/gerar_malhas.gd", [relevo, DIR])
	if tudo or "vegetacao" in etapas:
		print("Vegetação...")
		_etapa("res://tools/yamato/gerar_vegetacao.gd", [DIR])
	if tudo or "construcoes" in etapas:
		print("Construções...")
		_etapa("res://tools/yamato/gerar_construcoes.gd", [DIR])
	if tudo or "construcoes" in etapas or "vegetacao" in etapas or "locais" in etapas:
		_etapa("res://tools/yamato/gerar_locais.gd", [DIR])
	if tudo or "nav" in etapas:
		print("Navegação...")
		_etapa("res://tools/yamato/gerar_nav.gd", [DIR])
	print("Pronto em %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	# A etapa isolada de lotes pode acabar antes do autoload de áudio.
	var sfx := root.get_node_or_null("Sfx")
	var limite := Time.get_ticks_msec() + 5000
	while sfx and sfx.stream("espalhar") == null and Time.get_ticks_msec() < limite:
		await process_frame
	quit()

func _etapa(caminho: String, args: Array) -> void:
	if not FileAccess.file_exists(caminho):
		print("  (etapa ainda não existe: %s)" % caminho)
		return
	var t := Time.get_ticks_msec()
	load(caminho).new().callv("gerar", args)
	print("  %s: %.1f s" % [caminho.get_file(), (Time.get_ticks_msec() - t) / 1000.0])

func _salvar_relevo() -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.WRITE)
	f.store_32(relevo.n)
	f.store_buffer(relevo.h.to_byte_array())
	f.close()
	f = FileAccess.open(DIR + "rio_nivel.bin", FileAccess.WRITE)
	f.store_buffer(relevo.river_level.to_byte_array())
	f.close()
	var extra := {"estradas": [], "pontes": relevo.bridges}
	for r in relevo.road_profiles:
		extra.estradas.append({"pts": r.pts, "width": r.width, "kind": r.kind})
	f = FileAccess.open(DIR + "estradas.dat", FileAccess.WRITE)
	f.store_var(extra)
	f.close()
	f = FileAccess.open(DIR + "splat.bin", FileAccess.WRITE)
	f.store_buffer(relevo.splat)
	f.close()
	f = FileAccess.open(DIR + "estrada_mascara.bin", FileAccess.WRITE)
	f.store_buffer(relevo.road_mask)
	f.close()

## Cores dos biomas (512 px, ~7,8 m/px) lidas pelo shader do terreno: chão e rocha.
func _texturas_bioma() -> void:
	var s := 512
	var chao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rocha := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for j in s:
		for i in s:
			var x := -L.MAP_SIZE * 0.5 + (i + 0.5) * L.MAP_SIZE / s
			var z := -L.MAP_SIZE * 0.5 + (j + 0.5) * L.MAP_SIZE / s
			var w := L.pesos_bioma(x, z)
			var c := Color(0, 0, 0, 0)
			var r := Color(0, 0, 0, 0)
			for b in 8:
				if w[b] <= 0.0:
					continue
				var cc: Color = L.COR_CHAO[b]
				var rc: Color = L.COR_ROCHA[b]
				c += Color(cc.r * cc.a, cc.g * cc.a, cc.b * cc.a, cc.a) * w[b]
				r += Color(rc.r * rc.a, rc.g * rc.a, rc.b * rc.a, rc.a) * w[b]
			# cor guardada "despremultiplicada" (o shader mistura pela força em a)
			if c.a > 0.001:
				c = Color(c.r / c.a, c.g / c.a, c.b / c.a, c.a)
			if r.a > 0.001:
				r = Color(r.r / r.a, r.g / r.a, r.b / r.a, r.a)
			chao.set_pixel(i, j, c)
			rocha.set_pixel(i, j, r)
	chao.save_png(DIR + "bioma_chao.png")
	rocha.save_png(DIR + "bioma_rocha.png")

## Minimapa ilustrado (1024 px): cores de material + sombreamento do relevo.
func _previa() -> void:
	var size := 1024
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var n := relevo.n
	var sun := Vector3(-0.6, 0.75, -0.4).normalized()
	for py in size:
		for px in size:
			var ix := int(px * (n - 1) / float(size - 1))
			var iz := int(py * (n - 1) / float(size - 1))
			var k := iz * n + ix
			var hh := relevo.h[k]
			var x0 := maxi(ix - 1, 0)
			var x1 := mini(ix + 1, n - 1)
			var z0 := maxi(iz - 1, 0)
			var z1 := mini(iz + 1, n - 1)
			var nrm := Vector3((relevo.h[iz * n + x0] - relevo.h[iz * n + x1]) / ((x1 - x0) * L.CELL), 1.0,
				(relevo.h[z0 * n + ix] - relevo.h[z1 * n + ix]) / ((z1 - z0) * L.CELL)).normalized()
			var shade := clampf(nrm.dot(sun) * 1.15, 0.45, 1.15)
			var col: Color
			var water_level := 0.0
			var lake_q := relevo.lake_q(Vector2(Relevo.world_of(ix), Relevo.world_of(iz)))
			if lake_q < 1.02:
				water_level = L.LAKE_LEVEL
			if relevo.river_level[k] > -100.0:
				water_level = maxf(water_level, relevo.river_level[k])
			if hh < water_level - 0.05:
				var depth := clampf((water_level - hh) / 12.0, 0.0, 1.0)
				if relevo.river_level[k] > -100.0 and lake_q >= 1.02:
					depth = maxf(depth, 0.45)   # rio: azul bem visível no minimapa
				col = Color("5fc9e0").lerp(Color("1d5f96"), depth)
				if depth < 0.12:
					col = col.lerp(Color("d9f4f5"), 0.5)
			else:
				var s := k * 4
				col = Color("6fae45").lerp(Color("8cc357"), clampf(relevo.detail.get_noise_2d(ix * 7.0, iz * 7.0) * 0.5 + 0.5, 0, 1))
				var wb := L.pesos_bioma(Relevo.world_of(ix), Relevo.world_of(iz))
				for b in range(1, 8):
					var cb: Color = L.COR_CHAO[b]
					col = col.lerp(Color(cb.r, cb.g, cb.b), wb[b] * cb.a)
				col = col.lerp(Color("e8d7a4"), relevo.splat[s] / 255.0)
				col = col.lerp(Color("8a8378"), relevo.splat[s + 1] / 255.0)
				col = col.lerp(Color("f3f6fa"), relevo.splat[s + 2] / 255.0)
				col = col.lerp(Color("b08a5c"), relevo.splat[s + 3] / 255.0)
				col = col * shade
				var rm := relevo.road_mask[k]
				if rm > 200:
					col = Color("55585e")
			img.set_pixel(px, py, col)
	img.save_png(DIR + "minimapa.png")
