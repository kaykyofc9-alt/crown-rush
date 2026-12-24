class_name YamatoVegetacao
extends Node3D
## Vegetação do Yamatō em dois níveis:
##  - LONGE: um MultiMesh por espécie em cada área de 500 m (malha de ~30–80 triângulos).
##  - PERTO: células de 125 m em volta da câmera ganham MultiMesh com a malha detalhada e
##    colisão nos troncos; as mesmas árvores somem do MultiMesh de longe (escala zero).
const L := preload("res://scripts/yamato/yamato_layout.gd")
const Veg := preload("res://scripts/yamato/vegetacao_yamato.gd")
const V2 := preload("res://scripts/yamato/vegetacao_v2.gd")
const AREA := 500.0
const AREAS := int(L.MAP_SIZE / AREA)
const CELULA := 125.0
const CELULAS := int(L.MAP_SIZE / CELULA)
## Raio do detalhe (m) e alcance máximo da vegetação distante, por qualidade (Baixo..Ultra).
const RAIO_PERTO := [75.0, 110.0, 150.0, 200.0]
const ALCANCE_LONGE := [500.0, 760.0, 1050.0, 1500.0]   # mapa de 3 km
## Fração da vegetação mantida por qualidade (Baixo reduz arbustos e pedras pequenas).
const DENSIDADE := [0.6, 0.85, 1.0, 1.0]

var quality := 1
var _dados := {}             # especie -> PackedFloat32Array
var _malha_perto := {}
var _malha_longe := {}
## V2: malha intermediária (LOD1) das células próximas que não estão coladas na câmera.
## Perto da câmera (< LOD0_ENTRA m) a célula usa o LOD0; sai com folga (histerese).
var _malha_media := {}
const LOD0_ENTRA := 35.0
const LOD0_SAI := 55.0
var _longe := {}             # Vector2i(area) -> {especie: MultiMesh}
var _cel := {}               # Vector2i(célula) -> [[especie, área, índice_no_mm, Transform3D, tom], ...]
var _ativas := {}
var _ultima_cam := Vector3.ZERO            # Vector2i(célula) -> Node3D
## Formas convexas das partes rígidas por espécie (tools/yamato/gerar_colisao_visual.gd):
## tronco em faixas de altura, pedras em blocos. Seguem a malha visual de perto.
var _col_formas := {}        # especie -> Array[Shape3D]
## Árvores/pedras destruídas (chave "cx_cz_i") e vida das atingidas.
var _quebradas := {}
var _vida := {}
const VIDA := {"folhosa": 220.0, "sakura": 200.0, "pinheiro": 240.0, "conifera": 240.0, "bambu": 120.0, "pedra": 400.0,
	"pinheiro_neve": 240.0, "cacto": 120.0, "palmeira": 180.0, "arvore_mistica": 240.0, "cogumelo": 140.0,
	"arvore_morta": 150.0, "salgueiro": 220.0, "rocha_media": 450.0, "rocha_grande": 900.0}
## Tinta das pedras por bioma (o "tom" da instância guarda bioma + variação).
const TOM_PEDRA := [Color(0.5, 0.5, 0.5), Color(0.5, 0.53, 0.6), Color(0.72, 0.5, 0.38), Color(0.46, 0.52, 0.42),
	Color(0.46, 0.5, 0.4), Color(0.52, 0.44, 0.66), Color(0.32, 0.28, 0.28), Color(0.52, 0.5, 0.46)]

static func eh_pedra(e: String) -> bool:
	return e == "pedra" or e.begins_with("rocha")
const COR := {"folhosa": Color(0.45, 0.3, 0.18), "sakura": Color(0.95, 0.6, 0.75), "pinheiro": Color(0.42, 0.28, 0.16),
	"conifera": Color(0.42, 0.28, 0.16), "bambu": Color(0.55, 0.75, 0.3), "pedra": Color(0.55, 0.55, 0.58)}

