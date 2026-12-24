extends Node
## Servidor de teste: começa a partida, quebra coisas, põe a pessoa 1 ao lado de um buggy e
## imprime o estado do mundo. O par é tests/rede_cenario_cliente.tscn (2 clientes).
var s: ServidorRede
var _t := -1.0
var _fez := 0

static func resumo(m: MatchController) -> String:
	var c: YamatoContent = m.island._content
	var vidros := 0
	for v: Vidracas in c.construcoes.vidracas.values():
		vidros += v._quebrado.count(1)
	var b: Veiculo = m.veiculos[0]
	return "vidros=%d arvores=%d carros=%d pecas=%d buggy=%s motorista=%d destruido1=%s" % [vidros, c.vegetacao._quebradas.size(), c.carros._carros.size(),
		BuildingGridManager.total_pecas(), b.global_position.snapped(Vector3.ONE * 0.5), m.actors.find(b.motorista) if b.motorista else -1, m.veiculos[1].destruido]

func _ready() -> void:
	s = load("res://scenes/servidor.tscn").instantiate()
	add_child(s)

func _physics_process(delta: float) -> void:
	var p := s.partida
	if p == null or p.aquecendo:
		return
	if _t < 0.0:
		_t = 0.0
		for b in p.brains:
			b.actor.max_health = 1.0e6      # ninguém morre durante a conferência
			b.actor.health = 1.0e6
	_t += delta
	var c: YamatoContent = p.island._content
	if _fez == 0 and _t > 6.0:
		_fez = 1
		var tiles := c.construcoes.vidracas.keys().filter(func(q: Vector2i) -> bool: return c.construcoes.vidracas[q].quantos() > 0)
		for i in 5:
			c.construcoes.vidracas[tiles[i]].quebrar(0, c.construcoes.vidracas[tiles[i]].centro(0), Vector3.FORWARD)
		c.carros.golpear(c.carros._por_numero[3], 999.0)
		p.veiculos[1].receber_dano(99999.0, null)
		# derruba os 4 pilares de baixo de uma torre: o resto cai em cadeia
		var pecas := p.estruturas.get_children()
		for k in 19:
			if pecas[k].is_grounded:
				pecas[k].take_damage(1.0e6)
		var a := p.actors[p.pessoas[0].id]
		var v: Veiculo = p.veiculos[0]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var esp := p.get_world_3d().direct_space_state
		for k in 400:
			var q: Vector3 = p.island.random_land_point(rng, 1500.0)
			var plano := true
			for r: float in [20.0, 45.0]:
				for g in 8:
					var o: Vector3 = Vector3(cos(g * TAU / 8), 0, sin(g * TAU / 8)) * r
					if absf(p.island.height_at(q.x + o.x, q.z + o.z) - q.y) > 1.5 or not esp.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 2.5, q + o + Vector3.UP * 2.5, 1)).is_empty():
						plano = false
			if plano:
				print("TS campo ", q)
				v.global_position = q + Vector3.UP * 0.2
				v.parado_rede = 0.0
				break
		a.global_position = v.global_transform * Vector3(-2.0, 0.3, 0.0)
		a._peak_y = a.global_position.y
		Granada.lancar(p, p.actors[5], a.global_position + Vector3(40, 3, 40), Vector3.UP)
	elif _fez == 1 and _t > 7.5:
		_fez = 2
		# uma árvore perto da pessoa 1 (as células em volta já estão ativas no servidor)
		var corpo: StaticBody3D = c.vegetacao._ativas.values()[0].get_child(0)
		print("TS arvore ", c.vegetacao.golpear(corpo, 0, 1.0e6).get("destruido"))
	elif _fez == 2 and _t > 28.0:
		_fez = 3
		print("TS fim ", resumo(p))
	elif _fez == 3 and _t > 34.0:
		get_tree().quit()
