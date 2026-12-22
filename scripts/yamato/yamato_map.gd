class_name YamatoMap
extends GameMap
## Mapa Yamatō (4 × 4 km). Tudo vem pronto de res://maps/yamato/ (tools/yamato/gerar_yamato.gd).
## Carregamento por blocos: blocos de 1 km mostram uma malha simplificada de longe; perto da
## câmera, os 16 blocos de 250 m (terreno + estradas + vegetação + detalhes) são carregados
## em segundo plano e trocados quando ficam prontos.
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const BLOCKS := int(L.MAP_SIZE / 1000.0)
const BLOCK_SIZE := 1000.0
## Distância (m) em que um bloco de 1 km troca para o detalhe, por qualidade (Baixo..Ultra).
const NEAR_DIST := [260.0, 380.0, 520.0, 700.0]
## Acima desta altura do chão a câmera só vê os blocos distantes (nave, queda).
const HIGH_CAMERA := 240.0

var quality := 1
var _n := 0
var _h := PackedFloat32Array()
var _mat_terreno: ShaderMaterial
var _mat_estrada: ShaderMaterial
var _mat_agua: ShaderMaterial
var _ruido: Texture2D
var _far: Array = []         # MeshInstance3D por bloco de 1 km
var _near_nodes: Array = []  # Node3D por bloco de 1 km (filhos = blocos de 250 m)
var _near_state: Array = []  # 0 = longe, 1 = carregando, 2 = perto
var _pending: Dictionary = {} # caminho -> [bloco, cx, cz]
var _em_carga := {}
var _falhou := {}
# Distribuir o envio à GPU durante a descida. O streaming de edifícios
# também envia uma malha por quadro e tem sua própria fila de leitura.
const CARGAS_SIMULTANEAS := 2
const MALHAS_POR_QUADRO := 1
var _timer := 0.0
var _content: YamatoContent

func build(_rules: MatchConfig, _seed_value: int, p_quality: int) -> void:
	# (as construções e o loot do Yamatō são fixos; a semente só varia o loot solto)
	map_name = "Yamatō"
	quality = clampi(p_quality, 0, 3)
	_load_heights()
	_ruido = load(DIR + "ruido.png")
	_make_materials()
	_collision()
	_far_blocks()
	_water()
	_extras_bioma()
	_clouds()
	for id in L.POIS:
		var p: Dictionary = L.POIS[id]
		var c := L.px(p.px)
		village_info.append({"name": p.name, "pos": Vector3(c.x, height_at(c.x, c.y), c.y),
			"radius": 600.0 if id == "fuji" else maxf(p.r, 120.0), "id": id})
	_content = YamatoContent.new()
	add_child(_content)
	_content.setup(self, quality)
	for cena in _content.construcoes.locais:
		village_info.append({"name":cena.registro.nome, "pos":cena.global_position,
			"radius":36.0, "id":cena.tipo})
	loot_points = _content.loot_points.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed_value
	for k in _rules.loot_wild:
		loot_points.append(random_land_point(rng, _rules.island_radius))

func vagas_veiculos() -> Array[Transform3D]:
	return _content.vagas_veiculos

func golpear(collider: Object, forma: int, ponto: Vector3, dano: float) -> Dictionary:
	return _content.golpear(collider, forma, ponto, dano)

func consultar(collider: Object, forma: int) -> Dictionary:
	return _content.consultar(collider, forma)

# ---------------------------------------------------------------- alturas
func _load_heights() -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	_n = f.get_32()
	_h = f.get_buffer(_n * _n * 4).to_float32_array()

