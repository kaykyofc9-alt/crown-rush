class_name GameMap
extends Node3D
## Interface comum dos mapas (Ilha da Coroa, Yamatō). A partida só conversa com isto.

var loot_points: Array[Vector3] = []
## [{name, pos: Vector3, radius}]
var village_info: Array = []
var map_name := "Mapa"

func build(_rules: MatchConfig, _seed_value: int, _quality: int) -> void:
	pass

func height_at(_x: float, _z: float) -> float:
	return 0.0

## Regiões de água do mapa (WaterManager consulta). Padrão: mar na altura zero.
func corpos_agua() -> Array[WaterBody]:
	return [WaterBody.plano(preload("res://resources/water/oceano.tres"), 0.0)]

## Materiais de água que recebem o relógio das ondas e a cor do céu.
func materiais_agua() -> Array[ShaderMaterial]:
	return []

## Malha do mar que acompanha a câmera (null = fixa).
func malha_oceano() -> MeshInstance3D:
	return null

func is_land(x: float, z: float) -> bool:
	return height_at(x, z) > 1.2

func random_land_point(_rng: RandomNumberGenerator, _max_r := 230.0) -> Vector3:
	return Vector3.ZERO

func region_name(pos: Vector3) -> String:
	for v in village_info:
		var p: Vector3 = v.pos
		if Vector2(pos.x, pos.z).distance_to(Vector2(p.x, p.z)) < v.radius + 25.0:
			return v.name
	return map_name

## Chamado todo quadro pela partida com a posição da câmera (carregamento por blocos).
func update_streaming(_camera_pos: Vector3) -> void:
	pass

## Ajusta céu, névoa e luz do mapa.
func configure_environment(_env: Environment, _sun: DirectionalLight3D, _quality: int) -> void:
	pass

## Regiões que só aparecem no mapa e no nome do lugar: [{name, pos, radius}]
var distritos: Array = []

## Limites do mapa no mundo (X, Z): a carta do minimapa cobre exatamente isto.
var lado_mapa := 640.0
func limites_mapa() -> Rect2:
	return Rect2(-lado_mapa * 0.5, -lado_mapa * 0.5, lado_mapa, lado_mapa)

## Carta do minimapa (null = fundo liso).
func minimap_texture() -> Texture2D:
	return null

## Golpe de picareta num objeto do cenário. {} = não destrutível.
func consultar(_collider: Object, _forma: int) -> Dictionary:
	return {}

func golpear(_collider: Object, _forma: int, _ponto: Vector3, _dano: float) -> Dictionary:
	return {}
