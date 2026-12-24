class_name YamatoConstrucoes
extends Node3D
## Construções do Yamatō em ladrilhos de 125 m: versão leve de longe (caixas), versão
## completa perto (carregada em segundo plano). As colisões existem sempre (bots longe da
## câmera também precisam das paredes).
const L := preload("res://scripts/yamato/yamato_layout.gd")
const MK := preload("res://scripts/yamato/kit/materiais_kit.gd")
const TILE := 125.0
## Distância (m) para trocar para a versão completa, por qualidade (Baixo..Ultra).
const PERTO := [170.0, 240.0, 320.0, 420.0]
# Hikari mantém janelas e cobertura no LOD. Limitar as quadras detalhadas
# nos dois perfis móveis, preservando a distância dos outros pontos do mapa.
const PERTO_KYOTO := [125.0,160.0,320.0,420.0]
const SOMBRA := [0.0, 55.0, 140.0, 180.0]   # Médio: sombra só até 45 m (+ margem)
const LONGE := [700.0, 1000.0, 1400.0, 1850.0]   # mapa de 3 km

var quality := 1
var dir := ""
var loot_points: Array[Vector3] = []
var locais: Array[Node3D] = []
var municao := {}
var loot_interno := {}
var decor := {}
var carros := PackedFloat32Array()
var _tiles: Array = []
var _kyoto := {}
var _far := {}       # Vector2i -> MeshInstance3D
var _near := {}      # Vector2i -> MeshInstance3D
const CARGAS_SIMULTANEAS := 2
var _carregando := {}
var _pend := {}      # caminho -> Vector2i
var _ultima_camera := Vector3.INF
## Colisão das partes visuais sem caixa (pisos, telhados, bases, postes): forma côncava
## por ladrilho, carregada junto com a versão completa (tools/yamato/gerar_colisao_visual.gd).
var _col_pend := {}  # caminho -> Vector2i
var _col := {}       # Vector2i -> StaticBody3D
var _em_altura := false

