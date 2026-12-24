class_name Veiculo
extends CharacterBody3D
## Buggy dirigível (arcade, leve para celular).
##  - Corpo: CharacterBody3D em modo flutuante, só gira em Y; a caixa de colisão começa a
##    0,38 m do chão (sobe guia e meio-fio) e para em 1,05 m (motorista exposto a tiros).
##  - Altura e inclinação: 4 raios (um por roda) -> a carroceria visual assenta no plano
##    das rodas e cada roda acompanha o próprio ponto de apoio (suspensão).
##  - Rodas giram pela distância percorrida / raio; as dianteiras esterçam.
##  - Batida: perda brusca de velocidade contra o cenário -> dano no carro e no motorista.
##  - Atropelamento: personagens dentro da caixa à frente, acima de 4 m/s, levam dano.
## A frente é -Z (igual aos personagens). Números de ajuste em CONFIG.

const CENA := preload("res://assets/carro/buggy.scn")
const CONFIG := {
	"vel_max": 24.0, "vel_re": 7.0, "acel": 9.5, "freio": 22.0, "arrasto": 0.9,
	"entre_eixos": 2.3, "ester_max": 0.55, "ester_vel": 3.2, "aderencia": 7.0,
	"vida": 900.0, "gravidade": 22.0, "susp": 0.14,
	# rampas: gravidade ao longo da encosta (sobe mais devagar, desce mais rápido) e
	# perda de tração em encosta íngreme (normal.y: tração cheia acima de 0,8 = 37°,
	# nenhuma abaixo de 0,64 = 50°: não escala paredão)
	"g_rampa": 9.8, "tracao_cheia": 0.8, "tracao_zero": 0.64,
}
const ASSENTO := Vector3(-0.34, 0.1, 0.25)   # motorista (lado esquerdo)
const SAIDA := Vector3(-1.6, 0.0, 0.3)
const META := ["Roda0", "Roda1", "Roda2", "Roda3"]
## Caixas da parte de cima (centro, tamanho) medidas na malha: arco/para-brisa na frente
## e santantônio atrás do banco.
const GAIOLA := [[Vector3(0, 1.33, -0.8), Vector3(1.5, 0.56, 2.3)], [Vector3(0, 1.3, 1.1), Vector3(1.7, 0.5, 0.5)]]

var arena: Node
var motorista: Actor
var agua: VehicleWaterController
## Câmera de perseguição deste veículo (distância/FOV por velocidade, atraso, curvas).
var perfil_camera: PerfilCameraVeiculo = preload("res://resources/camera/buggy.tres")
var vida: float = CONFIG.vida
var destruido := false
var velocidade := 0.0          # m/s ao longo da frente (negativo = ré)
var ester := 0.0
var _acel_in := 0.0
var _ester_in := 0.0
var _freio_mao := false
var _vy := 0.0
var _no_chao := false
var _visual: Node3D
var _rodas: Array[Node3D] = []
var _giros: Array[Node3D] = []
var _direcoes: Array[Node3D] = []
var _base_rodas: Array[Vector3] = []   # pivôs das rodas no espaço do veículo
var _raios: Array[float] = []
var _som: AudioStreamPlayer3D
var _atropelo := {}            # Actor -> tempo da última pancada
var _t := 0.0
var _batida_t := 0.0
var _gaiola: StaticBody3D
var _caixa: CollisionShape3D
var _parado := 0.0
var _normal := Vector3.UP      # normal do chão sob as rodas (plano dos 4 apoios)
var _incl := Basis()           # inclinação da colisão (espaço do veículo), acompanha o chão

