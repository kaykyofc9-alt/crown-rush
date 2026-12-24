class_name DestructiblePiece
extends StaticBody3D
## Peça destrutível (bloco, parede, piso, rampa ou pilar) — também serve para objetos do
## cenário. Tem vida própria, fica registrada na grade do BuildingGridManager e, ao ser
## destruída, avisa a grade, que derruba em cadeia tudo o que perdeu ligação com o chão.
##
## Pode ser usada de dois jeitos:
##  • pronta: sem filhos, ela monta a própria malha e colisão a partir de `forma`/`material_type`;
##  • acoplada: com MeshInstance3D/CollisionShape3D próprios como filhos (usa o 1º MeshInstance3D
##    como visual para o "tranco" e o escurecimento de dano).
## Grupo: "destructible". Camada de colisão: 1 (mundo), a mesma das paredes do mapa.

signal piece_destroyed(piece: DestructiblePiece)
signal damaged(piece: DestructiblePiece, amount: float, is_weakpoint: bool)

enum MaterialType { MADEIRA, PEDRA, METAL }
enum Forma { BLOCO, PAREDE, PISO, RAMPA, PILAR }

## Tamanho de uma célula da grade (m): 2,5 × 2,0 × 2,5.
const CELULA := Vector3(2.5, 2.0, 2.5)
const NOMES_MATERIAL := ["Madeira", "Pedra", "Metal"]
const _CORES := [Color(0.66, 0.45, 0.24), Color(0.5, 0.5, 0.55), Color(0.5, 0.56, 0.64)]

## Vida máxima. 0 = padrão do material × forma (DestruicaoDados).
@export var max_hp := 0.0
@export var material_type: MaterialType = MaterialType.MADEIRA
@export var forma: Forma = Forma.BLOCO
## Peça apoiada direto no terreno (âncora da sustentação).
@export var is_grounded := false
@export var grid_coordinates := Vector3i.ZERO
## Calcula `grid_coordinates` pela posição global (útil ao montar peças à mão no editor).
@export var coords_automaticas := false
## Parapeito no piso: bordas Norte (-Z), Sul (+Z), Leste (+X), Oeste (-X).
@export_flags("Norte", "Sul", "Leste", "Oeste") var parapeito := 0

var hp := 0.0
var destruida := false
## Já está na fila do desmoronamento (não conta como apoio).
var condenada := false
var visual: Node3D
var _tw: Tween
var _estagio := 0

static var _malhas := {}
static var _colisoes := {}
static var _mats: Array[StandardMaterial3D] = []

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group("destructible")
	if max_hp <= 0.0:
		max_hp = DestruicaoDados.HP_MATERIAL[material_type] * DestruicaoDados.MULT_FORMA[forma]
	hp = max_hp
	for c in get_children():
		if c is MeshInstance3D:
			visual = c
			break
	if visual == null:
		_montar()
	if coords_automaticas:
		grid_coordinates = coords_de(global_position)
	BuildingGridManager.register_piece(grid_coordinates, self)

func _exit_tree() -> void:
	BuildingGridManager.unregister_piece(grid_coordinates, self)

## Coordenada da grade de um ponto do mundo (base da célula).
static func coords_de(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x / CELULA.x), floori(p.y / CELULA.y + 0.001), roundi(p.z / CELULA.z))

func nome() -> String:
	return NOMES_MATERIAL[material_type]

## Centro visual da peça (para efeitos).
func centro() -> Vector3:
	return global_transform * Vector3(0, 0.1 if forma == Forma.PISO else CELULA.y * 0.5, 0)

# ---------------------------------------------------------------- dano
## Aplica dano. O ponto fraco dobra. Devolve o dano aplicado.
func take_damage(amount: float, is_weakpoint := false) -> float:
	if destruida or amount <= 0.0:
		return 0.0
	var dano := amount * (2.0 if is_weakpoint else 1.0)
	hp -= dano
	if CenarioRede.so_ver:
		hp = maxf(hp, 1.0)
	damaged.emit(self, dano, is_weakpoint)
	if hp <= 0.0:
		destroy()
		return dano
	_sacudir(is_weakpoint)
	# escurece em 3 estágios conforme a vida cai (material compartilhado, sem custo extra)
	var est := 0 if hp > max_hp * 0.66 else (1 if hp > max_hp * 0.33 else 2)
	if est != _estagio and visual is GeometryInstance3D:
		_estagio = est
		(visual as GeometryInstance3D).material_override = material_estagio(est)
	return dano

## Destrói a peça: tira a colisão na hora, avisa a grade (sustentação), solta partículas
## e some com uma animação curta antes do queue_free().
func destroy() -> void:
	if destruida:
		return
	destruida = true
	if not condenada:           # as que caem em cadeia cada aparelho calcula igual
		CenarioRede.contar(["p", grid_coordinates])
	collision_layer = 0
	for c in get_children():
		if c is CollisionShape3D:
			c.set_deferred("disabled", true)
	BuildingGridManager.unregister_piece(grid_coordinates, self)
	BuildingGridManager.efeito_destruicao(centro(), material_type)
	piece_destroyed.emit(self)
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(visual, "scale", Vector3(1.06, 0.15, 1.06), 0.14).set_ease(Tween.EASE_IN)
	_tw.tween_callback(queue_free)