func setup(dir: String, p_quality: int, extra := {}) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	quality = p_quality
	_dados = FileAccess.open(dir + "vegetacao.dat", FileAccess.READ).get_var()
	for e in extra:
		if _dados.has(e):
			_dados[e].append_array(extra[e])
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/yamato/vegetacao.gdshader")
	mat.set_shader_parameter("vento", 0.0 if quality == 0 else 1.0)
	var versao: int = Settings.versao_arvores
	if "--veg=2" in OS.get_cmdline_user_args():
		versao = 2
	elif "--veg=1" in OS.get_cmdline_user_args():
		versao = 1
	var mats2 := {}
	if versao == 2 and ResourceLoader.exists(V2.DIR + "folhas.res"):
		mats2 = V2.materiais(0.0 if quality == 0 else (0.5 if quality == 1 else 1.0))
	for e in Veg.ESPECIES:
		var lista: Array[Shape3D] = []
		for k in 8:
			var caminho := dir + "veg/col_%s_%d.res" % [e, k]
			if not ResourceLoader.exists(caminho):
				break
			lista.append(load(caminho))
		_col_formas[e] = lista
		# Seletor V1/V2 (Settings.versao_arvores ou -- --veg=2). Só a versão escolhida é carregada;
		# espécie sem modelo V2 fica com a V1. A colisão dos troncos é sempre a da V1.
		if not mats2.is_empty() and ResourceLoader.exists(V2.DIR + "%s_perto.res" % e):
			# Baixo/Médio (celular): um degrau abaixo. Perto = LOD1, demais = LOD2. No Galaxy
			# A16 (Mali-G57) o LOD0 + LOD1 davam ~250 mil triângulos só nas células perto.
			if quality <= 1 and ResourceLoader.exists(V2.DIR + "%s_v0_l2.res" % e):
				_malha_perto[e] = load(V2.DIR + "%s_v0_l1.res" % e)
				_malha_media[e] = load(V2.DIR + "%s_v0_l2.res" % e)
			else:
				_malha_perto[e] = load(V2.DIR + "%s_perto.res" % e)
				_malha_media[e] = load(V2.DIR + "%s_v0_l1.res" % e)
			_malha_longe[e] = load(V2.DIR + "%s_longe.res" % e)
			# Baixo/Médio: silhueta leve (~86 triângulos em vez de ~255) nas copas largas
			if quality <= 1 and ResourceLoader.exists(V2.DIR + "%s_longe_leve.res" % e):
				_malha_longe[e] = load(V2.DIR + "%s_longe_leve.res" % e)
			for m: Mesh in [_malha_perto[e], _malha_media[e], _malha_longe[e]]:
				V2.aplicar(m, mats2)
			continue
		_malha_perto[e] = load(dir + "veg/%s_perto.res" % e)
		_malha_longe[e] = load(dir + "veg/%s_longe.res" % e)
		for m: Mesh in [_malha_perto[e], _malha_longe[e]]:
			m.surface_set_material(0, mat)
	_montar_longe()

func _tom(especie: String, t: float) -> Color:
	var d := (t - 0.5) * 0.22
	match especie:
		"sakura": return Color(0.5 + d * 0.2, 0.5 + d * 0.6, 0.5 + d * 0.5, t)
		"pedra", "rocha_media", "rocha_grande", "rocha_colossal":
			var b := clampi(int(t), 0, TOM_PEDRA.size() - 1)
			var f := t - b
			var c: Color = TOM_PEDRA[b]
			var dd := (f - 0.5) * 0.12
			return Color(c.r + dd, c.g + dd, c.b + dd, f)
	return Color(0.5 + d * 0.9, 0.5 + d * 0.4, 0.5 - d * 0.3, t)