func _ready() -> void:
	collision_layer = Actor.LAYER_WORLD
	collision_mask = Actor.LAYER_WORLD
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group("veiculos")
	agua = VehicleWaterController.new(self, WaterManager.CONFIG)
	var cs := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(1.95, 0.67, 3.95)
	cs.shape = caixa
	cs.position = Vector3(0, 0.715, 0)
	add_child(cs)
	_caixa = cs
	# Gaiola e para-brisa (1,05–1,62 m): só personagens colidem (camada própria), para
	# ninguém atravessar a parte de cima do buggy. Tiros continuam acertando o motorista.
	_gaiola = StaticBody3D.new()
	_gaiola.name = "Gaiola"
	_gaiola.collision_layer = Actor.LAYER_VEICULO
	_gaiola.collision_mask = 0
	for forma in GAIOLA:
		var g := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = forma[1]
		g.shape = bx
		g.position = forma[0]
		_gaiola.add_child(g)
	add_child(_gaiola)
	add_collision_exception_with(_gaiola)
	_visual = Node3D.new()
	_visual.name = "Visual"
	_visual.top_level = true      # transform próprio por tick (interpolado entre ticks)
	add_child(_visual)
	var m: Node3D = CENA.instantiate()
	m.rotation.y = PI          # modelo olha para +Z; o jogo usa -Z como frente
	_visual.add_child(m)
	for i in 4:
		var r := m.get_node(META[i]) as Node3D
		_rodas.append(r)
		_giros.append(r.find_child("Giro", true, false) as Node3D)
		_direcoes.append(r.get_node_or_null("Direcao") as Node3D)
		_base_rodas.append(m.transform * r.position)
		var info: Array = m.get_meta("rodas")
		_raios.append(float(info[i].raio))
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 180.0
	_som = AudioStreamPlayer3D.new()
	_som.stream = Sfx.stream("motor")
	_som.bus = "Efeitos"
	_som.unit_size = 9.0
	_som.max_distance = 90.0
	_som.volume_db = -6.0
	add_child(_som)

## Comandos do motorista: move.y acelera/ré, move.x esterça, freio = pulo segurado.
func vel_maxima() -> float:
	return CONFIG.vel_max

func ester_maximo() -> float:
	return CONFIG.ester_max

func comandar(move: Vector2, freio: bool) -> void:
	_acel_in = clampf(move.y, -1.0, 1.0)
	_ester_in = clampf(move.x, -1.0, 1.0)
	_freio_mao = freio

func pode_entrar(a: Actor) -> bool:
	return not destruido and not agua.apagado and motorista == null and a.alive and a.state == Actor.State.GROUND \
		and a.global_position.distance_to(global_position) < 3.4

func entrar(a: Actor) -> void:
	motorista = a
	a.veiculo = self
	if _som.stream == null:
		_som.stream = Sfx.stream("motor")
	_som.play()
	Sfx.play_at("golpe_metal", global_position, -8.0)

func sair(a: Actor) -> void:
	if motorista != a:
		return
	motorista = null
	a.veiculo = null
	# Sai pelo primeiro lugar em que a cápsula inteira cabe sem tocar no buggy nem no
	# cenário: esquerda, direita, trás, frente; em último caso, em cima do carro.
	var p := _ponto_saida(a)
	a.global_position = p
	a.velocity = velocity * 0.4
	a.global_rotation = Vector3(0, a.yaw, 0)
	a.reset_physics_interpolation()
	_acel_in = 0.0
	_ester_in = 0.0

func _ponto_saida(a: Actor) -> Vector3:
	var space := get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = a.movement.capsule_radius + 0.05
	cap.height = a.movement.stand_height
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = Actor.MASCARA_CORPO
	q.exclude = [a.get_rid()]
	for local in [SAIDA, Vector3(-SAIDA.x, SAIDA.y, SAIDA.z), Vector3(0, 0, 2.75), Vector3(0, 0, -2.75),
			Vector3(-2.2, 0, 1.6), Vector3(2.2, 0, 1.6), Vector3(-2.2, 0, -1.4), Vector3(2.2, 0, -1.4), Vector3(0, 1.75, 0)]:
		var p: Vector3 = global_transform * local
		# assenta no chão do ponto (rampa, meio-fio)
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 2.0, Actor.LAYER_WORLD, [get_rid()]))
		# (nadando sai na altura do banco, não no fundo)
		if not r.is_empty() and not (agua.molhado() and agua.superficie - r.position.y > 1.6):
			p.y = r.position.y
		q.transform = Transform3D(Basis(), p + Vector3(0, cap.height * 0.5 + 0.08, 0))
		if not space.intersect_shape(q, 1).is_empty():
			continue
		# e há caminho livre do banco até lá (não sai atravessando parede)
		var de := global_transform * Vector3(0, 1.2, 0)
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(de, p + Vector3.UP * 1.2, Actor.LAYER_WORLD, [get_rid()])).is_empty():
			continue
		return p + Vector3.UP * 0.05
	return global_transform * Vector3(0, 1.75, 0)

