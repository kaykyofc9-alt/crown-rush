extends Node
## Engasgos ao correr de carro (streaming do mapa): compare "-- --ciclo=0" com "--ciclo=1 --hora=0".
func _ready() -> void:
	var m: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var p := m.player
	var v: Veiculo = m.veiculos[0]
	p.state = Actor.State.GROUND
	p.visible = true
	p.global_position = v.global_transform * Vector3(-1.8, 0.4, 0)
	p.velocity = Vector3.ZERO
	m.rig.follow_actor(p)
	await get_tree().create_timer(2.0).timeout
	p.swap_with_nearest()
	var q: Array[float] = []
	var t := 0.0
	var quando := ""
	while t < 12.0:
		p.input.move = Vector2(0, 1)
		await get_tree().process_frame
		var d := get_process_delta_time()
		t += d
		q.append(d * 1000.0)
		if d > 0.033:
			quando += " %.1fs:%d" % [t, int(d * 1000.0)]
	q.sort()
	print("BCARRO ciclo=%s quadros=%d media=%.1f p99=%.1f pior=%.1f ms acima33=%d vel=%.1f" % [m.ciclo != null, q.size(), t * 1000.0 / q.size(), q[int(q.size() * 0.99)], q[-1], q.filter(func(x: float) -> bool: return x > 33.0).size(), v.velocidade])
	print("BCARRO   engasgos", quando)
	get_tree().quit()
