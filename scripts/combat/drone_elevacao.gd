class_name DroneElevacao
extends Node3D
## Drone Crow Lift: segurado acima da cabeça, sobe o personagem 25 m a 10 m/s e, no topo,
## abre o planador. Tem 100 de vida (tiros e explosões o acertam: esfera analítica na lista
## de barreiras do EscudoEnergia). Destruído no meio da subida: o personagem cai e leva
## dano de queda normal. Recarga de 30 s. Não funciona com escudo ligado nem sob teto.
const D := preload("res://scripts/data/escudo_dados.gd")

enum Fase { PARADO, ARMANDO, SUBINDO }
var dono: Actor
var fase := Fase.PARADO
var vida := D.DRONE_VIDA
var recarga_ate := 0.0
var _t := 0.0
var _y_alvo := 0.0
var _modelo: Node3D
var _helices: Array[Node3D] = []
var usos := 0
var destruidos := 0

func _init(p_dono: Actor) -> void:
	dono = p_dono
	name = "Drone"

func _ready() -> void:
	_modelo = _montar()
	_modelo.visible = false
	add_child(_modelo)

func ativo() -> bool:
	return fase != Fase.PARADO

func recarga_restante() -> float:
	return maxf(0.0, recarga_ate - EscudoEnergia.agora())

## Motivo de não poder usar agora ("" = pode).
func impedimento() -> String:
	if fase != Fase.PARADO:
		return "em uso"
	if recarga_restante() > 0.0:
		return "recarregando"
	if dono.state != Actor.State.GROUND or dono.veiculo != null or not dono.alive:
		return "só no chão"
	if dono.escudo and dono.escudo.ligado():
		return "desligue o escudo"
	var cabeca := dono.global_position + Vector3.UP * 1.8
	var q := PhysicsRayQueryParameters3D.create(cabeca, cabeca + Vector3.UP * D.DRONE_TETO_FOLGA, Actor.LAYER_WORLD, [dono.get_rid()])
	if not dono.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return "teto em cima"
	return ""

func usar() -> bool:
	if impedimento() != "":
		return false
	fase = Fase.ARMANDO
	_t = 0.0
	vida = D.DRONE_VIDA
	usos += 1
	_modelo.visible = true
	_modelo.position = Vector3(0, 2.6, 0)
	_modelo.scale = Vector3.ONE * 0.2
	if not EscudoEnergia.barreiras.has(self):
		EscudoEnergia.barreiras.append(self)
	Sfx.play_at("drone_ligar", dono.global_position, 0.0 if dono.is_player else -6.0)
	return true

## Chamado pelo Actor a cada passo de física enquanto ativo(). Devolve true se controlou
## o movimento (o Actor não roda o movimento normal nesse passo).
func conduzir(delta: float) -> bool:
	_t += delta
	for h in _helices:
		h.rotate_y(delta * 40.0)
	if not dono.alive:
		_encerrar(false)
		return false
	if fase == Fase.ARMANDO:
		_modelo.scale = Vector3.ONE * lerpf(0.2, 1.0, clampf(_t / D.DRONE_ATIVACAO, 0.0, 1.0))
		_modelo.position.y = lerpf(2.6, 2.15, clampf(_t / D.DRONE_ATIVACAO, 0.0, 1.0))
		if _t >= D.DRONE_ATIVACAO:
			fase = Fase.SUBINDO
			_y_alvo = dono.global_position.y + D.DRONE_ALTURA
		return false   # armando: o personagem ainda está no chão
	# subindo: velocidade vertical fixa, um pouco de controle lateral
	var dir := dono._wish_dir() * 3.0
	dono.velocity = Vector3(dir.x, D.DRONE_VELOCIDADE, dir.z)
	dono.move_and_slide()
	var bateu := dono.is_on_ceiling()
	if not bateu:
		var cabeca := dono.global_position + Vector3.UP * 2.6
		var q := PhysicsRayQueryParameters3D.create(cabeca, cabeca + Vector3.UP * 0.5, Actor.LAYER_WORLD, [dono.get_rid()])
		bateu = not dono.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if dono.global_position.y >= _y_alvo or bateu or _t > D.DRONE_ATIVACAO + D.DRONE_ALTURA / D.DRONE_VELOCIDADE + 1.0:
		_encerrar(true)
	return true

