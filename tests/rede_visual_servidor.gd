extends Node
## Servidor de teste visual: põe três bots na frente da pessoa 1, com escudo frontal, cúpula e
## drone, e depois elimina a pessoa (para conferir o modo de assistir). Use com --stress.
var s: ServidorRede
var _t := -1.0
var _morta := false

func _ready() -> void:
	process_physics_priority = 50
	s = load("res://scenes/servidor.tscn").instantiate()
	add_child(s)

func _physics_process(delta: float) -> void:
	var p := s.partida
	if p == null or p.aquecendo or p.pessoas.is_empty():
		return
	_t = maxf(_t, 0.0) + delta
	var eu := p.pessoas[0].ator
	if _t < 24.0:
		eu.health = eu.max_health
		var n := 0
		for a in p.actors:
			if a.humano:
				continue
			a.health = a.max_health
			a.input.fire = false
			n += 1
			if n > 3:
				continue
			var q := eu.global_position + eu.global_basis * Vector3((n - 2) * 2.4, 0, -6.5)
			q.y = p.island.height_at(q.x, q.z) + (3.5 if n == 3 else 0.05)
			a.global_position = q
			a.velocity = Vector3.ZERO
			a._peak_y = q.y
			a.yaw = eu.yaw + PI
			if n < 3:
				if a.escudo == null:
					a.escudo = EscudoEnergia.new(a)
					a.add_child(a.escudo)
				a.escudo.energia = 100.0
				if not a.escudo.ligado():
					a.escudo.ligar(1 if n == 1 else 3)
			else:
				if a.drone == null:
					a.drone = DroneElevacao.new(a)
					a.add_child(a.drone)
				a.drone.fase = DroneElevacao.Fase.SUBINDO
				a.drone._t = 1.0
				a.drone._t_max = 1.0e9
				a.drone._y_alvo = 1.0e9
	elif not _morta:
		_morta = true
		eu.take_damage(99999.0, null, false, "Teste", true)