func _montar_longe() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var por_area := {}
	for e in _dados:
		var arr: PackedFloat32Array = _dados[e]
		for i in range(0, arr.size(), 6):
			if e in ["arbusto", "pedra", "flores", "arbusto_seco"] and rng.randf() > DENSIDADE[quality]:
				continue
			var pos := Vector3(arr[i], arr[i + 1], arr[i + 2])
			var esc := arr[i + 4]
			var xf := Transform3D(Basis(Vector3.UP, arr[i + 3]).scaled(Vector3.ONE * esc), pos)
			var a := Vector2i(clampi(int((pos.x + L.MAP_SIZE * 0.5) / AREA), 0, AREAS - 1),
				clampi(int((pos.z + L.MAP_SIZE * 0.5) / AREA), 0, AREAS - 1))
			if not por_area.has(a):
				por_area[a] = {}
			if not por_area[a].has(e):
				por_area[a][e] = []
			por_area[a][e].append([xf, _tom(e, arr[i + 5])])
	for a in por_area:
		_longe[a] = {}
		for e in por_area[a]:
			var lista: Array = por_area[a][e]
			# ordem embaralhada (fixa): com a câmera alta desenha só os primeiros N e
			# o que sobra continua espalhado pelo mapa todo
			for i in range(lista.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp = lista[i]
				lista[i] = lista[j]
				lista[j] = tmp
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = _malha_longe[e]
			mm.instance_count = lista.size()
			for i in lista.size():
				mm.set_instance_transform(i, lista[i][0])
				mm.set_instance_custom_data(i, lista[i][1])
				var xf: Transform3D = lista[i][0]
				var c := Vector2i(clampi(int((xf.origin.x + L.MAP_SIZE * 0.5) / CELULA), 0, CELULAS - 1),
					clampi(int((xf.origin.z + L.MAP_SIZE * 0.5) / CELULA), 0, CELULAS - 1))
				if not _cel.has(c):
					_cel[c] = []
				_cel[c].append([e, a, i, xf, lista[i][1]])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.name = "Longe_%s_%d_%d" % [e, a.x, a.y]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = ALCANCE_LONGE[quality]
			mmi.visibility_range_end_margin = 60.0
			add_child(mmi)
			_longe[a][e] = mm

## Câmera alta (sala de espera, balão): o mapa inteiro entra na tela e as árvores ficam
## com poucos pixels. Desenha só uma fração das silhuetas (no celular fraco a sala chegava
## a 530 mil triângulos e 1 FPS; ~190 mil eram estas árvores).
const FRACAO_ALTO := [0.3, 0.4, 0.7, 1.0]
var _alto_aplicado := -1

func _aplicar_alto(high: bool) -> void:
	var v := 1 if high else 0
	if v == _alto_aplicado:
		return
	_alto_aplicado = v
	var f: float = FRACAO_ALTO[quality] if high else 1.0
	for a in _longe:
		for e in _longe[a]:
			var mm: MultiMesh = _longe[a][e]
			mm.visible_instance_count = -1 if f >= 1.0 else maxi(int(mm.instance_count * f), 1)

func update_streaming(cam: Vector3, high: bool) -> void:
	# O YamatoMap já chama a cada 0,2 s. Um segundo timer baseado no delta
	# de um único quadro atrasava a ativação dos troncos por vários segundos.
	_aplicar_alto(high)
	if high and _ativas.is_empty():
		return
	var raio: float = RAIO_PERTO[quality]
	_ultima_cam = cam
	var quer := {}
	if not high:
		var c0 := Vector2i(int((cam.x - raio + L.MAP_SIZE * 0.5) / CELULA), int((cam.z - raio + L.MAP_SIZE * 0.5) / CELULA))
		var c1 := Vector2i(int((cam.x + raio + L.MAP_SIZE * 0.5) / CELULA), int((cam.z + raio + L.MAP_SIZE * 0.5) / CELULA))
		for cz in range(maxi(c0.y, 0), mini(c1.y, CELULAS - 1) + 1):
			for cx in range(maxi(c0.x, 0), mini(c1.x, CELULAS - 1) + 1):
				var rect := Rect2(-L.MAP_SIZE * 0.5 + cx * CELULA, -L.MAP_SIZE * 0.5 + cz * CELULA, CELULA, CELULA)
				var p := Vector2(cam.x, cam.z)
				var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
				if p.distance_to(q) < raio:
					quer[Vector2i(cx, cz)] = true
	for c in _ativas.keys():
		if not quer.has(c):
			_desativar(c)
		elif not _malha_media.is_empty():
			_trocar_lod(c, cam)
	# Priorizar a célula do jogador e amortizar as vizinhas durante a descida.
	var novas: Array[Vector2i] = []
	for c in quer:
		if not _ativas.has(c) and _cel.has(c):
			novas.append(c)
	if novas.size() > 2:
		var centro := (Vector2(cam.x,cam.z) + Vector2.ONE * L.MAP_SIZE * 0.5) / CELULA - Vector2.ONE * 0.5
		novas.sort_custom(func(a,b): return centro.distance_squared_to(Vector2(a)) < centro.distance_squared_to(Vector2(b)))
	for i in mini(2, novas.size()):
		_ativar(novas[i])

func _ativar(c: Vector2i) -> void:
	var no := Node3D.new()
	no.name = "Cel_%d_%d" % [c.x, c.y]
	add_child(no)
	_ativas[c] = no
	var por_esp := {}
	var corpo := StaticBody3D.new()
	corpo.collision_layer = 1
	var formas: Array[int] = []      # índice da forma -> índice do item na célula
	var onde := {}                   # índice do item -> [espécie, índice no MultiMesh perto]
	var lista_cel: Array = _cel[c]
	for idx in lista_cel.size():
		var item: Array = lista_cel[idx]
		var e: String = item[0]
		var mm: MultiMesh = _longe[item[1]][e]
		mm.set_instance_transform(item[2], Transform3D(Basis().scaled(Vector3.ZERO), item[3].origin))
		if _quebradas.has("%d_%d_%d" % [c.x, c.y, idx]):
			continue
		if not por_esp.has(e):
			por_esp[e] = []
		onde[idx] = [e, por_esp[e].size()]
		por_esp[e].append(item)
		var col := Veg.colisao(e)
		var convexas: Array = _col_formas.get(e, [])
		if col.x > 0.0 and not convexas.is_empty():
			for forma_c: Shape3D in convexas:
				formas.append(idx)
				var csc := CollisionShape3D.new()
				csc.shape = forma_c
				csc.transform = item[3]
				corpo.add_child(csc)
		elif col.x > 0.0:
			formas.append(idx)
			var xf: Transform3D = item[3]
			var esc := xf.basis.get_scale().x
			var cs := CollisionShape3D.new()
			if col.x == 2.0:
				var sp := SphereShape3D.new()
				sp.radius = col.y * esc
				cs.shape = sp
				cs.position = xf.origin + Vector3(0, col.z * esc, 0)
			else:
				var cyl := CylinderShape3D.new()
				cyl.radius = col.y * esc
				cyl.height = col.z * esc
				cs.shape = cyl
				cs.position = xf.origin + Vector3(0, col.z * 0.5 * esc, 0)
			corpo.add_child(cs)
	# entra na árvore só com todas as formas: adicionar dezenas de formas a um corpo já
	# na física refazia a forma composta a cada uma (tranco ao chegar no chão)
	no.add_child(corpo)
	corpo.set_meta("cel", c)
	corpo.set_meta("formas", formas)
	no.set_meta("onde", {} if CenarioRede.sem_visual else onde)
	var mms := {}
	no.set_meta("mms", mms)
	var mms_sombra := {}
	no.set_meta("mms_sombra", mms_sombra)
	if CenarioRede.sem_visual:
		return
	for e in por_esp:
		var lista: Array = por_esp[e]
		var mm := MultiMesh.new()
		mms[e] = mm
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _malha_media.get(e, _malha_perto[e])
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i][3])
			mm.set_instance_custom_data(i, lista[i][4])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.add_child(mmi)
		# V2: a sombra sai da silhueta (LOD3, ~10x menos triângulos). O sol recorta pela
		# caixa da célula inteira (125 m), então a célula toda entrava na sombra com o LOD1.
		if not _malha_media.is_empty() and quality >= 1 and _malha_longe.has(e):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ms := MultiMesh.new()
			ms.transform_format = MultiMesh.TRANSFORM_3D
			ms.use_custom_data = true
			ms.mesh = _malha_longe[e]
			ms.instance_count = mm.instance_count
			ms.buffer = mm.buffer
			var sombra := MultiMeshInstance3D.new()
			sombra.multimesh = ms
			sombra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			no.add_child(sombra)
			mms_sombra[e] = ms
	if not _malha_media.is_empty():
		_trocar_lod(c, _ultima_cam)