func height_at(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, _n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, _n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := _h[j * _n + i]
	var h10 := _h[j * _n + i + 1]
	var h01 := _h[(j + 1) * _n + i]
	var h11 := _h[(j + 1) * _n + i + 1]
	# Mesma diagonal dos triângulos da malha (a+1, a+m).
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

## Região mais "dentro" (distância relativa ao raio); fora de todas = nome do mapa.
func region_name(pos: Vector3) -> String:
	var melhor := map_name
	var menor := 1.15
	for v in village_info:
		var p: Vector3 = v.pos
		var r := Vector2(pos.x, pos.z).distance_to(Vector2(p.x, p.z)) / float(v.radius)
		if r < menor:
			menor = r
			melhor = v.name
	return melhor

func is_land(x: float, z: float) -> bool:
	if height_at(x, z) < 1.2:
		return false
	return not _content or not _content.is_water(x, z)

func random_land_point(rng: RandomNumberGenerator, max_r := 230.0) -> Vector3:
	var lim := minf(max_r, L.MAP_SIZE * 0.47)
	for k in 60:
		var x := rng.randf_range(-lim, lim)
		var z := rng.randf_range(-lim, lim)
		if Vector2(x, z).length() <= max_r and is_land(x, z) and height_at(x, z) < 150.0 and not _lote_reservado(Vector2(x, z)):
			return Vector3(x, height_at(x, z), z)
	var c: Vector3 = village_info[0].pos
	return c

func _lote_reservado(p: Vector2) -> bool:
	for cena in _content.construcoes.locais:
		if cena.registro.lote.grow(10.0).has_point(p):
			return true
	return false

func rota_local(inicio: Vector3, fim: Vector3, loot: bool) -> PackedVector3Array:
	for cena in _content.construcoes.locais:
		var r: Rect2 = cena.registro.lote
		if not r.has_point(Vector2(inicio.x, inicio.z)) and not (loot and r.has_point(Vector2(fim.x, fim.z))):
			continue
		var pontos: PackedVector3Array = cena.rotas.caminho(cena.to_local(inicio), cena.to_local(fim), loot)
		if not pontos.is_empty():
			return cena.global_transform * pontos
	return PackedVector3Array()

# ---------------------------------------------------------------- biomas (gelo, brejo, lava)
const PISO_NORMAL := 0
const PISO_GELO := 1
const PISO_LAVA := 2
var _lava_c := Vector3.INF

## Lagos congelados (discos de gelo), água rasa do brejo e lava na cratera do vulcão.
## Poucas malhas simples e sem luz dinâmica (celular).
func _extras_bioma() -> void:
	var gelo := StandardMaterial3D.new()
	gelo.albedo_color = Color(0.74, 0.92, 1.0)
	gelo.roughness = 0.06
	gelo.metallic_specular = 0.9
	gelo.rim_enabled = true
	gelo.rim = 0.4
	for lg in L.LAGOS_GELO:
		var c := L.px(lg[0])
		var cm := CylinderMesh.new()
		cm.top_radius = lg[1]
		cm.bottom_radius = lg[1]
		cm.height = 0.12
		cm.radial_segments = 40
		cm.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = gelo
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(c.x, height_at(c.x, c.y) + 0.02, c.y)
		mi.name = "LagoGelo"
		add_child(mi)
	# água rasa e turva do brejo (mesmo shader da água, cores de pântano)
	var bc := L.px(L.BREJO_PX)
	var am := _mat_agua.duplicate() as ShaderMaterial
	am.set_shader_parameter("raso", Color(0.30, 0.40, 0.22))
	am.set_shader_parameter("medio", Color(0.20, 0.30, 0.17))
	am.set_shader_parameter("fundo", Color(0.13, 0.20, 0.12))
	am.set_shader_parameter("espuma", Color(0.45, 0.52, 0.34))
	var pm := CylinderMesh.new()
	pm.top_radius = L.BREJO_RAIO
	pm.bottom_radius = L.BREJO_RAIO
	pm.height = 0.02
	pm.radial_segments = 48
	pm.rings = 1
	var brejo := MeshInstance3D.new()
	brejo.mesh = pm
	brejo.material_override = am
	brejo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brejo.position = Vector3(bc.x, L.BREJO_NIVEL, bc.y)
	brejo.name = "Brejo"
	add_child(brejo)
	# lava no fundo da cratera
	var vc := L.px(L.VULCAO_PX)
	# lago de lava cobre o fundo todo: nível do ponto mais alto do fundo da cratera
	var fundo := height_at(vc.x, vc.y)
	for k in 12:
		var a := k * TAU / 12.0
		for rr in [6.0, 12.0, 18.0]:
			fundo = maxf(fundo, height_at(vc.x + cos(a) * rr, vc.y + sin(a) * rr))
	fundo -= 1.0
	var lava := StandardMaterial3D.new()
	lava.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lava.albedo_color = Color(1.0, 0.42, 0.08)
	var lm := CylinderMesh.new()
	lm.top_radius = L.VULCAO.w * 0.8
	lm.bottom_radius = L.VULCAO.w * 0.8
	lm.height = 0.1
	lm.radial_segments = 32
	var lmi := MeshInstance3D.new()
	lmi.mesh = lm
	lmi.material_override = lava
	lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lava_c = Vector3(vc.x, fundo + 1.6, vc.y)
	lmi.position = _lava_c
	lmi.name = "Lava"
	add_child(lmi)

## Tipo de chão especial sob o ponto (gelo escorrega; lava queima).
func piso_especial(p: Vector3) -> int:
	for lg in L.LAGOS_GELO:
		var c := L.px(lg[0])
		if Vector2(p.x, p.z).distance_squared_to(c) < float(lg[1]) * float(lg[1]):
			return PISO_GELO
	if _lava_c != Vector3.INF and p.y < _lava_c.y + 1.2 and Vector2(p.x, p.z).distance_to(Vector2(_lava_c.x, _lava_c.z)) < L.VULCAO.w * 0.85:
		return PISO_LAVA
	return PISO_NORMAL

# ---------------------------------------------------------------- materiais
func _make_materials() -> void:
	_mat_terreno = ShaderMaterial.new()
	_mat_terreno.shader = load("res://shaders/yamato_terreno.gdshader")
	_mat_terreno.set_shader_parameter("ruido", _ruido)
	_mat_terreno.set_shader_parameter("detalhe", 0.6 if quality == 0 else 1.0)
	_mat_terreno.set_shader_parameter("tamanho_mapa", L.MAP_SIZE)
	for nome in ["bioma_chao", "bioma_rocha"]:
		if ResourceLoader.exists(DIR + nome + ".png"):
			_mat_terreno.set_shader_parameter(nome, load(DIR + nome + ".png"))
	_mat_estrada = ShaderMaterial.new()
	_mat_estrada.shader = load("res://shaders/yamato_estrada.gdshader")
	_mat_estrada.set_shader_parameter("ruido", _ruido)
	_mat_agua = ShaderMaterial.new()
	_mat_agua.shader = load("res://shaders/yamato_agua.gdshader")
	_mat_agua.set_shader_parameter("ruido", _ruido)
	_mat_agua.set_shader_parameter("alturas", load(DIR + "alturas_tex.res"))
	_mat_agua.set_shader_parameter("tamanho_mapa", L.MAP_SIZE)
	_mat_agua.set_shader_parameter("ondas", 0.0 if quality == 0 else 0.25)

func _apply_materials(mi: MeshInstance3D) -> void:
	var m := mi.mesh
	for s in m.get_surface_count():
		mi.set_surface_override_material(s, _mat_estrada if m.surface_get_name(s) == "estrada" else _mat_terreno)

# ---------------------------------------------------------------- colisão do relevo
func _collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Relevo"
	body.collision_layer = 1
	add_child(body)
	var shape := HeightMapShape3D.new()
	shape.map_width = _n
	shape.map_depth = _n
	# HeightMapShape usa 1 unidade por célula: alturas divididas pela escala uniforme.
	var scaled := _h.duplicate()
	for i in scaled.size():
		scaled[i] /= L.CELL
	shape.map_data = scaled
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3.ONE * L.CELL
	body.add_child(cs)
	# O asfalto fica de 0,1 m até ~0,9 m acima do relevo (sobe até o canto mais alto de
	# cada célula para o relevo não furar a estrada). Sem colisão própria o pé afundava
	# no asfalto. Todas as estradas (~5 mil triângulos) ficam carregadas desde o início.
	# (caminhos fixos por setor: listar pasta dentro do APK não é confiável)
	for cz in L.CHUNKS:
		for cx in L.CHUNKS:
			var caminho := DIR + "colisao/e_%02d_%02d.res" % [cx, cz]
			if ResourceLoader.exists(caminho):
				var ce := CollisionShape3D.new()
				ce.shape = load(caminho)
				body.add_child(ce)

# ---------------------------------------------------------------- blocos
func _far_blocks() -> void:
	for bz in BLOCKS:
		for bx in BLOCKS:
			var mi := MeshInstance3D.new()
			mi.name = "Longe_%d_%d" % [bx, bz]
			mi.mesh = load(DIR + "terreno/b_%d_%d.res" % [bx, bz])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_apply_materials(mi)
			add_child(mi)
			_far.append(mi)
			mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # terreno parado
			var near := Node3D.new()
			near.name = "Perto_%d_%d" % [bx, bz]
			near.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			near.visible = false
			add_child(near)
			_near_nodes.append(near)
			_near_state.append(0)

func _block_rect(b: int) -> Rect2:
	var bx := b % BLOCKS
	var bz := b / BLOCKS
	return Rect2(-L.MAP_SIZE * 0.5 + bx * BLOCK_SIZE, -L.MAP_SIZE * 0.5 + bz * BLOCK_SIZE, BLOCK_SIZE, BLOCK_SIZE)

func update_streaming(cam: Vector3) -> void:
	_poll_pending()
	if _content.construcoes.pending():
		_content.construcoes._poll(1)
	_timer -= get_process_delta_time()
	if _timer > 0.0:
		return
	_timer = 0.2
	var high := cam.y - height_at(cam.x, cam.z) > HIGH_CAMERA
	var near_d: float = NEAR_DIST[quality]
	for b in _far.size():
		var rect := _block_rect(b)
		var p := Vector2(cam.x, cam.z)
		var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
		var want_near := not high and p.distance_to(q) < near_d
		if want_near and _near_state[b] == 0:
			_request_block(b)
		elif not want_near and _near_state[b] == 2 and p.distance_to(q) > near_d + 80.0 or (high and _near_state[b] == 2):
			_unload_block(b)
	_content.update_streaming(cam, high)

func _request_block(b: int) -> void:
	_near_state[b] = 1
	var bx := b % BLOCKS
	var bz := b / BLOCKS
	var any := false
	for j in 4:
		for i in 4:
			var cx := bx * 4 + i
			var cz := bz * 4 + j
			var path := DIR + "terreno/c_%02d_%02d.res" % [cx, cz]
			if not ResourceLoader.exists(path):
				continue
			any = true
			_pending[path] = [b, cx, cz]
	if not any:
		_near_state[b] = 2
		_near_nodes[b].visible = true
		_far[b].visible = false

func _poll_pending() -> void:
	if _pending.is_empty():
		return
	# Na descida podem entrar quatro blocos de 16 malhas ao mesmo tempo.
	# Manter o terreno distante até o último setor de cada bloco ficar pronto.
	var done_blocks := {}
	var montadas := 0
	for path in _pending.keys():
		if montadas >= MALHAS_POR_QUADRO:
			break
		if not _em_carga.has(path):
			if _em_carga.size() >= CARGAS_SIMULTANEAS:
				break
			if ResourceLoader.load_threaded_request(path, "", false) != OK:
				var bloco: int = _pending[path][0]
				_falhou[bloco] = true
				done_blocks[bloco] = true
				_pending.erase(path)
				continue
			_em_carga[path] = true
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var info: Array = _pending[path]
		_pending.erase(path)
		_em_carga.erase(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var mesh: Mesh = ResourceLoader.load_threaded_get(path)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.name = "B_%d_%d" % [info[1], info[2]]
			# Baixo/Médio (celular): o relevo não projeta sombra. O terreno perto é a malha mais
			# pesada da cena e seria desenhado de novo em cada faixa da sombra do sol.
			if quality <= 1:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_apply_materials(mi)
			_near_nodes[info[0]].add_child(mi)
			montadas += 1
		else:
			_falhou[info[0]] = true
		done_blocks[info[0]] = true
	for b in done_blocks:
		var still := false
		for path in _pending:
			if _pending[path][0] == b:
				still = true
		if not still and _near_state[b] == 1:
			_near_state[b] = 2
			if _falhou.erase(b):
				push_warning("Setor incompleto, mantendo terreno distante no bloco %d" % b)
				continue
			_near_nodes[b].visible = true
			_far[b].visible = false

func _unload_block(b: int) -> void:
	_near_state[b] = 0
	_far[b].visible = true
	_near_nodes[b].visible = false
	for c in _near_nodes[b].get_children():
		c.queue_free()

## Força o carregamento síncrono em volta de um ponto (início da partida e testes).
func preload_around(p: Vector3) -> void:
	for b in _far.size():
		var rect := _block_rect(b)
		var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.z, rect.position.y, rect.end.y))
		if Vector2(p.x, p.z).distance_to(q) < NEAR_DIST[quality] and _near_state[b] == 0:
			_request_block(b)
	_content.update_streaming(p, false)
	while not _pending.is_empty() or _content.construcoes.pending():
		_poll_pending()
		_content.construcoes._poll()
		OS.delay_msec(5)

