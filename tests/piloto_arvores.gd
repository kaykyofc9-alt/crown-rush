extends Node3D
## Floresta piloto da vegetação V2 no próprio Yamatō (sol, céu e relevo do jogo), com a V1 ao lado.
## A vegetação do mapa é escondida; as árvores daqui são MultiMesh como no jogo.
## Fotos: árvore inteira, tronco, galhos, folhas, LODs, V1×V2, floresta e vista aérea.
## Mede também a floresta V1 × V2 (mesmas posições, mesma câmera): ms/quadro, draw calls, triângulos.
## Uso: godot --path . res://tests/piloto_arvores.tscn -- <pasta>
const V1 := preload("res://scripts/yamato/vegetacao_yamato.gd")
const V2 := preload("res://scripts/yamato/vegetacao_v2.gd")
const PILOTO := [["folhosa", "folhosa"], ["sakura", "sakura"], ["pinheiro", "pinheiro"], ["palmeira", "palmeira"],
	["outono", "folhosa"], ["pinheiro_neve", "pinheiro_neve"], ["arvore_morta", "arvore_morta"]]
var mapa: YamatoMap
var cam: Camera3D
var pasta := ""
var base := Vector3.ZERO
var mats2: Dictionary
var mat1: ShaderMaterial
var _temp: Array[Node] = []

func _ready() -> void:
	pasta = OS.get_cmdline_user_args()[0]
	get_window().size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	mapa = YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 2)
	cam = Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	cam.fov = 55
	cam.far = 2500
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 2)
	mapa._content.vegetacao.visible = false
	mats2 = V2.materiais(1.0)
	mat1 = ShaderMaterial.new()
	mat1.shader = preload("res://scripts/yamato/vegetacao.gdshader")
	mat1.set_shader_parameter("vento", 1.0)
	base = _achar_clareira()
	print("CLAREIRA ", base)
	await _fileira()
	await _floresta()
	print("PILOTO_FIM")
	get_tree().quit()