## V2: LOD0 nas células a menos de LOD0_ENTRA m da câmera, LOD1 nas demais (com histerese).
## (Baixo/Médio: LOD1 e LOD2.)
## Troca só a malha do MultiMesh: transformações, quebras e colisão continuam iguais.
func _trocar_lod(c: Vector2i, cam: Vector3) -> void:
	var no: Node3D = _ativas[c]
	var rect := Rect2(-L.MAP_SIZE * 0.5 + c.x * CELULA, -L.MAP_SIZE * 0.5 + c.y * CELULA, CELULA, CELULA)
	var p := Vector2(cam.x, cam.z)
	var d := p.distance_to(Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y)))
	var detalhe: bool = no.get_meta("lod0", false)
	var quer := d < (LOD0_SAI if detalhe else LOD0_ENTRA)
	if quer == detalhe:
		return
	no.set_meta("lod0", quer)
	var mms: Dictionary = no.get_meta("mms")
	for e in mms:
		(mms[e] as MultiMesh).mesh = _malha_perto[e] if quer else _malha_media.get(e, _malha_perto[e])

func _desativar(c: Vector2i) -> void:
	var lista_cel: Array = _cel[c]
	for idx in lista_cel.size():
		var item: Array = lista_cel[idx]
		if _quebradas.has("%d_%d_%d" % [c.x, c.y, idx]):
			continue
		var mm: MultiMesh = _longe[item[1]][item[0]]
		mm.set_instance_transform(item[2], item[3])
	_ativas[c].queue_free()
	_ativas.erase(c)

