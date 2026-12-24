class_name DroneElevacao
extends Node3D
## Drone Crow Lift: o personagem pendura-se na alça com uma mão, sobe 25 m a 10 m/s já indo
## para a frente (o analógico dirige) e, no topo, abre o planador. Tem 100 de vida (tiros e explosões o acertam: esfera analítica na lista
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
var _t_max := 0.0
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

func _exit_tree() -> void:
	EscudoEnergia.barreiras.erase(self)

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
	_modelo.transform = Transform3D(Basis(), Vector3(LADO, ALTO + 0.6, 0))
	_modelo.scale = Vector3.ONE * 0.2
	if not EscudoEnergia.barreiras.has(self):
		EscudoEnergia.barreiras.append(self)
	Sfx.play_at("drone_ligar", dono.global_position, 0.0 if dono.is_player else -6.0)
	return true

## Chamado pelo Actor a cada passo de física enquanto ativo(). Devolve true se controlou
## o movimento (o Actor não roda o movimento normal nesse passo).
func conduzir(delta: float) -> bool:
	_t += delta
	for i in _helices.size():
		_helices[i].rotate_y(delta * (38.0 if i % 2 == 0 else -38.0))
	if not dono.alive:
		_encerrar(false)
		return false
	if fase == Fase.ARMANDO:
		_modelo.scale = Vector3.ONE * lerpf(0.2, 1.0, clampf(_t / D.DRONE_ATIVACAO * 1.6, 0.0, 1.0))
		_modelo.position.y = ALTO + 0.6 * (1.0 - smoothstep(0.0, 1.0, _t / D.DRONE_ATIVACAO))
		_segurar(clampf(_t / D.DRONE_ATIVACAO, 0.05, 1.0))
		if _t >= D.DRONE_ATIVACAO:
			fase = Fase.SUBINDO
			# debaixo d'água: primeiro puxa até a superfície, e a subida conta a partir dela
			_y_alvo = maxf(dono.global_position.y, dono.agua.superficie) + D.DRONE_ALTURA
			_t_max = _t + (_y_alvo - dono.global_position.y) / D.DRONE_VELOCIDADE + 1.0
		return false   # armando: o personagem ainda está no chão
	# subindo: vertical fixa; na horizontal vai para a frente e obedece ao analógico
	var dir := dono._wish_dir()
	var alvo := dir * D.DRONE_DIRIGIR if dir.length() > 0.1 else -dono.global_basis.z * D.DRONE_AVANCO
	var hv := Vector3(dono.velocity.x, 0.0, dono.velocity.z).move_toward(alvo, D.DRONE_ACELERA * delta)
	dono.velocity = Vector3(hv.x, D.DRONE_VELOCIDADE, hv.z)
	# o drone inclina para onde vai, como um de verdade
	var loc := dono.global_basis.inverse() * hv
	var giro := Basis.from_euler(Vector3(clampf(loc.z * 0.03, -0.24, 0.24), 0.0, clampf(-loc.x * 0.03, -0.24, 0.24)))
	_modelo.basis = _modelo.basis.orthonormalized().slerp(giro, 1.0 - exp(-delta * 7.0))
	_modelo.position = Vector3(LADO, ALTO + sin(_t * 9.0) * 0.012, 0)
	_segurar(1.0)
	dono._slide()          # respeita o passo dobrado dos bots distantes
	var bateu := dono.is_on_ceiling()
	if not bateu:
		var cabeca := dono.global_position + Vector3.UP * 2.6
		var q := PhysicsRayQueryParameters3D.create(cabeca, cabeca + Vector3.UP * 0.5, Actor.LAYER_WORLD, [dono.get_rid()])
		bateu = not dono.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if dono.global_position.y >= _y_alvo or bateu or _t > _t_max:
		_encerrar(true)
	return true

## Drone de outro jogador numa partida online: só aparece no lugar certo; quem conduz é o servidor.
func mostrar_rede(delta: float) -> void:
	if fase == Fase.PARADO:
		fase = Fase.SUBINDO
		_t = 0.0
		_modelo.visible = true
		_modelo.scale = Vector3.ONE
		EscudoEnergia.barreiras.append(self)
		Sfx.play_at("drone_ligar", dono.global_position, -6.0)
	_t += delta
	for i in _helices.size():
		_helices[i].rotate_y(delta * (38.0 if i % 2 == 0 else -38.0))
	_modelo.position = Vector3(LADO, ALTO + sin(_t * 9.0) * 0.012, 0)
	_segurar(1.0)

func esconder_rede() -> void:
	fase = Fase.PARADO
	_modelo.visible = false
	dono.visual.drone = 0.0
	EscudoEnergia.barreiras.erase(self)

const LADO := 0.06     # o drone fica um pouco para o lado da mão direita
const ALTO := 2.42     # altura do centro do drone acima dos pés
const ALCA := Vector3(0, -0.42, 0)

## Diz ao corpo onde está a alça (o visual olha para +Z; o Actor, para -Z).
func _segurar(peso: float) -> void:
	var g := _modelo.position + _modelo.basis.orthonormalized() * ALCA
	dono.visual.drone = peso
	dono.visual.drone_mao = Vector3(-g.x, g.y, -g.z)

## Fim da subida: no topo abre o planador; destruído/interrompido: cai.
func _encerrar(planar: bool) -> void:
	var subindo := fase == Fase.SUBINDO
	fase = Fase.PARADO
	recarga_ate = EscudoEnergia.agora() + D.DRONE_RECARGA
	EscudoEnergia.barreiras.erase(self)
	_modelo.visible = false
	dono.visual.drone = 0.0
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

## Drone de carga (tools/itens/gerar_itens.gd): uma malha para o corpo e quatro hélices.
func _montar() -> Node3D:
	var raiz := Node3D.new()
	var mat := LootPickup.material_realista()
	var corpo := Toon.mesh_instance(LootPickup.malha_pronta("drone"), mat, raiz)
	corpo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 4:
		var ang := PI * 0.25 + PI * 0.5 * k
		var h := Toon.mesh_instance(LootPickup.malha_pronta("helice"), mat, raiz, Vector3(cos(ang) * 0.47, 0.07, sin(ang) * 0.47))
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_helices.append(h)
	return raiz
