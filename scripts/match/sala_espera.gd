class_name SalaEspera
extends Node3D
## Sala de espera: plataforma flutuando no céu, acima da ilha, onde todos (jogador + bots)
## aparecem antes do balão. O mapa já está carregado, então a troca para o balão é
## instantânea. Sem dano (arena.aquecendo = true); há armas de treino no chão.

const TAM := 38.0
var centro := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _rumo := {}      # Actor -> [direção (yaw), tempo até mudar]

func montar(p_centro: Vector3) -> void:
	centro = p_centro
	_rng.randomize()
	var corpo := StaticBody3D.new()
	corpo.collision_layer = 1
	add_child(corpo)
	# piso
	_caixa(corpo, Vector3(0, -0.5, 0), Vector3(TAM, 1.0, TAM), Color(0.36, 0.3, 0.55), true)
	_caixa(corpo, Vector3(0, -1.6, 0), Vector3(TAM - 4.0, 1.2, TAM - 4.0), Color(0.25, 0.2, 0.42), false)
	# faixas do piso (xadrez suave)
	for i in 5:
		_caixa(null, Vector3(-TAM * 0.4 + i * TAM * 0.2, 0.01, 0), Vector3(TAM * 0.08, 0.02, TAM - 2.0), Color(0.45, 0.38, 0.68), false)
	# bordas: mureta visível + parede invisível alta (ninguém cai)
	for s in [-1.0, 1.0]:
		_caixa(corpo, Vector3(s * TAM * 0.5, 0.45, 0), Vector3(0.6, 0.9, TAM), Color(1.0, 0.78, 0.25), true)
		_caixa(corpo, Vector3(0, 0.45, s * TAM * 0.5), Vector3(TAM, 0.9, 0.6), Color(1.0, 0.78, 0.25), true)
		_parede(corpo, Vector3(s * TAM * 0.5, 4.0, 0), Vector3(0.6, 8.0, TAM))
		_parede(corpo, Vector3(0, 4.0, s * TAM * 0.5), Vector3(TAM, 8.0, 0.6))
	# caixotes e rampinha para pular
	for p in [Vector3(-9, 0.6, -8), Vector3(10, 0.6, 7), Vector3(-11, 0.6, 9), Vector3(8, 0.6, -11)]:
		_caixa(corpo, p, Vector3(1.6, 1.2, 1.6), Color(0.62, 0.4, 0.2), true)
	_caixa(corpo, Vector3(0, 1.0, -13), Vector3(8, 2.0, 3), Color(0.45, 0.42, 0.6), true)
	# alvos de treino
	for x in [-6.0, 0.0, 6.0]:
		_caixa(corpo, Vector3(x, 1.2, -17.5), Vector3(1.2, 2.4, 0.2), Color(0.95, 0.95, 0.95), true)
		_caixa(null, Vector3(x, 1.5, -17.38), Vector3(0.6, 0.6, 0.05), Color(0.9, 0.2, 0.2), false)
	global_position = centro

func _caixa(corpo: StaticBody3D, pos: Vector3, tam: Vector3, cor: Color, colide: bool) -> void:
	var b := BoxMesh.new()
	b.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = Toon.mat(cor, 0.0, false)
	mi.position = pos
	add_child(mi)
	if colide and corpo:
		_parede(corpo, pos, tam)

func _parede(corpo: StaticBody3D, pos: Vector3, tam: Vector3) -> void:
	var sh := BoxShape3D.new()
	sh.size = tam
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = pos
	corpo.add_child(cs)

## Ponto livre para nascer na plataforma.
func ponto(i: int) -> Vector3:
	var a := i * 2.399
	var r := 2.5 + sqrt(float(i)) * 2.1
	return centro + Vector3(cos(a) * minf(r, TAM * 0.42), 0.3, sin(a) * minf(r, TAM * 0.42))

## Bots andam, correm e pulam à toa enquanto esperam.
func vagar(a: Actor, delta: float) -> void:
	if not _rumo.has(a):
		_rumo[a] = [_rng.randf() * TAU, 0.0]
	var r: Array = _rumo[a]
	r[1] -= delta
	if r[1] <= 0.0:
		r[0] = _rng.randf() * TAU
		r[1] = _rng.randf_range(0.8, 3.0)
		# volta para o centro se estiver perto da borda
		var off := a.global_position - centro
		if Vector2(off.x, off.z).length() > TAM * 0.36:
			r[0] = atan2(off.x, off.z)
	a.yaw = lerp_angle(a.yaw, r[0], 0.1)
	var parado: bool = fmod(r[1], 1.7) < 0.35
	a.input.move = Vector2.ZERO if parado else Vector2(0, 1)
	a.input.sprint = _rng.randf() < 0.4
	if _rng.randf() < delta * 0.35:
		a.input.jump_pressed = true