## Motor morto em água funda: o carro boia um pouco, embica e desce até o fundo.
func _afundar(dt: float) -> void:
	var apoios := _sondar_rodas()
	var chao_y: float = apoios[4]
	if agua.assentado(chao_y) and motorista == null and _som.playing == false:
		if int(_t * 4.0) == int((_t - dt) * 4.0):
			return
	if _som.playing:
		_som.pitch_scale = maxf(_som.pitch_scale - dt * 0.8, 0.3)
		_som.volume_db -= dt * 26.0
		if _som.volume_db < -40.0:
			_som.stop()
	agua.mover(dt, chao_y)
	_vy = velocity.y
	_no_chao = chao_y > -INF and global_position.y < chao_y + 0.12
	move_and_slide()
	if chao_y > -INF:
		global_position.y = maxf(global_position.y, chao_y)
	if _no_chao:
		_animar(dt, apoios)
		return
	# descendo: a frente (motor e peso do motorista) vai antes
	var k := smoothstep(0.7, 2.4, agua.fundo)
	var alvo := global_basis.orthonormalized() * Basis.from_euler(Vector3(-0.3 * k, 0, sin(_t * 1.3) * 0.05))
	var b := _visual.global_basis.orthonormalized().slerp(alvo, clampf(dt * 1.6, 0.0, 1.0))
	_visual.global_transform = Transform3D(b, global_position)

func assento() -> Transform3D:
	return _visual.global_transform * Transform3D(Basis(), ASSENTO)

## Online: o carro é do servidor; aqui ele segue o que chega (posições entre dois avisos).
var estados_rede: Array = []     # [passo, pos, rumo, velocidade, esterço, no chão]
var parado_rede := 9.0           # servidor: s desde o último movimento
func _seguir_rede(dt: float) -> void:
	if estados_rede.is_empty():
		return
	var t: float = arena._relogio - arena._atraso
	while estados_rede.size() > 2 and float(estados_rede[1][0]) <= t:
		estados_rede.pop_front()
	var e: Array = estados_rede[0]
	var pos: Vector3 = e[1]
	var rumo: float = e[2]
	velocidade = e[3]
	ester = e[4]
	_no_chao = e[5]
	if estados_rede.size() > 1:
		var f: Array = estados_rede[1]
		var u := clampf((t - float(e[0])) / maxf(float(f[0]) - float(e[0]), 1.0), 0.0, 1.0)
		pos = pos.lerp(f[1], u)
		rumo = lerp_angle(rumo, f[2], u)
		velocidade = lerpf(velocidade, f[3], u)
		ester = lerpf(ester, f[4], u)
	elif motorista == null and t > float(e[0]) + 60.0:
		estados_rede.clear()         # parou de vez: não gasta mais nada
	velocity = (pos - global_position) / dt
	if velocity.length() > 80.0:
		velocity = Vector3.ZERO
	global_position = pos
	rotation.y = rumo
	_animar(dt, _sondar_rodas())
	_som_motor(dt)

