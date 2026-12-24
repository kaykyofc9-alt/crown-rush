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
var grama: YamatoGrama
var construcoes: YamatoConstrucoes
var carros: Carros
## Vagas de buggy: 1 a cada 3 carros parados vira buggy (mesmo ponto da rua, já livre).
var vagas_veiculos: Array[Transform3D] = []
const BUGGY_CADA := 3

func setup(p_map: YamatoMap, p_quality: int) -> void:
	map = p_map
	quality = p_quality
	var f := FileAccess.open(DIR + "rio_nivel.bin", FileAccess.READ)
	_n = L.GRID + 1
	_river = f.get_buffer(_n * _n * 4).to_float32_array()
	construcoes = YamatoConstrucoes.new()
	construcoes.name = "Construcoes"
	add_child(construcoes)
	Diagnostico.marca("carrega construcoes")
	construcoes.setup(DIR, quality)
	loot_points = construcoes.loot_points
	vegetacao = YamatoVegetacao.new()
	vegetacao.name = "Vegetacao"
	add_child(vegetacao)
	Diagnostico.marca("carrega vegetacao")
	vegetacao.setup(DIR, Settings.qualidade_vegetacao(), construcoes.decor)
	grama = YamatoGrama.new()
	grama.name = "Grama"
	add_child(grama)
	Diagnostico.marca("carrega grama")
	if not CenarioRede.sem_visual:
		grama.setup(map, Settings.qualidade_grama())
	grama.auto = Settings.grama_auto
	grama.alvo_fps = clampf(float(Settings.fps_limit if Settings.fps_limit > 0 else 60), 30.0, 60.0)
	Settings.changed.connect(_config_mudou)
	carros = Carros.new()
	carros.name = "Carros"
	add_child(carros)
	var dados := construcoes.carros
	var resto := PackedFloat32Array()
	for i in range(0, dados.size(), 7):
		if (i / 7) % BUGGY_CADA == 1:
			vagas_veiculos.append(Transform3D(Basis(Vector3.UP, dados[i + 3]), Vector3(dados[i], dados[i + 1], dados[i + 2])))
		else:
			resto.append_array(dados.slice(i, i + 7))
	carros.setup(resto)
	Diagnostico.marca("mapa carregado")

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

func _config_mudou() -> void:
	if grama and not CenarioRede.sem_visual:
		grama.auto = Settings.grama_auto
		if Settings.qualidade_grama() != grama.quality:
			grama.aplicar_qualidade(Settings.qualidade_grama())

func update_streaming(cam: Vector3, high: bool) -> void:
	vegetacao.update_streaming(cam, high)
	grama.update_streaming(cam, high)
	construcoes.update_streaming(cam, high)
