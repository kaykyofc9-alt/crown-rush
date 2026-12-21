@tool
extends Node3D
## As cenas partilham malhas e formas, mas cada instância tem seus próprios marcadores.
const Plantas := preload("res://scripts/buildings/pilotos.gd")
@export_enum("biblioteca","escola","castelo") var tipo := "biblioteca"
static var _cache := {}
var dados: Dictionary
var loot: Array[Vector3] = []
var cobertura: Array[Vector3] = []
var _gerado: Node3D

func _ready() -> void:
	construir()

func construir() -> void:
	if is_instance_valid(_gerado):
		_gerado.free()
	if not _cache.has(tipo):
		_cache[tipo] = Plantas.new().gerar(tipo)
	dados = _cache[tipo]
	loot.assign(dados.loot)
	cobertura.assign(dados.cobertura)
	_gerado = Node3D.new()
	_gerado.name = "Construcao"
	add_child(_gerado)
	var interior := Node3D.new()
	interior.name = "Interior"
	_gerado.add_child(interior)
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
		if chave != KitConstrucao.CASCA:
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