func _physics_process(dt: float) -> void:
	_t += dt
	if CenarioRede.so_ver:
		_seguir_rede(dt)
		return
	_batida_t -= dt
	if motorista and (not is_instance_valid(motorista) or not motorista.alive):
		if is_instance_valid(motorista):
			motorista.veiculo = null
		motorista = null
	if motorista == null:
		_acel_in = 0.0
		_ester_in = 0.0
		_freio_mao = true
		# estacionado e parado: confere o chão só 4 vezes por segundo (muitos carros no mapa)
		if _no_chao and absf(velocidade) < 0.05 and velocity.length_squared() < 0.04:
			_parado += dt
			if _parado > 1.0 and int(_t * 4.0) == int((_t - dt) * 4.0):
				return
		else:
			_parado = 0.0
	else:
		_parado = 0.0
	if agua.atualizar(dt):
		_afundar(dt)
		return
	var c: Dictionary = CONFIG
	# ---- chão (4 raios): plano das rodas e inclinação
	var apoios := _sondar_rodas()
	_normal = _normal_apoios(apoios) if _no_chao else _normal.lerp(Vector3.UP, clampf(dt * 2.0, 0.0, 1.0)).normalized()
	var tracao := smoothstep(c.tracao_zero, c.tracao_cheia, _normal.y) if _no_chao else 0.0
	# ---- motor / freio
	if destruido or agua.apagado:
		_acel_in = 0.0
		_freio_mao = _freio_mao or agua.apagado
	var quer := _acel_in * agua.forca_motor()
	if quer > 0.05:
		if velocidade < -0.3:
			velocidade = move_toward(velocidade, 0.0, c.freio * dt)
		else:
			velocidade += c.acel * tracao * quer * dt * (1.0 - 0.55 * velocidade / c.vel_max)
	elif quer < -0.05:
		if velocidade > 0.3:
			velocidade = move_toward(velocidade, 0.0, c.freio * dt)
		else:
			velocidade = maxf(velocidade + c.acel * tracao * 0.6 * quer * dt, -c.vel_re * 1.6)
	velocidade = move_toward(velocidade, 0.0, (c.arrasto + 0.012 * velocidade * velocidade) * dt)
	velocidade *= agua.resistencia(dt)
	if _freio_mao:
		velocidade = move_toward(velocidade, 0.0, c.freio * 0.8 * dt)
	# encosta: a gravidade puxa o carro morro abaixo (freio de mão segura em rampa leve)
	var frente_rampa := (-global_basis.z).slide(_normal).normalized()
	if _no_chao:
		var g_rampa: float = c.g_rampa * frente_rampa.y
		if not (_freio_mao and absf(velocidade) < 0.5 and _normal.y > c.tracao_cheia):
			velocidade -= g_rampa * dt
	velocidade = clampf(velocidade, -c.vel_re * (1.0 if quer < -0.05 and frente_rampa.y >= -0.05 else 3.0), c.vel_max * (1.0 if frente_rampa.y >= -0.05 else 1.35))
	# ---- direção: esterço menor em alta velocidade (não capota de leve)
	var lim: float = c.ester_max / (1.0 + absf(velocidade) * 0.12)
	ester = move_toward(ester, -_ester_in * lim, c.ester_vel * dt)
	if _no_chao:
		rotation.y += velocidade / c.entre_eixos * tan(ester) * dt
	var frente := -global_basis.z
	var alvo := frente * velocidade
	var vh := Vector3(velocity.x, 0, velocity.z)
	# aderência: o carro desliza um pouco nas curvas (sem chão não há aderência)
	vh = vh.lerp(alvo, clampf(dt * (c.aderencia if _no_chao else 0.3) * (0.35 if _freio_mao else 1.0), 0.0, 1.0))
	var chao_y: float = apoios[4]
	if _no_chao:
		# anda AO LONGO do chão (sobe/desce a encosta em vez de bater nela ou sair voando)
		_vy = -(_normal.x * vh.x + _normal.z * vh.z) / maxf(_normal.y, 0.3)
	else:
		_vy -= c.gravidade * dt
	velocity = Vector3(vh.x, _vy, vh.z)
	# colisão inclinada junto com o chão: a quina da caixa não bate na encosta
	var alvo_incl := Basis(Quaternion(Vector3.UP, global_basis.inverse() * _normal)) if _no_chao else Basis()
	_incl = _incl.slerp(alvo_incl, clampf(dt * 12.0, 0.0, 1.0)).orthonormalized()
	_caixa.transform = Transform3D(_incl, _incl * Vector3(0, 0.715, 0))
	_gaiola.transform = Transform3D(_incl, Vector3.ZERO)
	var antes := vh.length()
	var estava := _no_chao
	move_and_slide()
	# assenta no chão (segue o relevo para baixo também; numa crista em alta velocidade,
	# com o carro subindo, ele decola)
	if chao_y > -INF:
		chao_y = _sondar_rodas()[4]
	var cola := 0.05 + (0.3 if estava and _vy <= 1.0 else 0.0)
	if chao_y > -INF and global_position.y <= chao_y + cola:
		global_position.y = lerpf(global_position.y, chao_y, clampf(dt * 24.0, 0.0, 1.0)) if global_position.y > chao_y else chao_y
		_no_chao = true
	else:
		_no_chao = chao_y > -INF and global_position.y < chao_y + 0.12
	# ---- batida no cenário
	var depois := Vector3(get_real_velocity().x, 0, get_real_velocity().z).length()
	if get_slide_collision_count() > 0:
		var perda := antes - depois
		if perda > 5.0 and _batida_t <= 0.0:
			_bater(perda)
		velocidade = signf(velocidade) * minf(absf(velocidade), depois + 0.5)
	_atropelar()
	# vitrine/janela no caminho: o carro passa quebrando (o vidro não segura o carro)
	if absf(velocidade) > 2.0:
		Vidracas.quebrar_raio(get_world_3d(), global_position + global_basis.y * 0.9 - global_basis.z * signf(velocidade) * 1.6, 1.3)
	_animar(dt, _sondar_rodas())
	_som_motor(dt)