## Vida atual de uma árvore/pedra (para a HUD), sem causar dano. {} se não for vegetação.
func consultar(collider: Object, forma: int) -> Dictionary:
	if not (collider is StaticBody3D) or not collider.has_meta("formas"):
		return {}
	var formas: Array = collider.get_meta("formas")
	if forma < 0 or forma >= formas.size():
		return {}
	var c: Vector2i = collider.get_meta("cel")
	var idx: int = formas[forma]
	var item: Array = _cel[c][idx]
	var chave := "%d_%d_%d" % [c.x, c.y, idx]
	if _quebradas.has(chave):
		return {}
	var e: String = item[0]
	var total: float = VIDA.get(e, 200.0) * clampf((item[3] as Transform3D).basis.get_scale().x, 0.7, 1.4)
	return {"vida": _vida.get(chave, total), "total": total, "nome": "Pedra" if eh_pedra(e) else "Árvore"}

## Golpe de picareta numa árvore/pedra. Devolve {} se o collider não é vegetação.
func golpear(collider: Object, forma: int, dano: float) -> Dictionary:
	if not (collider is StaticBody3D) or not collider.has_meta("formas"):
		return {}
	var formas: Array = collider.get_meta("formas")
	if forma < 0 or forma >= formas.size():
		return {}
	var c: Vector2i = collider.get_meta("cel")
	var idx: int = formas[forma]
	var item: Array = _cel[c][idx]
	var e: String = item[0]
	var xf: Transform3D = item[3]
	var chave := "%d_%d_%d" % [c.x, c.y, idx]
	if _quebradas.has(chave):
		return {}
	var total: float = VIDA.get(e, 200.0) * clampf(xf.basis.get_scale().x, 0.7, 1.4)
	var vida: float = _vida.get(chave, total) - dano
	_vida[chave] = vida
	if e in Veg.INDESTRUTIVEIS:
		vida = total   # marcos gigantes: dão material mas não caem
		_vida[chave] = vida
	if CenarioRede.so_ver:
		vida = maxf(vida, 1.0)
		_vida[chave] = vida
	var mat := "pedra" if eh_pedra(e) else "madeira"
	var res := {"material": mat, "cor": COR.get(e, Color(0.55, 0.55, 0.58) if eh_pedra(e) else Color(0.45, 0.3, 0.18)), "pos": xf.origin, "frac": maxf(vida, 0.0) / total, "destruido": false}
	if vida > 0.0:
		return res
	# destruída: some do MultiMesh de perto, perde a colisão e não volta mais
	res.destruido = true
	res.malha = _malha_perto[e]
	res.xf = xf
	res.especie = e
	res.custom = item[4] if item.size() > 4 else Color(0.5, 0.5, 0.5, 0.0)
	CenarioRede.contar(["a", c, idx])
	_tirar(c, idx)
	return res