## Fim da subida: no topo abre o planador; destruído/interrompido: cai.
func _encerrar(planar: bool) -> void:
	var subindo := fase == Fase.SUBINDO
	fase = Fase.PARADO
	recarga_ate = EscudoEnergia.agora() + D.DRONE_RECARGA
	EscudoEnergia.barreiras.erase(self)
	_modelo.visible = false
	if not dono.alive or not subindo:
		return
	if planar and dono.global_position.y - dono.ground_height_below() > dono.movement.glider_min_height:
		dono.velocity.y = 0.0
		dono.state = Actor.State.SKYDIVE
		dono._alternar_planador()
	else:
		# cai como num pulo alto: o dano de queda conta a partir da altura máxima
		dono.state = Actor.State.GROUND
		dono.velocity.y = minf(dono.velocity.y, 0.0)

func cruzar(a: Vector3, b: Vector3) -> float:
	if fase == Fase.PARADO:
		return -1.0
	var c := _modelo.global_position
	var d := b - a
	var m := a - c
	var A := d.dot(d)
	if A < 1e-8:
		return -1.0
	var B := m.dot(d)
	var C := m.dot(m) - D.DRONE_RAIO_ACERTO * D.DRONE_RAIO_ACERTO
	var disc := B * B - A * C
	if disc < 0.0:
		return -1.0
	var t := (-B - sqrt(disc)) / A
	return t if t >= 0.0 and t <= 1.0 else -1.0

func absorver(dano: float, ponto: Vector3, atacante: Actor) -> float:
	vida -= dano
	Sfx.play_at("escudo_impacto", ponto, -4.0)
	if atacante != null and atacante.arena and atacante.arena.has_method("spawn_impact"):
		atacante.arena.spawn_impact(ponto, (ponto - _modelo.global_position).normalized())
	if vida <= 0.0:
		destruidos += 1
		Sfx.play_at("drone_quebrar", ponto, 0.0)
		if dono.arena and dono.arena.has_method("spawn_explosao_pequena"):
			dono.arena.spawn_explosao_pequena(_modelo.global_position)
		_encerrar(false)
	return 0.0

func _montar() -> Node3D:
	var raiz := Node3D.new()
	var corpo := Color(0.12, 0.13, 0.17)
	var amarelo := Color(1.0, 0.78, 0.15)
	var mi := func(m: Mesh, cor: Color, pos: Vector3, brilho := 0.0) -> MeshInstance3D:
		var x := Toon.mesh_instance(m, Toon.mat(cor, brilho, false), raiz)
		x.position = pos
		x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return x
	var b := BoxMesh.new()
	b.size = Vector3(0.42, 0.12, 0.42)
	mi.call(b, corpo, Vector3.ZERO)
	var topo := CylinderMesh.new()
	topo.top_radius = 0.12
	topo.bottom_radius = 0.18
	topo.height = 0.08
	mi.call(topo, amarelo, Vector3(0, 0.1, 0))
	var olho := SphereMesh.new()
	olho.radius = 0.06
	olho.height = 0.12
	mi.call(olho, Color(0.3, 0.85, 1.0), Vector3(0, -0.02, -0.22), 2.0)
	# alça (o personagem segura por baixo)
	var alca := CylinderMesh.new()
	alca.top_radius = 0.025
	alca.bottom_radius = 0.025
	alca.height = 0.35
	mi.call(alca, corpo, Vector3(0, -0.22, 0))
	for k in 4:
		var ang := PI * 0.25 + PI * 0.5 * k
		var dirv := Vector3(cos(ang), 0, sin(ang))
		var braco := BoxMesh.new()
		braco.size = Vector3(0.05, 0.04, 0.34)
		var br: MeshInstance3D = mi.call(braco, corpo, dirv * 0.3)
		br.rotation.y = -ang + PI * 0.5
		var motor := CylinderMesh.new()
		motor.top_radius = 0.05
		motor.bottom_radius = 0.06
		motor.height = 0.08
		mi.call(motor, amarelo, dirv * 0.46 + Vector3(0, 0.03, 0))
		var helice := Node3D.new()
		helice.position = dirv * 0.46 + Vector3(0, 0.09, 0)
		raiz.add_child(helice)
		var pa := BoxMesh.new()
		pa.size = Vector3(0.36, 0.012, 0.05)
		Toon.mesh_instance(pa, Toon.mat(Color(0.85, 0.88, 0.95), 0.0, false), helice)
		_helices.append(helice)
	return raiz