## Lugar plano, seco e longe de construções para a fileira e a floresta.
func _achar_clareira() -> Vector3:
	var melhor := Vector3.ZERO
	var nota := INF
	var locais: Array = mapa._content.construcoes.locais
	for gz in range(-20, 21):
		for gx in range(-20, 21):
			var c := Vector2(gx * 60.0, gz * 60.0)
			var h0 := mapa.height_at(c.x, c.y)
			if h0 < 8.0:
				continue
			var lo := h0
			var hi := h0
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					var h := mapa.height_at(c.x + dx * 40.0, c.y + dz * 40.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if lo < 6.0:
				continue
			var perto := false
			for l in locais:
				if Vector2(l.global_position.x, l.global_position.z).distance_to(c) < 170.0:
					perto = true
					break
			if perto:
				continue
			if hi - lo < nota:
				nota = hi - lo
				melhor = Vector3(c.x, h0, c.y)
	return melhor

func _no_chao(x: float, z: float) -> Vector3:
	return Vector3(x, mapa.height_at(x, z) - 0.05, z)

func _mm(m: Mesh, xfs: Array, mat_v1: bool) -> MultiMeshInstance3D:
	if mat_v1:
		m.surface_set_material(0, mat1)
	else:
		V2.aplicar(m, mats2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, Color(0.5, 0.5, 0.5, fposmod(i * 0.37, 1.0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	_temp.append(mmi)
	return mmi

func _limpar() -> void:
	for n in _temp:
		n.queue_free()
	_temp.clear()

func _foto(nome: String, de: Vector3, para: Vector3, fov := 55.0) -> void:
	cam.fov = fov
	cam.global_position = de
	cam.look_at(para)
	mapa.update_streaming(de)
	for k in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, nome])

func _fileira() -> void:
	var passo := 20.0
	for i in PILOTO.size():
		var x := base.x + (i - 3) * passo
		var p2 := _no_chao(x, base.z)
		var p1 := _no_chao(x, base.z + 28.0)
		_mm(V2.malha(PILOTO[i][0], 0, 0), [Transform3D(Basis(), p2)], false)
		_mm(load("res://maps/yamato/veg/%s_perto.res" % PILOTO[i][1]).duplicate(), [Transform3D(Basis(), p1)], true)
		# LODs 0..3 lado a lado, atrás da fileira
		for lod in 4:
			_mm(V2.malha(PILOTO[i][0], lod, 0), [Transform3D(Basis(), _no_chao(x + (lod - 1.5) * 4.6, base.z - 34.0))], false)
	mapa.preload_around(base)
	for k in 20:
		mapa.update_streaming(base + Vector3(0, 2, 0))
		await get_tree().process_frame
	for i in PILOTO.size():
		var nome: String = PILOTO[i][0]
		var p := _no_chao(base.x + (i - 3) * passo, base.z)
		var alto := 4.5 if not nome.begins_with("pinheiro") else 5.5
		await _foto(nome + "_inteira", p + Vector3(9.5, 3.2, 11.0), p + Vector3(0, alto, 0))
		await _foto(nome + "_tronco", p + Vector3(2.2, 1.4, 2.4), p + Vector3(0, 1.0, 0))
		await _foto(nome + "_galhos", p + Vector3(1.6, 1.2, 1.9), p + Vector3(0, 5.5, 0), 70.0)
		await _foto(nome + "_folhas", p + Vector3(3.4, alto + 1.0, 3.4), p + Vector3(0.6, alto + 0.6, 0.6))
		var p1 := _no_chao(p.x, base.z + 28.0)
		await _foto(nome + "_v1_v2", (p + p1) * 0.5 + Vector3(24.0, 4.0, 0), (p + p1) * 0.5 + Vector3(0, 4.0, 0), 60.0)
		var pl := _no_chao(p.x, base.z - 34.0)
		await _foto(nome + "_lods", pl + Vector3(0, 4.5, 15.0), pl + Vector3(0, 3.5, 0), 60.0)
		print("FOTO ", nome)
	_limpar()

## Floresta mista de 240 árvores: LOD por distância da câmera (30/80/180 m) como no jogo,
## e a mesma floresta com a V1 (perto < raio do detalhe, longe além) para comparar.
func _floresta() -> void:
	var c := base  # a fileira já foi removida
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var itens: Array = []
	var esp := ["folhosa", "folhosa", "pinheiro", "sakura", "conifera", "folhosa"]
	for k in 240:
		var p := _no_chao(c.x + rng.randf_range(-80, 80), c.z + rng.randf_range(-80, 80))
		itens.append([esp[k % esp.size()], rng.randi() % V2.VARIANTES, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.15)), p)])
	var vistas := [["floresta_dentro", c + Vector3(-6, 1.7, 40), c + Vector3(10, 4.0, 0)],
		["floresta_borda", c + Vector3(0, 8, 130), c + Vector3(0, 4, 0)],
		["floresta_aerea", c + Vector3(-90, 120, 140), c]]
	var tabela: Array[String] = []
	for vista in vistas:
		for versao in [1, 2]:
			_limpar()
			var grupos := {}
			for it in itens:
				var xf: Transform3D = it[2]
				var d := (vista[1] as Vector3).distance_to(xf.origin)
				var chave := ""
				if versao == 2:
					var lod := 0 if d < 30.0 else (1 if d < 80.0 else (2 if d < 180.0 else 3))
					chave = "%s|%d|%d" % [it[0], it[1], lod]
				else:
					chave = "%s|%s" % [it[0], "perto" if d < 110.0 else "longe"]
				if not grupos.has(chave):
					grupos[chave] = []
				grupos[chave].append(xf)
			for chave in grupos:
				var partes: PackedStringArray = chave.split("|")
				var m: Mesh
				if versao == 2:
					m = load(V2.DIR + "%s_v%s_l%s.res" % [partes[0], partes[1], partes[2]]).duplicate()
				else:
					m = load("res://maps/yamato/veg/%s_%s.res" % [partes[0], partes[1]]).duplicate()
				_mm(m, grupos[chave], versao == 1)
			await _foto("%s_v%d" % [vista[0], versao], vista[1], vista[2], 60.0)
			# medida: 90 quadros parados na mesma câmera
			for k in 20:
				await get_tree().process_frame
			var t0 := Time.get_ticks_usec()
			var draws := 0
			var prims := 0
			for k in 90:
				await get_tree().process_frame
				draws = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				prims = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var ms := (Time.get_ticks_usec() - t0) / 90000.0
			tabela.append("MEDIDA %-16s V%d  %.2f ms/quadro  draw=%d  prim=%d  vram=%d MB" % [vista[0], versao, ms, draws, prims,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
	for linha in tabela:
		print(linha)
	_limpar()
