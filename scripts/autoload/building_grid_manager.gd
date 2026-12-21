extends Node
## BuildingGridManager (autoload) — grade de peças destrutíveis e sustentação estrutural.
##
## Mantém um Dictionary Vector3i -> DestructiblePiece. Quando uma peça é destruída, olha os
## vizinhos dela e, com uma busca em largura (BFS) só pelas peças registradas, descobre que
## grupos ainda têm um caminho contínuo até uma peça `is_grounded`. Grupos soltos desmoronam
## em sequência (uma peça a cada DestruicaoDados.ATRASO_DOMINO s → efeito dominó).
##
## Desempenho (sem travar em desmoronamentos grandes):
##  • a BFS só anda pela grade (nunca pelo mapa inteiro) e para assim que acha uma âncora;
##  • grupos já provados apoiados entram num cache da verificação (não são refeitos);
##  • há um teto de visitas por busca (acima dele, considera apoiado);
##  • as peças condenadas caem uma por vez (1 queue_free + 1 efeito a cada 0,05 s);
##  • as partículas vêm de um pool de GPUParticles3D reaproveitados.

## Vizinhança de 18 (faces + arestas): rampas e pisos se apoiam na diagonal.
const VIZINHOS: Array[Vector3i] = [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	Vector3i(1, 1, 0), Vector3i(1, -1, 0), Vector3i(-1, 1, 0), Vector3i(-1, -1, 0),
	Vector3i(0, 1, 1), Vector3i(0, 1, -1), Vector3i(0, -1, 1), Vector3i(0, -1, -1),
	Vector3i(1, 0, 1), Vector3i(1, 0, -1), Vector3i(-1, 0, 1), Vector3i(-1, 0, -1),
]
const POOL_PARTICULAS := 8

signal collapse_started(quantidade: int)

var _grade := {}                         # Vector3i -> DestructiblePiece
var _fila: Array[DestructiblePiece] = [] # peças condenadas, na ordem em que vão cair
var _derrubando := false
var _lote := 1   # peças por passo (cresce em desmoronamentos enormes)
## Para testes/depuração: visitas da última verificação e total derrubado em cadeia.
var ultimas_visitas := 0
var total_em_cadeia := 0

var _emissores: Array[GPUParticles3D] = []
var _proc: Array[ParticleProcessMaterial] = []
var _prox_emissor := 0

# ---------------------------------------------------------------- registro
func register_piece(coords: Vector3i, piece: DestructiblePiece) -> void:
	var atual: Variant = _grade.get(coords)
	if atual != null and atual != piece and is_instance_valid(atual) and not (atual as DestructiblePiece).destruida:
		push_warning("BuildingGrid: célula %s já ocupada; substituindo." % coords)
	_grade[coords] = piece
	piece.grid_coordinates = coords
	if not piece.piece_destroyed.is_connected(_on_piece_destroyed):
		piece.piece_destroyed.connect(_on_piece_destroyed)

func unregister_piece(coords: Vector3i, piece: DestructiblePiece = null) -> void:
	if _grade.has(coords) and (piece == null or _grade[coords] == piece):
		_grade.erase(coords)

func get_piece(coords: Vector3i) -> DestructiblePiece:
	var p: Variant = _grade.get(coords)
	return p if p != null and is_instance_valid(p) else null

func total_pecas() -> int:
	return _grade.size()

func limpar() -> void:
	_grade.clear()
	_fila.clear()
	_derrubando = false

# ---------------------------------------------------------------- sustentação
func _on_piece_destroyed(piece: DestructiblePiece) -> void:
	# peça que já caiu em cadeia: o grupo inteiro dela já foi condenado, nada a verificar
	if piece.condenada:
		return
	verificar_sustentacao(piece.grid_coordinates)

## Verifica os vizinhos de uma célula que acabou de ficar vazia. Devolve quantas peças caem.
func verificar_sustentacao(origem: Vector3i) -> int:
	var apoiadas := {}   # células já provadas ligadas ao chão nesta verificação
	var soltas := {}
	var caem := 0
	ultimas_visitas = 0
	for d in VIZINHOS:
		var c: Vector3i = origem + d
		if not _grade.has(c) or apoiadas.has(c) or soltas.has(c):
			continue
		var g := _bfs(c, apoiadas)
		ultimas_visitas += g.visitas.size()
		if g.apoiado:
			apoiadas.merge(g.visitas)
		else:
			for p: DestructiblePiece in g.pecas:
				soltas[p.grid_coordinates] = true
				_condenar(p)
				caem += 1
	if caem > 0:
		_lote = maxi(_lote, ceili(_fila.size() / 40.0))
		total_em_cadeia += caem
		collapse_started.emit(caem)
	return caem