## Online: o servidor avisou que esta caiu. Devolve os dados para o efeito ({} se já não estava).
func derrubar(c: Vector2i, idx: int) -> Dictionary:
	if not _cel.has(c) or idx < 0 or idx >= _cel[c].size() or _quebradas.has("%d_%d_%d" % [c.x, c.y, idx]):
		return {}
	var item: Array = _cel[c][idx]
	var e: String = item[0]
	var xf: Transform3D = item[3]
	_tirar(c, idx)
	return {"material": "pedra" if eh_pedra(e) else "madeira", "cor": COR.get(e, Color(0.5, 0.45, 0.4)), "pos": xf.origin, "malha": _malha_perto[e],
		"xf": xf, "custom": item[4] if item.size() > 4 else Color(0.5, 0.5, 0.5, 0.0)}

func _tirar(c: Vector2i, idx: int) -> void:
	_quebradas["%d_%d_%d" % [c.x, c.y, idx]] = true
	var xf: Transform3D = _cel[c][idx][3]
	var mml: MultiMesh = _longe[_cel[c][idx][1]][_cel[c][idx][0]]
	mml.set_instance_transform(_cel[c][idx][2], Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
	var no: Node3D = _ativas.get(c)
	if no != null:
		var onde: Dictionary = no.get_meta("onde")
		var mms: Dictionary = no.get_meta("mms")
		if onde.has(idx):
			var mm: MultiMesh = mms[onde[idx][0]]
			mm.set_instance_transform(onde[idx][1], Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
			var ms: MultiMesh = (no.get_meta("mms_sombra", {}) as Dictionary).get(onde[idx][0])
			if ms:
				ms.set_instance_transform(onde[idx][1], Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
		# a árvore/pedra pode ter várias formas (faixas): desligar todas
		var corpo: Node = no.get_child(0)
		var formas: Array = corpo.get_meta("formas")
		for i in formas.size():
			if formas[i] == idx:
				var cs := corpo.get_child(i) as CollisionShape3D
				if cs:
					cs.set_deferred("disabled", true)

## Servidor: troncos e pedras em volta das pessoas (no jogo normal quem manda é a câmera).
func ativar_em_volta(pontos: PackedVector2Array, raio: float) -> void:
	var quer := {}
	for p in pontos:
		var a := ((p - Vector2.ONE * raio + Vector2.ONE * L.MAP_SIZE * 0.5) / CELULA).floor()
		var b := ((p + Vector2.ONE * raio + Vector2.ONE * L.MAP_SIZE * 0.5) / CELULA).floor()
		for z in range(int(a.y), int(b.y) + 1):
			for x in range(int(a.x), int(b.x) + 1):
				quer[Vector2i(x, z)] = true
	for c in _ativas.keys():
		if not quer.has(c):
			_desativar(c)
	for c: Vector2i in quer:
		if not _ativas.has(c) and _cel.has(c):
			_ativar(c)