func setup(p_dir: String, p_quality: int) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	dir = p_dir
	quality = p_quality
	var d: Dictionary = FileAccess.open(dir + "construcoes.dat", FileAccess.READ).get_var()
	_tiles = d.tiles
	decor = d.decor
	carros = d.get("carros", PackedFloat32Array())
	# Só pontos fixos do kit nas quadras (e no bairro). O loot solto ao ar livre é
	# adicionado depois, em YamatoMap, e conserva o alcance original.
	var centro := L.poi_position("kyoto")
	var quadras := Rect2(centro-Vector2(205,198),Vector2(410,396))
	for t in _tiles:
		var canto: Vector2 = Vector2(t)*TILE-Vector2.ONE*L.MAP_SIZE/2
		# o Bairro Hanami também é denso (casas dos dois lados): mesma distância de detalhe
		if quadras.intersects(Rect2(canto,Vector2.ONE*TILE)) or L.BAIRRO_RECT.grow(10.0).intersects(Rect2(canto,Vector2.ONE*TILE)):
			_kyoto[t] = true
	for p: Vector3 in d.loot:
		loot_points.append(p)
		# Kyoto e o Bairro Hanami: ruas com casas dos dois lados, o loot só aparece perto
		if quadras.has_point(Vector2(p.x,p.z)) or L.no_bairro(p.x, p.z, 12.0):
			loot_interno[p] = true
	for t in ([] if CenarioRede.sem_visual else d.far):
		var mi := MeshInstance3D.new()
		mi.mesh = MK.aplicar(load(dir + "construcoes/f_%02d_%02d.res" % [t.x, t.y]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = LONGE[quality]
		add_child(mi)
		_far[t] = mi
	_colisoes(d.colisoes)
	_vidracas()
	for registro in d.locais:
		var cena: Node3D = load("res://scenes/buildings/%s.tscn" % registro.tipo).instantiate()
		cena.position = registro.pos
		cena.rotation.y = registro.giro
		add_child(cena)
		cena.registrar(registro, LONGE[quality])
		locais.append(cena)
		for p: Vector3 in cena.loot:
			var mundo := cena.to_global(p)
			loot_points.append(mundo)
			loot_interno[mundo] = true
			# Nas salas, deixar a munição ao longo do corredor, longe da parede.
			municao[mundo] = cena.to_global(p + Vector3(0, 0, 0.75))

## Colisões das construções direto no servidor de física (sem nós): ~12 mil caixas
## viram poucos corpos estáticos. Bem mais rápido para carregar e mais leve na partida.
var _corpos: Array[RID] = []
var _formas := {}    # tamanho -> BoxShape3D (mantém as formas vivas)

func _colisoes(cols: Dictionary) -> void:
	var ps := PhysicsServer3D
	var espaco := get_world_3d().space
	for t in cols:
		var arr: PackedFloat32Array = cols[t]
		var corpo := ps.body_create()
		ps.body_set_mode(corpo, PhysicsServer3D.BODY_MODE_STATIC)
		ps.body_set_collision_layer(corpo, 1)
		ps.body_set_collision_mask(corpo, 0)
		for i in range(0, arr.size(), 15):
			var tam := Vector3(arr[i + 12], arr[i + 13], arr[i + 14])
			if tam.x < 0.05 or tam.y < 0.05 or tam.z < 0.05:
				continue
			var chave := tam.snapped(Vector3.ONE * 0.05)
			if not _formas.has(chave):
				var b := BoxShape3D.new()
				b.size = chave
				_formas[chave] = b
			var xf := Transform3D(Basis(Vector3(arr[i], arr[i + 1], arr[i + 2]), Vector3(arr[i + 3], arr[i + 4], arr[i + 5]),
				Vector3(arr[i + 6], arr[i + 7], arr[i + 8])), Vector3(arr[i + 9], arr[i + 10], arr[i + 11]))
			ps.body_add_shape(corpo, (_formas[chave] as Shape3D).get_rid(), xf)
		ps.body_set_space(corpo, espaco)
		_corpos.append(corpo)

## Vidraças das janelas (tools/yamato/extrair_vidros.gd): vidro de verdade, que quebra.
var vidracas := {}   # Vector2i -> Vidracas
func _vidracas() -> void:
	if not FileAccess.file_exists(dir + "vidros.dat"):
		return
	var lista: Dictionary = FileAccess.open(dir + "vidros.dat", FileAccess.READ).get_var()
	for t: Vector2i in lista:
		var v := Vidracas.new()
		v.name = "Vidros_%d_%d" % [t.x, t.y]
		add_child(v)
		v.montar(lista[t], (PERTO_KYOTO[quality] if _kyoto.has(t) else PERTO[quality]) + 20.0)
		v.set_meta("ladrilho", t)
		vidracas[t] = v

func _exit_tree() -> void:
	_exit_tree_colisao()
	for c in _corpos:
		PhysicsServer3D.free_rid(c)
	_corpos.clear()

func update_streaming(cam: Vector3, high: bool) -> void:
	# O mapa já limita a frequência. Atualizar inclusive no preload de um salto
	# de câmera, antes da cadência mais lenta dos ladrilhos.
	for cena in locais:
		cena.atualizar_visibilidade(cam, high, LONGE[quality])
	# O mapa já espaça chamadas em 0,2 s. Acumular o delta de um único
	# quadro aqui atrasava o detalhe por segundos após um salto da câmera.
	if high == _em_altura and _pend.is_empty() and (high or _ultima_camera.distance_squared_to(cam) < 4.0):
		return
	_ultima_camera = cam
	_em_altura = high
	var p := Vector2(cam.x,cam.z)
	for t in _tiles:
		var rect := Rect2(-L.MAP_SIZE * 0.5 + t.x * TILE, -L.MAP_SIZE * 0.5 + t.y * TILE, TILE, TILE)
		var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
		var d := p.distance_to(q)
		var perto: float = PERTO_KYOTO[quality] if _kyoto.has(t) else PERTO[quality]
		var quer := not high and d < perto
		if _near.has(t):
			# A sombra do sol termina em 45 m no médio. Reservar margem para
			# as peças que passam da borda do ladrilho e para prédios altos.
			var sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d < SOMBRA[quality] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if _near[t].cast_shadow != sombra:
				_near[t].cast_shadow = sombra
		if quer and not _near.has(t):
			var caminho := dir + "construcoes/n_%02d_%02d.res" % [t.x, t.y]
			if _pend.has(caminho):
				continue
			_pend[caminho] = t
		elif not quer and _near.has(t) and (high or d > perto + 60.0):
			_near[t].queue_free()
			_near.erase(t)
			if _col.has(t):
				_col[t].queue_free()
				_col.erase(t)
			if _far.has(t):
				_far[t].visible = true

func _poll(limite := 32) -> void:
	_poll_colisao()
	for caminho in _pend.keys():
		# Limitar também a descompressão em paralelo na descida sobre Kyoto.
		if not _carregando.has(caminho):
			if _em_altura:
				_pend.erase(caminho)
				continue
			if _carregando.size() >= CARGAS_SIMULTANEAS:
				break
			if Carga.pedir(caminho) != OK:
				_pend.erase(caminho)
				continue
			_carregando[caminho] = true
		var st := Carga.estado(caminho)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_carregando.erase(caminho)
		var t: Vector2i = _pend[caminho]
		_pend.erase(caminho)
		if st != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var recurso := Carga.pegar(caminho)
		if _em_altura:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = MK.aplicar(recurso)
		add_child(mi)
		_near[t] = mi
		_pedir_colisao(t)
		# Rever inclusive as cargas concluídas após um salto de câmera.
		_ultima_camera = Vector3.INF
		if _far.has(t):
			_far[t].visible = false
		limite -= 1
		if limite <= 0:
			break

func pending() -> bool:
	return not _pend.is_empty() or not _col_pend.is_empty() or not _col_fila.is_empty() or not _col_tarefas.is_empty()

## Servidor (sem malhas): só a colisão detalhada, em volta de cada pessoa.
func colisao_em_volta(pontos: PackedVector2Array, raio: float) -> void:
	for t: Vector2i in _tiles:
		var r := Rect2(Vector2(t) * TILE - Vector2.ONE * L.MAP_SIZE * 0.5, Vector2.ONE * TILE)
		var d := INF
		for p in pontos:
			d = minf(d, p.distance_to(p.clamp(r.position, r.end)))
		if d < raio and not _near.has(t):
			_near[t] = null
			_pedir_colisao(t)
		elif d > raio + 90.0 and _near.has(t):
			_near.erase(t)
			if _col.has(t):
				_col[t].queue_free()
				_col.erase(t)

func _pedir_colisao(t: Vector2i) -> void:
	var caminho := dir + "colisao/s_%02d_%02d.res" % [t.x, t.y]
	if _col.has(t) or not ResourceLoader.exists(caminho):
		return
	if Carga.pedir(caminho) == OK:
		_col_pend[caminho] = t

## A colisão fiel ao visual de um ladrilho tem até ~48 mil triângulos. Montar a forma do
## Jolt de uma vez travava 30–80 ms um quadro (o tranco ao chegar perto da cidade). Agora
## uma thread separa: (1) tudo que é pisável (chão, calçada, telhado: normal quase vertical)
## fica numa forma só, sem emendas: emendas entre corpos fazem a cápsula tropeçar ao correr;
## (2) paredes e detalhes vão em blocos de 25 m (no máx. FACES_POR_BLOCO). Cada quadro monta
## UMA forma. As caixas de colisão das construções existem desde o início; isto só completa
## os detalhes, bem antes de alguém chegar (o ladrilho carrega a 160–240 m).
const FACES_POR_BLOCO := 3000
const BLOCO_COL := 25.0
var _col_fila: Array = []        # [contêiner, Array[PackedVector3Array], índice, backface]
var _col_tarefas := {}           # id da tarefa -> [contêiner, resultado (Array), backface]

func _poll_colisao() -> void:
	# 1) tarefas de separação prontas viram fila de montagem (uma por quadro)
	var montou := false
	for id in _col_tarefas.keys():
		if not Carga.concluida(id):
			continue
		Carga.esperar(id)
		var dados: Array = _col_tarefas[id]
		_col_tarefas.erase(id)
		dados[1] = (dados[1] as TarefaThread).resultado
		if is_instance_valid(dados[0]) and not (dados[1] as Array).is_empty():
			# o pisável (bloco 0: chão, calçada, telhado) entra já: é onde se pousa e anda;
			# paredes e detalhes seguem um por quadro
			_montar_bloco(dados[0], dados[1][0], dados[2])
			_col_fila.append([dados[0], dados[1], 1, dados[2]])
			montou = true
		break
	# 2) monta um bloco por quadro
	while not montou and not _col_fila.is_empty():
		var e: Array = _col_fila[0]
		var blocos: Array = e[1]
		if not is_instance_valid(e[0]) or int(e[2]) >= blocos.size():
			_col_fila.pop_front()
			continue
		_montar_bloco(e[0], blocos[e[2]], e[3])
		e[2] = int(e[2]) + 1
		break
	# 3) recursos carregados: separação em blocos numa thread
	for caminho in _col_pend.keys():
		var st := Carga.estado(caminho)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var t: Vector2i = _col_pend[caminho]
		_col_pend.erase(caminho)
		if st != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var forma: Shape3D = Carga.pegar(caminho)
		if not _near.has(t) or _col.has(t):
			continue
		var cont := Node3D.new()
		cont.name = "ColisaoVisual_%d_%d" % [t.x, t.y]
		add_child(cont)
		_col[t] = cont
		if not (forma is ConcavePolygonShape3D):
			var corpo := StaticBody3D.new()
			corpo.collision_layer = 1
			corpo.collision_mask = 0
			var cs := CollisionShape3D.new()
			cs.shape = forma
			corpo.add_child(cs)
			cont.add_child(corpo)
			break
		var cp := forma as ConcavePolygonShape3D
		var tarefa := TarefaThread.new(_separar_blocos, [cp.get_faces()])
		var id := Carga.tarefa(tarefa.rodar, "colisao")
		_col_tarefas[id] = [cont, tarefa, cp.backface_collision]
		break

func _montar_bloco(cont: Node3D, faces: PackedVector3Array, backface: bool) -> void:
	var forma := ConcavePolygonShape3D.new()
	forma.backface_collision = backface
	forma.set_faces(faces)
	var corpo := StaticBody3D.new()
	corpo.collision_layer = 1
	corpo.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = forma
	corpo.add_child(cs)
	cont.add_child(corpo)

## (thread) Separa o pisável (uma forma) e agrupa o resto pelo bloco do centro.
static func _separar_blocos(faces: PackedVector3Array) -> Array:
	var saida: Array = []
	var piso: Array = []
	var grupos := {}   # bloco -> Array[int] (início de cada triângulo); Array é referência
	for i in range(0, faces.size() - 2, 3):
		var n := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		if n.length_squared() > 0.0 and absf(n.normalized().y) > 0.6:
			piso.append(i)
			continue
		var c := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		var k := Vector2i(floori(c.x / BLOCO_COL), floori(c.z / BLOCO_COL))
		if not grupos.has(k):
			grupos[k] = []
		(grupos[k] as Array).append(i)
	if not piso.is_empty():
		saida.append(_montar(faces, piso, 0, piso.size()))
	for k in grupos:
		var lista: Array = grupos[k]
		for ini in range(0, lista.size(), FACES_POR_BLOCO):
			saida.append(_montar(faces, lista, ini, mini(ini + FACES_POR_BLOCO, lista.size())))
	return saida

static func _montar(faces: PackedVector3Array, lista: Array, ini: int, fim: int) -> PackedVector3Array:
	var bloco := PackedVector3Array()
	bloco.resize((fim - ini) * 3)
	var j := 0
	for n in range(ini, fim):
		var i: int = lista[n]
		bloco[j] = faces[i]
		bloco[j + 1] = faces[i + 1]
		bloco[j + 2] = faces[i + 2]
		j += 3
	return bloco

func _exit_tree_colisao() -> void:
	for id in _col_tarefas:
		Carga.esperar(id)
	_col_tarefas.clear()