# ---------------------------------------------------------------- água e céu
func _water() -> void:
	var lake := MeshInstance3D.new()
	lake.name = "LagoRio"
	lake.mesh = load(DIR + "agua.res")
	lake.material_override = _mat_agua
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)
	# Oceano: grade em anéis (mais densa perto da ilha) para as ondas.
	var ocean := MeshInstance3D.new()
	ocean.name = "Oceano"
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000, 16000)
	pm.subdivide_width = 160
	pm.subdivide_depth = 160
	ocean.mesh = pm
	ocean.material_override = _mat_agua
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)

func _clouds() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 6
	var arr := sphere.get_mesh_arrays()
	var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var si: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for c in 26:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(1200.0, 3400.0)
		var center := Vector3(cos(a) * dist, rng.randf_range(520.0, 760.0), sin(a) * dist)
		var puffs := rng.randi_range(5, 9)
		var size := rng.randf_range(60.0, 120.0)
		for p in puffs:
			var off := Vector3(rng.randf_range(-1.6, 1.6) * size, rng.randf_range(-0.1, 0.5) * size, rng.randf_range(-0.8, 0.8) * size)
			var r := size * rng.randf_range(0.55, 1.0) * (1.0 - absf(off.x) / (size * 3.0))
			for k in si:
				var v: Vector3 = sv[k] * 2.0  # esfera de raio 0,5 → 1
				var pos := center + off + Vector3(v.x * r, maxf(v.y, -0.25) * r * 0.75, v.z * r)
				# normal "inchada": aponta do centro da nuvem (sombreamento macio)
				st.set_normal(((pos - center) / Vector3(size * 2.0, size, size)).normalized())
				var t := clampf((pos.y - center.y + size * 0.2) / (size * 0.9), 0.0, 1.0)
				st.set_color(Color(0.78, 0.84, 0.95).lerp(Color.WHITE, t))
				st.add_vertex(pos)
	var mi := MeshInstance3D.new()
	mi.name = "Nuvens"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.disable_fog = true
	m.emission_enabled = true
	m.emission = Color(0.55, 0.6, 0.7)
	m.emission_energy_multiplier = 0.45
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func configure_environment(env: Environment, sun: DirectionalLight3D, q: int) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.53, 0.92)
	sky_mat.sky_horizon_color = Color(0.72, 0.87, 1.0)
	sky_mat.ground_horizon_color = Color(0.72, 0.87, 1.0)
	sky_mat.ground_bottom_color = Color(0.2, 0.45, 0.7)
	sky_mat.sun_angle_max = 20.0
	sky_mat.sky_curve = 0.12
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.fog_enabled = q >= 1
	env.fog_light_color = Color(0.7, 0.84, 1.0)
	env.fog_density = 0.00032
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	env.glow_enabled = q >= 2
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.25
	sun.shadow_enabled = q >= 1 and Settings.sombras
	# Baixo/Médio (celular): sombra numa faixa só. Com 2 faixas cada objeto que projeta
	# sombra era desenhado de novo em cada uma (no Bairro Hanami a sombra era ~44% das
	# primitivas do quadro).
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q <= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [0.0, 45.0, 70.0, 110.0][q]
	sun.shadow_blur = 1.5
	sun.shadow_normal_bias = 2.5
	sun.shadow_bias = 0.08

func minimap_texture() -> Texture2D:
	return load(DIR + "minimapa.png")