## Raios das 4 rodas -> [p0..p3 (Vector3 ou null), altura média do chão].
func _sondar_rodas() -> Array:
	var space := get_world_3d().direct_space_state
	var out := []
	var soma := 0.0
	var n := 0
	for i in 4:
		var base := global_transform * Vector3(_base_rodas[i].x, 0, _base_rodas[i].z)
		var q := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 1.4, base + Vector3.DOWN * 1.2, Actor.LAYER_WORLD, [get_rid()])
		var h := space.intersect_ray(q)
		if h:
			out.append(h.position)
			soma += (h.position as Vector3).y
			n += 1
		else:
			out.append(null)
	out.append(soma / n if n > 0 else -INF)
	return out

## Normal do plano dos apoios das rodas (vale com 3 ou 4 rodas no chão), sempre para cima.
func _normal_apoios(apoios: Array) -> Vector3:
	var ps: Array[Vector3] = []
	for i in 4:
		if apoios[i] != null:
			ps.append(apoios[i])
	if ps.size() < 3:
		return Vector3.UP
	var n := Vector3.ZERO
	if ps.size() == 4:
		n = (ps[3] - ps[0]).cross(ps[2] - ps[1])
	else:
		n = (ps[1] - ps[0]).cross(ps[2] - ps[0])
	if not n.is_finite() or n.length() < 0.001:
		return Vector3.UP
	n = n.normalized()
	return -n if n.y < 0.0 else n

func _animar(dt: float, apoios: Array) -> void:
	# plano das rodas: inclinação de frente (pitch) e lateral (roll)
	var ps: Array[Vector3] = []
	for i in 4:
		var b := global_transform * Vector3(_base_rodas[i].x, 0, _base_rodas[i].z)
		ps.append(apoios[i] if apoios[i] != null else Vector3(b.x, global_position.y, b.z))
	var frente := ((ps[0] + ps[1]) - (ps[2] + ps[3])) * 0.5
	var direita := ((ps[1] + ps[3]) - (ps[0] + ps[2])) * 0.5
	# índices: 0/1 dianteiras, 2/3 traseiras; 0/2 no lado +X do modelo (-X do veículo)
	var cima := direita.cross(frente)
	# apoio degenerado (raios sem chão / NaN): fica de pé
	if not cima.is_finite() or cima.length() < 0.01:
		cima = Vector3.UP
	cima = cima.normalized()
	# a ordem das rodas no modelo pode inverter o produto vetorial: a normal é sempre para
	# cima (antes ela saía para baixo e virava UP fixo: o carro nunca inclinava no morro)
	if cima.y < 0.0:
		cima = -cima
	if cima.y < 0.3:
		cima = Vector3.UP if cima.y < 0.0 else cima.lerp(Vector3.UP, 0.5).normalized()
	var yaw_b := global_basis.orthonormalized()
	var z := yaw_b.z.slide(cima).normalized()
	var x := cima.cross(z).normalized()
	var alvo := Basis(x, cima, z)
	var atual := _visual.global_basis.orthonormalized()
	var b := atual.slerp(alvo, clampf(dt * 10.0, 0.0, 1.0)) if _no_chao else atual.slerp(yaw_b, clampf(dt * 2.0, 0.0, 1.0))
	var centro := (ps[0] + ps[1] + ps[2] + ps[3]) * 0.25
	var y := centro.y if _no_chao else global_position.y
	_visual.global_transform = Transform3D(b, Vector3(global_position.x, y, global_position.z))
	# rodas: giro, esterço e suspensão (cada uma segue o próprio apoio)
	for i in 4:
		var r := _rodas[i]
		_giros[i].rotation.x += velocidade * dt / _raios[i]
		if _direcoes[i]:
			_direcoes[i].rotation.y = ester
		if apoios[i] != null:
			var local := _visual.global_transform.affine_inverse() * (apoios[i] as Vector3)
			var base_y: float = _raios[i]
			var off := clampf(local.y, -CONFIG.susp, CONFIG.susp)
			r.position.y = lerpf(r.position.y, base_y + off, clampf(dt * 14.0, 0.0, 1.0))

func _som_motor(dt: float) -> void:
	if not _som.playing:
		return
	var rot := absf(velocidade) / CONFIG.vel_max
	var carga := absf(_acel_in)
	# 3 marchas: a rotação sobe e cai a cada troca
	var marcha := minf(floorf(rot * 3.0), 2.0)
	var dentro := rot * 3.0 - marcha
	var alvo := 0.8 + dentro * 0.9 + marcha * 0.12 + carga * 0.15
	_som.pitch_scale = lerpf(_som.pitch_scale, alvo, clampf(dt * 6.0, 0.0, 1.0))
	_som.volume_db = lerpf(_som.volume_db, -10.0 + carga * 5.0 + rot * 3.0, clampf(dt * 5.0, 0.0, 1.0))
	if (motorista == null and absf(velocidade) < 0.3) or agua.apagado:
		_som.stop()

