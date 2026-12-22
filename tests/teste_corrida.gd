extends Node
## Correr contra parede, quina e poste: a corrida não pode parar nem dar trancos.
## Uso: godot --path . res://tests/teste_corrida.tscn -- --sem-espera
##  - de frente: a animação continua de corrida (corre no lugar) e o corpo não treme
##  - em ângulo (45°): desliza pela parede sem perder velocidade
##  - poste/quina: contorna sem travar

var m: MatchController
var p: Actor
var falhas := 0
var _restos: Array[Node] = []

func _ready() -> void:
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	p = m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	p.health = p.max_health
	m.rig.follow_actor(p)
	var base := await _achar_plano(Vector3(20.0, 30.0, -150.0))
	await _frente(base)
	await _angulo(base)
	await _poste(base)
	print("CORRIDA_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)

func _ok(cond: bool, nome: String) -> void:
	print(("OK    " if cond else "FALHA ") + nome)
	if not cond:
		falhas += 1

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _chao(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -50, z), 1)
	var h := m.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if h else m.island.height_at(x, z)

func _segurar(pos: Vector3, frames := 40) -> void:
	m.island.preload_around(pos)
	for k in frames:
		m.island.update_streaming(pos)
		p.global_position = pos + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		await get_tree().process_frame
	# espera a colisão detalhada das construções terminar de montar (é feita aos poucos,
	# uma parte por quadro); senão o "campo livre" é escolhido com peças ainda faltando
	var cc = m.island.get("_content").construcoes if m.island.get("_content") else null
	var limite := Time.get_ticks_msec() + 15000
	while cc and cc.pending() and Time.get_ticks_msec() < limite:
		m.island.update_streaming(pos)
		p.global_position = pos + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		await get_tree().process_frame

## Campo aberto e plano (12 m sem nada sólido em volta).
func _achar_plano(perto: Vector3) -> Vector3:
	await _segurar(perto)
	var esfera := SphereShape3D.new()
	esfera.radius = 7.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = esfera
	q.collision_mask = 1
	for k in 80:
		var a := k * 0.9
		var c := perto + Vector3(cos(a), 0, sin(a)) * (k * 2.5)
		var y := _chao(c.x, c.z)
		var plano := true
		for d in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
			if absf(_chao(c.x + d.x, c.z + d.y) - y) > 0.25:
				plano = false
		if not plano:
			continue
		q.transform = Transform3D(Basis(), Vector3(c.x, y + 7.6, c.z))
		var hits := m.get_world_3d().direct_space_state.intersect_shape(q, 4)
		if hits.is_empty():
			print("  campo plano em ", Vector3(c.x, y, c.z))
			return Vector3(c.x, y, c.z)
	print("  AVISO: sem campo livre, usando ", perto)
	return perto

func _parede(centro: Vector3, tam: Vector3, giro := 0.0) -> void:
	var corpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = tam
	cs.shape = bx
	corpo.add_child(cs)
	m.add_child(corpo)
	corpo.global_transform = Transform3D(Basis(Vector3.UP, giro), centro)
	_restos.append(corpo)

func _limpar() -> void:
	for r in _restos:
		r.queue_free()
	_restos.clear()

## Corre (shift) olhando para `olhar` por `seg` segundos; devolve amostras por quadro.
func _correr(inicio: Vector3, olhar: Vector3, seg: float) -> Array:
	await _segurar(inicio, 10)
	p.global_position = inicio + Vector3.UP * 0.1
	var d := olhar - inicio
	p.yaw = atan2(-d.x, -d.z)
	m.rig.yaw = p.yaw
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var amostras := []
	var t := 0.0
	while t < seg:
		p.input.move = Vector2(0, 1)
		p.input.sprint = true
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var anim := p.visual.rig.speed if p.visual.rig else -1.0
		amostras.append({"t": t, "pos": p.global_position, "hs": Vector2(p.velocity.x, p.velocity.z).length(), "anim": anim, "sprint": p.is_sprinting(), "parede": p.is_on_wall()})
	p.input.move = Vector2.ZERO
	p.input.sprint = false
	m.controller.process_mode = Node.PROCESS_MODE_INHERIT
	return amostras

