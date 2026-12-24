class_name GradeEspacial
extends RefCounted
## Participantes por célula do mapa: cada um só procura inimigos nas células em volta, sem
## percorrer a partida inteira. Serve para qualquer raio (sniper olha mais células).

var celula: float
var _celulas := {}                    # Vector2i -> Array[Actor]
var _onde := {}                       # Actor -> Vector2i

func _init(p_celula: float) -> void:
	celula = p_celula

func mover(a: Actor) -> void:
	var p := a.global_position
	var c := Vector2i(floori(p.x / celula), floori(p.z / celula))
	var antes: Variant = _onde.get(a)
	if antes == c:
		return
	if antes != null:
		(_celulas[antes] as Array).erase(a)
	if not _celulas.has(c):
		_celulas[c] = []
	(_celulas[c] as Array).append(a)
	_onde[a] = c

func tirar(a: Actor) -> void:
	if _onde.has(a):
		(_celulas[_onde[a]] as Array).erase(a)
		_onde.erase(a)

## Quem está a até "raio" de "p" (preenche "saida", que é reaproveitada por quem chama).
func perto(p: Vector3, raio: float, saida: Array[Actor]) -> void:
	saida.clear()
	var r2 := raio * raio
	var x0 := floori((p.x - raio) / celula)
	var x1 := floori((p.x + raio) / celula)
	var z0 := floori((p.z - raio) / celula)
	var z1 := floori((p.z + raio) / celula)
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			var lista: Variant = _celulas.get(Vector2i(x, z))
			if lista == null:
				continue
			for a: Actor in lista:
				if a.global_position.distance_squared_to(p) <= r2:
					saida.append(a)