func _sacudir(forte: bool) -> void:
	if visual == null:
		return
	if _tw:
		_tw.kill()
	visual.scale = Vector3.ONE
	_tw = create_tween()
	_tw.tween_property(visual, "scale", Vector3.ONE * (0.88 if forte else 0.92), 0.04)
	_tw.tween_property(visual, "scale", Vector3.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# ---------------------------------------------------------------- visual e colisão
func _montar() -> void:
	# o visual fica no centro da peça para o "tranco" encolher em volta do meio
	var c := _centro_local(forma)
	var mi := MeshInstance3D.new()
	mi.mesh = malha(forma, material_type, parapeito)
	mi.position = c
	mi.material_override = material_estagio(0)
	mi.visibility_range_end = 260.0
	add_child(mi)
	visual = mi
	for s in colisao(forma, parapeito):
		var cs := CollisionShape3D.new()
		cs.shape = s[0]
		cs.transform = s[1]
		add_child(cs)

static func _centro_local(f: Forma) -> Vector3:
	return Vector3(0, 0.1, 0) if f == Forma.PISO else Vector3(0, CELULA.y * 0.5, 0)

## Material de vértice (cor por peça) com 3 estágios de dano: inteiro, rachado, quase caindo.
static func material_estagio(e: int) -> StandardMaterial3D:
	if _mats.is_empty():
		for k in 3:
			var m := LootPickup.material_item().duplicate() as StandardMaterial3D
			m.albedo_color = Color.WHITE.darkened(k * 0.2)
			_mats.append(m)
	return _mats[e]

## Caixas (centro, tamanho, rotação X) de cada forma, no espaço da peça (base da célula).
static func _caixas(f: Forma, borda: int) -> Array:
	var cx := CELULA.x
	var cy := CELULA.y
	var r: Array = []
	match f:
		Forma.BLOCO:
			r.append([Vector3(0, cy * 0.5, 0), Vector3(cx, cy, cx), 0.0])
		Forma.PAREDE:
			r.append([Vector3(0, cy * 0.5, 0), Vector3(cx, cy, 0.22), 0.0])
		Forma.PILAR:
			r.append([Vector3(0, cy * 0.5, 0), Vector3(0.42, cy, 0.42), 0.0])
		Forma.PISO:
			r.append([Vector3(0, 0.1, 0), Vector3(cx, 0.2, cx), 0.0])
			var h := 1.0
			if borda & 1:
				r.append([Vector3(0, 0.2 + h * 0.5, -cx * 0.5 + 0.08), Vector3(cx, h, 0.16), 0.0])
			if borda & 2:
				r.append([Vector3(0, 0.2 + h * 0.5, cx * 0.5 - 0.08), Vector3(cx, h, 0.16), 0.0])
			if borda & 4:
				r.append([Vector3(cx * 0.5 - 0.08, 0.2 + h * 0.5, 0), Vector3(0.16, h, cx), 0.0])
			if borda & 8:
				r.append([Vector3(-cx * 0.5 + 0.08, 0.2 + h * 0.5, 0), Vector3(0.16, h, cx), 0.0])
		Forma.RAMPA:
			# sobe de y=0 (borda -Z) até y=altura da célula (borda +Z)
			var comp := sqrt(cx * cx + cy * cy)
			var ang := atan2(cy, cx)
			var n := Vector3(0, cos(ang), -sin(ang))
			r.append([Vector3(0, cy * 0.5, 0) - n * 0.1, Vector3(cx, 0.2, comp), -ang])
	return r

static func colisao(f: Forma, borda: int) -> Array:
	var chave := "%d|%d" % [f, borda]
	if not _colisoes.has(chave):
		var lista := []
		for c in _caixas(f, borda):
			var b := BoxShape3D.new()
			b.size = c[1]
			lista.append([b, Transform3D(Basis(Vector3.RIGHT, c[2]), c[0])])
		_colisoes[chave] = lista
	return _colisoes[chave]

## Malha (uma só, cor por vértice, em cache por forma/material/parapeito). Tábuas/tijolos/chapas
## são faixas mais escuras para cada material ter cara própria.
static func malha(f: Forma, m: MaterialType, borda: int) -> ArrayMesh:
	var chave := "%d|%d|%d" % [f, m, borda]
	if _malhas.has(chave):
		return _malhas[chave]
	var j := LootPickup._Junta.new()
	var cor: Color = _CORES[m]
	var c0 := _centro_local(f)
	for c in _caixas(f, borda):
		var xf := Transform3D(Basis(Vector3.RIGHT, c[2]), c[0] - c0)
		var b := BoxMesh.new()
		b.size = c[1]
		j.add(b, cor, xf)
		# faixas (tábuas / fiadas / reforços) nas duas faces maiores
		var tam: Vector3 = c[1]
		var faixas := 4 if m == MaterialType.MADEIRA else (5 if m == MaterialType.PEDRA else 2)
		var fina := 0
		if tam.z < tam.x and tam.z < tam.y:
			fina = 2
		elif tam.y < tam.x and tam.y < tam.z:
			fina = 1
		elif tam.x < tam.y and tam.x < tam.z:
			fina = 0
		else:
			continue
		for i in range(1, faixas):
			var t := float(i) / faixas - 0.5
			var fb := BoxMesh.new()
			var tf := tam
			var off := Vector3.ZERO
			match fina:
				2:
					tf = Vector3(tam.x * 0.98, 0.05, tam.z + 0.03)
					off = Vector3(0, t * tam.y, 0)
				1:
					tf = Vector3(0.05, tam.y + 0.03, tam.z * 0.98)
					off = Vector3(t * tam.x, 0, 0)
				0:
					tf = Vector3(tam.x + 0.03, 0.05, tam.z * 0.98)
					off = Vector3(0, t * tam.y, 0)
			fb.size = tf
			j.add(fb, cor.darkened(0.3), xf * Transform3D(Basis(), off))
	_malhas[chave] = j.st.commit()
	return _malhas[chave]