func _bater(perda: float) -> void:
	_batida_t = 0.5
	var dano := (perda - 5.0) * 9.0
	receber_dano(dano, null)
	Sfx.play_at("quebra_metal", global_position, -2.0 + minf(perda, 12.0) * 0.4)
	Sfx.play_at("golpe_metal", global_position, 0.0)
	if motorista:
		if perda > 7.0:
			motorista.take_damage(minf((perda - 7.0) * 3.0, 45.0), null, false, "Batida")
		if motorista.is_player and arena and "rig" in arena and arena.rig:
			arena.rig.shake = maxf(arena.rig.shake, clampf(perda / 14.0, 0.3, 1.2))
			Settings.vibrar(int(clampf(perda * 6.0, 30.0, 120.0)))

func _atropelar() -> void:
	if arena == null or not "actors" in arena:
		return
	var v := absf(velocidade)
	var inv := global_transform.affine_inverse()
	for a: Actor in arena.actors:
		if a == motorista or not is_instance_valid(a) or not a.alive or a.veiculo != null:
			continue
		if a.global_position.distance_squared_to(global_position) > 25.0:
			continue
		var l := inv * a.global_position
		# caixa do carro + a faixa logo à frente/atrás do para-choque (quem está de pé é
		# empurrado pela colisão até a frente do carro antes de ser "atropelado")
		# (a faixa cresce com a velocidade: a 15 m/s o carro anda 0,25 m por quadro)
		var frente_z := 2.7 + v * 0.06 if signf(l.z) == -signf(velocidade) else 2.4
		if absf(l.x) > 1.45 or absf(l.z) > frente_z or l.y < -0.6 or l.y > 1.5:
			continue
		var lado := signf(l.x) if absf(l.x) > 0.05 else 1.0
		var emp := global_basis.x * lado
		if v > 4.0 and _t - float(_atropelo.get(a, -9.0)) > 0.7:
			_atropelo[a] = _t
			var frente := -global_basis.z * signf(velocidade)
			var dano := clampf((v - 4.0) * 6.5, 10.0, 140.0)
			a.take_damage(dano, motorista, false, "Buggy")
			# voa para a frente e para o lado do para-choque; o carro passa sem frear muito
			var lanc := frente * (v * 0.75 + 1.5) + emp * (2.0 + v * 0.12) + Vector3.UP * clampf(3.0 + v * 0.38, 4.0, 10.0)
			if is_instance_valid(a):
				a.arremessar(lanc, self, clampf(0.5 + v * 0.03, 0.6, 1.3))
				if is_instance_valid(_gaiola):
					a.add_collision_exception_with(_gaiola)
					get_tree().create_timer(1.3).timeout.connect(func():
						if is_instance_valid(a) and is_instance_valid(_gaiola):
							a.remove_collision_exception_with(_gaiola))
			Sfx.play_at("golpe_metal", a.global_position, -4.0)
			velocidade *= 0.93
			if motorista and motorista.is_player:
				Settings.vibrar(40)
		elif v <= 4.0:
			# devagar: só empurra para o lado (ninguém fica preso dentro do carro)
			a.velocity.x = emp.x * 3.0
			a.velocity.z = emp.z * 3.0

## Dano de tiros, granadas e batidas. Em 0 explode.
func receber_dano(dano: float, de: Actor) -> void:
	if destruido or dano <= 0.0 or CenarioRede.so_ver:
		return
	vida -= dano
	if vida <= 0.0:
		_explodir(de)

func _explodir(de: Actor) -> void:
	destruido = true
	vida = 0.0
	var c := global_position + Vector3.UP
	if arena and "effects" in arena and arena.effects:
		arena.effects.explosao(c)
	Sfx.play_at("explosao", c, 6.0)
	if arena and "actors" in arena:
		for a: Actor in arena.actors:
			if is_instance_valid(a) and a.alive and a.global_position.distance_to(c) < 5.0:
				var k := a.global_position.distance_to(c) / 5.0
				a.take_damage(lerpf(110.0, 20.0, k), de, false, "Buggy")
	if motorista:
		sair(motorista)
	_som.stop()
	# carcaça escura
	for mi in find_children("*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.09, 0.08, 0.08)
		m.roughness = 1.0
		(mi as MeshInstance3D).material_override = m
