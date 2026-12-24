class_name Cartografia
extends RefCounted
## Conversão entre o mundo e o mapa, num lugar só (minimapa, mapa grande e marcações).
## mapa = 0..1 sobre os limites reais do mapa (a carta cobre exatamente esses limites),
## x para leste (+X) e y para o sul (+Z): norte para cima. Tudo é reversível.

var limites := Rect2(-1500, -1500, 3000, 3000)   # metros, eixos X e Z do mundo
# janela que está sendo mostrada
var centro := Vector2.ZERO     # ponto do mundo no meio da tela
var escala := 1.0              # pixels por metro
var rot := 0.0                 # giro da carta (minimapa que segue a câmera)
var tela := Rect2()            # onde a carta aparece, em pixels

func _init(p_limites: Rect2) -> void:
	limites = p_limites

# ---- mundo <-> mapa (0..1)
func world_to_map(p: Vector3) -> Vector2:
	return (Vector2(p.x, p.z) - limites.position) / limites.size

func map_to_world(m: Vector2) -> Vector2:
	return limites.position + m * limites.size

# ---- mundo (metros, XZ) <-> tela
func ponto(xz: Vector2) -> Vector2:
	return ((xz - centro) * escala).rotated(rot) + tela.get_center()

func mundo(px: Vector2) -> Vector2:
	return (px - tela.get_center()).rotated(-rot) / escala + centro

func world_to_minimap(p: Vector3) -> Vector2:
	return ponto(Vector2(p.x, p.z))

# ---- mapa (0..1) <-> tela
func map_to_screen(m: Vector2) -> Vector2:
	return ponto(map_to_world(m))

func screen_to_map(px: Vector2) -> Vector2:
	return (mundo(px) - limites.position) / limites.size

func dentro(xz: Vector2) -> bool:
	return xz.is_finite() and limites.has_point(xz)
