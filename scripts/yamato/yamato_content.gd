class_name YamatoContent
extends Node3D
## Conteúdo do Yamatō por bloco de 250 m: vegetação (MultiMesh), construções e detalhes.
## Os dados vêm de res://maps/yamato/ (gerados offline).
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"

var map: YamatoMap
var quality := 1
var loot_points: Array[Vector3] = []
var _river := PackedFloat32Array()
var _n := 0
var vegetacao: YamatoVegetacao
var construcoes: YamatoConstrucoes
var carros: Carros

func setup(p_map: YamatoMap, p_quality: int) -> void:
	map = p_map
	quality = p_quality
	var f := FileAccess.open(DIR + "rio_nivel.bin", FileAccess.READ)
	_n = L.GRID + 1
	_river = f.get_buffer(_n * _n * 4).to_float32_array()
	construcoes = YamatoConstrucoes.new()
	construcoes.name = "Construcoes"
	add_child(construcoes)
	construcoes.setup(DIR, quality)
	loot_points = construcoes.loot_points
	vegetacao = YamatoVegetacao.new()
	vegetacao.name = "Vegetacao"
	add_child(vegetacao)
	vegetacao.setup(DIR, Settings.qualidade_vegetacao(), construcoes.decor)
	carros = Carros.new()
	carros.name = "Carros"
	add_child(carros)
	carros.setup(construcoes.carros)

## Golpe de picareta no cenário (árvores, pedras, carros). Vazio = não é destrutível.
func golpear(collider: Object, forma: int, ponto: Vector3, dano: float) -> Dictionary:
	var r := vegetacao.golpear(collider, forma, dano)
	if r.is_empty():
		r = carros.golpear(collider, dano)
	return r

func consultar(collider: Object, forma: int) -> Dictionary:
	var r := vegetacao.consultar(collider, forma)
	if r.is_empty():
		r = carros.consultar(collider)
	return r

func is_water(x: float, z: float) -> bool:
	var c := L.px(L.LAKE_PX)
	var d := Vector2(x, z) - c
	if pow(d.x / L.LAKE_RX, 2.0) + pow(d.y / L.LAKE_RZ, 2.0) < 1.0 and map.height_at(x, z) < L.LAKE_LEVEL:
		return true
	var ix := clampi(int((x + L.MAP_SIZE * 0.5) / L.CELL + 0.5), 0, _n - 1)
	var iz := clampi(int((z + L.MAP_SIZE * 0.5) / L.CELL + 0.5), 0, _n - 1)
	return _river[iz * _n + ix] > map.height_at(x, z)

func update_streaming(cam: Vector3, high: bool) -> void:
	vegetacao.update_streaming(cam, high)
	construcoes.update_streaming(cam, high)