## Busca em largura a partir de `inicio`. Para cedo ao achar uma âncora (ou uma célula já
## provada apoiada). Devolve {apoiado, pecas (na ordem da busca), visitas}.
func _bfs(inicio: Vector3i, apoiadas: Dictionary) -> Dictionary:
	var fila: Array[Vector3i] = [inicio]
	var visitas := {inicio: true}
	var pecas: Array[DestructiblePiece] = []
	var i := 0
	while i < fila.size():
		var c := fila[i]
		i += 1
		var p: DestructiblePiece = get_piece(c)
		if p == null or p.destruida or p.condenada:
			continue   # buraco: não apoia ninguém
		if p.is_grounded or apoiadas.has(c):
			return {"apoiado": true, "pecas": pecas, "visitas": visitas}
		pecas.append(p)
		if visitas.size() > DestruicaoDados.MAX_VISITAS_BFS:
			# estrutura gigante: na dúvida, fica de pé (nunca trava o jogo)
			return {"apoiado": true, "pecas": pecas, "visitas": visitas}
		for d in VIZINHOS:
			var n: Vector3i = c + d
			if _grade.has(n) and not visitas.has(n):
				visitas[n] = true
				fila.append(n)
	return {"apoiado": false, "pecas": pecas, "visitas": visitas}

func _condenar(p: DestructiblePiece) -> void:
	p.condenada = true
	_fila.append(p)
	if not _derrubando:
		_derrubando = true
		_proxima_queda()

## Derruba a próxima peça da fila e agenda a seguinte (SceneTreeTimer de 0,05 s). O ritmo
## vale também entre grupos condenados um logo após o outro.
func _proxima_queda() -> void:
	# estruturas enormes caem em lotes (todo o desmoronamento leva no máximo ~40 passos)
	var lote := _lote
	var caiu := false
	while not _fila.is_empty() and lote > 0:
		var p: DestructiblePiece = _fila.pop_front()
		if is_instance_valid(p) and not p.destruida:
			p.destroy()
			caiu = true
			lote -= 1
	if not caiu:
		_derrubando = false
		_lote = 1
		return
	get_tree().create_timer(DestruicaoDados.ATRASO_DOMINO, false).timeout.connect(_proxima_queda)

# ---------------------------------------------------------------- partículas (pool)
## Solta lascas do material num ponto (GPUParticles3D reaproveitados, sem instanciar nada).
func efeito_destruicao(pos: Vector3, material: int) -> void:
	if _emissores.is_empty():
		_criar_emissores()
	var g := _emissores[_prox_emissor]
	_prox_emissor = (_prox_emissor + 1) % _emissores.size()
	g.process_material = _proc[clampi(material, 0, _proc.size() - 1)]
	g.global_position = pos
	g.restart()
	g.emitting = true

func _criar_emissores() -> void:
	var cores := [Color(0.62, 0.42, 0.22), Color(0.6, 0.6, 0.63), Color(0.55, 0.6, 0.68)]
	for c in cores:
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(1.0, 0.8, 1.0)
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 75.0
		pm.initial_velocity_min = 2.5
		pm.initial_velocity_max = 6.5
		pm.gravity = Vector3(0, -16, 0)
		pm.angular_velocity_min = -540.0
		pm.angular_velocity_max = 540.0
		pm.scale_min = 0.5
		pm.scale_max = 1.4
		pm.color = c
		var curva := CurveTexture.new()
		var cv := Curve.new()
		cv.add_point(Vector2(0, 1))
		cv.add_point(Vector2(0.75, 1))
		cv.add_point(Vector2(1, 0))
		curva.curve = cv
		pm.scale_curve = curva
		_proc.append(pm)
	var malha := BoxMesh.new()
	malha.size = Vector3(0.22, 0.1, 0.16)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	malha.material = mat
	for i in POOL_PARTICULAS:
		var g := GPUParticles3D.new()
		g.one_shot = true
		g.emitting = false
		g.amount = 18
		g.lifetime = 1.1
		g.explosiveness = 0.95
		g.local_coords = false
		g.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.draw_pass_1 = malha
		g.process_material = _proc[0]
		add_child(g)
		_emissores.append(g)
