@tool
extends Node3D
## As cenas partilham malhas e formas, mas cada instância tem seus próprios marcadores.
const Plantas := preload("res://scripts/buildings/pilotos.gd")
const Urbanas := preload("res://scripts/buildings/urbanas.gd")
@export_enum("biblioteca","escola","castelo","hospital","hotel","delegacia","bombeiros","prefeitura","residencial","residencial_grande","arranha_ceu","casa_sunset","torre_neo","casa_tropical","chale_gelo","casa_adobe","galpao_ferro","loja_crow","terminal_aero","lab_omega","vestiario_arena") var tipo := "biblioteca"
static var _cache := {}
var dados: Dictionary
var loot: Array[Vector3] = []
var cobertura: Array[Vector3] = []
var _gerado: Node3D
var registro: Dictionary
var rotas := preload("res://scripts/buildings/rotas.gd").new()
var _interior: Node3D
var _estrutura: GeometryInstance3D
var _panorama: GeometryInstance3D

func registrar(local: Dictionary, alcance: float) -> void:
	registro = local
	rotas.montar(tipo, dados)
	if CenarioRede.sem_visual:
		return
	if _panorama:
		_panorama.visibility_range_end = alcance
	else:
		_estrutura.visibility_range_end = alcance
	_interior.visible = false

func atualizar_visibilidade(cam: Vector3, alto: bool, alcance: float) -> void:
	var dist := cam.distance_squared_to(global_position)
	visible = dist < alcance * alcance
	if _panorama:
		var troca := Urbanas.TROCA + (-8.0 if _panorama.visible else 8.0)
		var longe := dist > troca*troca
		_panorama.visible = longe
		_estrutura.visible = not longe
	var limite := KitConstrucao.MOBILIA + (6.0 if _interior.visible else 0.0)
	_interior.visible = not alto and dist < limite * limite

func _ready() -> void:
	construir()

func construir() -> void:
	if is_instance_valid(_gerado):
		_gerado.free()
	if not _cache.has(tipo):
		var planta := Plantas.new() if tipo in ["biblioteca","escola","castelo"] else Urbanas.new()
		_cache[tipo] = planta.gerar(tipo)
	dados = _cache[tipo]
	loot.assign(dados.loot)
	cobertura.assign(dados.cobertura)
	_gerado = Node3D.new()
	_gerado.name = "Construcao"
	add_child(_gerado)
	var interior := Node3D.new()
	_interior = interior
	interior.name = "Interior"
	_gerado.add_child(interior)
	if CenarioRede.sem_visual:
		dados.malhas = {}
	for chave in dados.malhas:
		var par: Array = dados.malhas[chave]
		var mi: GeometryInstance3D
		if par[0] is MultiMesh:
			var repetido := MultiMeshInstance3D.new()
			repetido.multimesh = par[0]
			mi = repetido
		else:
			var unico := MeshInstance3D.new()
			unico.mesh = par[0]
			mi = unico
		mi.name = chave
		# LOD por subtração. A estrutura de longe conserva as aberturas e a silhueta.
		if chave == Urbanas.DISTANTE:
			_panorama = mi
			mi.visible = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif chave == KitConstrucao.CASCA:
			_estrutura = mi
		else:
			mi.visibility_range_end = KitConstrucao.MOBILIA if par[1] else KitConstrucao.ALCANCE
			mi.visibility_range_end_margin = 3.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(interior if par[1] else _gerado).add_child(mi)
	var corpo := StaticBody3D.new()
	corpo.name = "Fisica"
	corpo.collision_layer = 1
	corpo.collision_mask = 0
	_gerado.add_child(corpo)
	# Um corpo com formas locais evita centenas de nós CollisionShape3D.
	for par in dados.formas:
		var dono := corpo.create_shape_owner(corpo)
		corpo.shape_owner_set_transform(dono,par[0])
		corpo.shape_owner_add_shape(dono,par[1])
	# Pisos, degraus, telhados e peças visuais sem caixa (tools/yamato/gerar_colisao_visual.gd).
	var visual := "res://maps/yamato/colisao/local_%s.res" % tipo
	if ResourceLoader.exists(visual):
		var dono_v := corpo.create_shape_owner(corpo)
		corpo.shape_owner_add_shape(dono_v, load(visual))
	for ponto in loot:
		var marcador := Marker3D.new()
		marcador.position = ponto
		marcador.add_to_group("loot_construcao")
		_gerado.add_child(marcador)
	for ponto in cobertura:
		var marcador := Marker3D.new()
		marcador.position = ponto
		marcador.add_to_group("cobertura_construcao")
		_gerado.add_child(marcador)