func _frente(base: Vector3) -> void:
	_parede(base + Vector3(0, 1.5, -4.0), Vector3(8, 3, 0.4))
	var a := await _correr(base, base + Vector3(0, 0, -10), 2.0)
	_limpar()
	var na_parede := a.filter(func(s): return s.parede)
	if OS.get_environment("CR_DIAG2") != "":
		for s in a:
			print("    t=%.2f hs=%.2f anim=%.2f parede=%s" % [s.t, s.hs, s.anim, s.parede])
	var anim_min := 99.0
	var tremor := 0.0
	var sprint_ok := true
	for i in na_parede.size():
		anim_min = minf(anim_min, na_parede[i].anim)
		sprint_ok = sprint_ok and na_parede[i].sprint
		if i > 0:
			tremor = maxf(tremor, (na_parede[i].pos - na_parede[i - 1].pos).length())
	print("  frente: quadros na parede=%d anim_min=%.2f tremor_max=%.3f m" % [na_parede.size(), anim_min, tremor])
	_ok(na_parede.size() > 20, "chega na parede de frente")
	_ok(anim_min > 4.0, "de frente na parede a animação segue correndo (vel anim mín %.1f)" % anim_min)
	_ok(sprint_ok, "corrida não é cancelada encostado na parede")
	_ok(tremor < 0.02, "sem tremor encostado na parede (%.3f m/quadro)" % tremor)

func _angulo(base: Vector3) -> void:
	# parede girada 45°: correndo para -Z, desliza ao longo dela
	_parede(base + Vector3(0, 1.5, -3.5), Vector3(14, 3, 0.4), deg_to_rad(45))
	var a := await _correr(base + Vector3(1.0, 0, 1.0), base + Vector3(1.0, 0, -10), 2.2)
	_limpar()
	var i0 := -1
	for i in a.size():
		if a[i].parede:
			i0 = i
			break
	_ok(i0 >= 0, "chega na parede em ângulo")
	if i0 < 0:
		return
	# 1 s depois do primeiro contato: distância percorrida / tempo (inclui o meio-fio da praça)
	var i1 := mini(i0 + 60, a.size() - 1)
	var dist := 0.0
	for i in range(i0 + 1, i1 + 1):
		var d: Vector3 = a[i].pos - a[i - 1].pos
		dist += Vector2(d.x, d.z).length()
	var vel := dist / maxf(0.001, a[i1].t - a[i0].t)
	print("  ângulo: vel média rente à parede=%.2f (corrida %.2f)" % [vel, p.movement.sprint_speed])
	_ok(vel > p.movement.sprint_speed * 0.8, "desliza na parede em ângulo sem perder a corrida (%.2f m/s)" % vel)

func _poste(base: Vector3) -> void:
	# poste fino um pouco fora do eixo: contorna sem parar
	_parede(base + Vector3(0.25, 1.5, -3.0), Vector3(0.3, 3, 0.3))
	var a := await _correr(base, base + Vector3(0, 0, -10), 1.6)
	_limpar()
	var lento := 0
	for s in a.slice(15):
		if OS.get_environment("CR_DIAG2") != "":
			print("    poste t=%.2f hs=%.2f pos=%s parede=%s" % [s.t, s.hs, str((s.pos - base).snapped(Vector3.ONE * 0.01)), s.parede])
		if s.hs < p.movement.sprint_speed * 0.6:
			lento += 1
	var fim: Vector3 = a[-1].pos - base
	print("  poste: quadros lentos=%d fim=%s" % [lento, str(fim.snapped(Vector3.ONE * 0.01))])
	_ok(fim.z < -5.0, "passa pelo poste (avançou %.1f m)" % -fim.z)
	_ok(lento < 8, "não trava no poste (%d quadros lentos)" % lento)
