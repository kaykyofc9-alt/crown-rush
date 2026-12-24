extends Node
## Regras da água numa partida de verdade: estados, nado, fôlego, afogamento, bloqueio de
## combate, kit, drone, veículo, saída da água e bots. Guarda e devolve perfil/config.
## Uso: godot --headless --fixed-fps 60 --path . res://tests/teste_agua.tscn -- --sem-espera
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var m: MatchController
var p: Actor
var a: SwimmingController
var falhas := 0
var _guardados := {}
var _dano := 0.0

func _ok(c: bool, t: String) -> void:
	print(("OK     " if c else "FALHA  ") + t)
	if not c:
		falhas += 1

func _passos(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	for f in ARQS:
		_guardados[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.zone.process_mode = Node.PROCESS_MODE_DISABLED
	m.set_physics_process(false)          # bots parados: só o que o teste manda
	p = m.player
	a = p.agua
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	p.damaged.connect(func(d: float, _h: bool, _x: Actor) -> void: _dano += d)
	var so := ""
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--so="):
			so = x.get_slice("=", 1)
	for parte: String in ["_regioes", "_estados", "_nado", "_folego", "_combate", "_kit_e_drone", "_veiculo", "_bots"]:
		if so == "" or parte.trim_prefix("_") in so.split(","):
			await call(parte)
	print("AGUA_FIM falhas=%d" % falhas)
	for f in ARQS:
		if _guardados[f] == null:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		else:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(_guardados[f])
	get_tree().quit(1 if falhas > 0 else 0)

## Ponto com água entre "de" e "ate" metros de fundo na região do tipo pedido.
func _ponto(tipo: int, de: float, ate: float) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var w := m.agua
	for c in w.corpos:
		if c.perfil.tipo != tipo:
			continue
		for t in 60000:
			var q := Vector2(rng.randf_range(-1400, 1400), rng.randf_range(-1400, 1400))
			if c.forma != WaterBody.Forma.PLANO:
				q = Vector2(rng.randf_range(c.caixa.position.x, c.caixa.end.x), rng.randf_range(c.caixa.position.y, c.caixa.end.y))
			var y := w.superficie(q.x, q.y)
			if y == -INF or w.corpo_em(q.x, q.y) != c:
				continue
			var f := y - m.island.height_at(q.x, q.y)
			if f > de and f < ate:
				# sem construção, ponte ou pedra em cima
				var h := m.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, 80, q.y), Vector3(q.x, -30, q.y), 1))
				if h and absf(h.position.y - m.island.height_at(q.x, q.y)) < 0.3:
					return Vector3(q.x, y, q.y)
	return Vector3.INF

func _por(pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.input = ActorInput.new()
	p.input.aim_dir = Vector3.FORWARD
	p.health = 100.0
	p._peak_y = pos.y
	p.reset_physics_interpolation()

func _seco(tiro := false) -> void:
	var t: Vector3 = m.village_seca if "village_seca" in m else m.island.village_info[0].pos
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 400:
		var q := m.island.random_land_point(rng, 600.0)
		var h := m.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 80, q + Vector3.DOWN * 5, 1))
		if h and absf(h.position.y - m.island.height_at(q.x, q.z)) < 0.1 and m.agua.superficie(q.x, q.z) == -INF and h.normal.y > 0.97:
			t = h.position
			break
	_por(t + Vector3.UP * 0.1)
	p.input.fire = tiro
	await _passos(40)

func _regioes() -> void:
	for par: Array in [[0, "oceano"], [1, "lago"], [2, "rio"], [3, "pântano"]]:
		var q := _ponto(par[0], 0.2, 30.0)
		_ok(q != Vector3.INF, "região %s detectada em %s" % [par[1], q])
	_ok(m.agua.superficie(m.island.village_info[0].pos.x, m.island.village_info[0].pos.z) == -INF, "terra não tem água")
	# margem: a superfície nunca aparece onde o terreno está acima dela
	var ruins := 0
	for i in 4000:
		var x := randf_range(-1400, 1400)
		var z := randf_range(-1400, 1400)
		var y := m.agua.superficie(x, z)
		if y > -INF and y <= m.island.height_at(x, z):
			ruins += 1
	_ok(ruins == 0, "superfície sempre acima do terreno")
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		m.agua.superficie(float(i % 50) * 20.0 - 500.0, float(i / 50) * 20.0 - 200.0)
	print("       consulta de água: %.1f µs" % ((Time.get_ticks_usec() - t0) / 1000.0))

func _estados() -> void:
	await _seco()
	_ok(a.estado == SwimmingController.Estado.DRY, "em terra: DRY")
	var raso := _ponto(0, 0.25, 0.4)
	_por(raso - Vector3.UP * 0.25)
	await _passos(30)
	_ok(a.estado == SwimmingController.Estado.SHALLOW_WATER, "raso: SHALLOW_WATER (%s, imersão %.2f)" % [a.estado, a.imersao])
	_por(_ponto(0, 0.85, 1.0) - Vector3.UP * 0.8)
	await _passos(30)
	_ok(a.estado == SwimmingController.Estado.WADING, "cintura: WADING (%s, imersão %.2f)" % [a.estado, a.imersao])
	_por(_ponto(0, 5.0, 9.0) + Vector3.UP * 0.5)
	await _passos(120)
	_ok(a.nadando and a.estado == SwimmingController.Estado.FLOATING, "fundo: flutua (%s, imersão %.2f)" % [a.estado, a.imersao])
	_ok(not a.cabeca_submersa(), "flutuando a boca fica fora d'água")
	# oscilação: nenhum pisca-pisca de estado em 3 s parado
	var trocas := 0
	var ant := a.cabeca_submersa()
	for i in 180:
		await get_tree().physics_frame
		if a.cabeca_submersa() != ant or not a.nadando:
			trocas += 1
		ant = a.cabeca_submersa()
	_ok(trocas == 0, "3 s boiando sem trocar de estado (%d)" % trocas)

func _nado() -> void:
	var q := _ponto(0, 9.0, 30.0)
	for par: Array in [[false, false, 4.0, "nado normal"], [true, false, 5.5, "nado rápido"], [false, true, 3.5, "nado submerso"]]:
		_por(q - Vector3.UP * 1.44)
		p.yaw = 0.0
		await _passos(10)
		p.input.move = Vector2(0, 1)
		p.input.sprint = par[0]
		if par[1]:
			p.input.mergulhar = true
			await _passos(60)
			p.input.mergulhar = false
		await _passos(60)
		var v := Vector2(p.velocity.x, p.velocity.z).length()
		_ok(absf(v - float(par[2])) < 0.15, "%s: %.2f m/s" % [par[3], v])
	_por(q - Vector3.UP * 1.44)
	await _passos(10)
	p.input.mergulhar = true
	await _passos(60)
	_ok(absf(p.velocity.y + 2.5) < 0.2 and a.cabeca_submersa(), "descer: %.2f m/s" % p.velocity.y)
	p.input.mergulhar = false
	p.input.jump_held = true
	await _passos(30)
	_ok(absf(p.velocity.y - 3.0) < 0.2, "subir: %.2f m/s" % p.velocity.y)
	await _passos(90)
	_ok(not a.cabeca_submersa() and not a.mergulhado, "voltou à superfície")
	p.input.jump_held = false
	# queda de 30 m no mar fundo: sem dano
	_por(q + Vector3.UP * 30.0)
	await _passos(240)
	_ok(p.health == 100.0 and a.nadando, "queda de 30 m em água funda sem dano (vida %.0f)" % p.health)
	# da água para a praia andando
	var raso := _ponto(0, 1.6, 2.0)
	_por(raso - Vector3.UP * 1.44)
	await _passos(20)
	var alvo := Vector3.INF
	for r in range(4, 90, 2):
		for i in 16:
			var c := raso + Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0)) * r
			if m.agua.superficie(c.x, c.z) == -INF:
				alvo = c
				break
		if alvo != Vector3.INF:
			break
	var saiu := false
	for i in 1500:
		var d := alvo - p.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.input.move = Vector2(0, 1)
		await get_tree().physics_frame
		if not a.molhado():
			saiu = true
			break
	_ok(saiu and p.state == Actor.State.GROUND, "nada até a praia e sai andando")

func _folego() -> void:
	var q := _ponto(0, 9.0, 30.0)
	_por(q - Vector3.UP * 5.0)
	a.folego.reiniciar()
	p.input.mergulhar = true
	await _passos(5)
	p.input.mergulhar = false
	var n := 0
	while a.folego.valor > 0.0 and n < 1500:
		p.global_position.y = q.y - 5.0
		a.mergulhado = true
		await get_tree().physics_frame
		n += 1
	_ok(absf(n / 60.0 - 15.0) < 0.4, "fôlego acaba em %.1f s" % (n / 60.0))
	p.shield = 50.0
	_dano = 0.0
	for i in 185:
		p.global_position.y = q.y - 5.0
		a.mergulhado = true
		await get_tree().physics_frame
	_ok(is_equal_approx(p.health, 70.0) and p.shield == 50.0, "afogando: 10 de vida por segundo, ignora escudo (vida %.0f, escudo %.0f)" % [p.health, p.shield])
	_ok(a.estado == SwimmingController.Estado.DROWNING, "estado DROWNING")
	# kit cura, mas não devolve ar
	p.inventory.medkits = 1
	p.input.switch_to = Inventory.KIT
	await get_tree().physics_frame
	_ok(p.using_item() == "medkit", "kit começa debaixo d'água")
	var usou := false
	for i in int(m.rules.medkit_time * 60.0) + 20:
		p.global_position.y = q.y - 5.0
		a.mergulhado = true
		await get_tree().physics_frame
		if p.inventory.medkits == 0:
			usou = true
			break
	_ok(usou and a.folego.valor <= 0.0, "kit usado (vida %.0f) e fôlego continua em zero" % p.health)
	a.mergulhado = false
	p.input.jump_held = true
	await _passos(130)
	p.input.jump_held = false
	print("       y=%.2f vel=%s vivo=%s nadando=%s estado=%d" % [p.global_position.y, p.velocity, p.alive, a.nadando, a.estado])
	var v0 := a.folego.valor
	await _passos(60)
	_ok(not a.cabeca_submersa() and (absf(a.folego.valor - v0 - 25.0) < 1.0 or a.folego.cheio()), "na superfície recupera 25 por segundo (+%.1f)" % (a.folego.valor - v0))
	p.shield = 0.0

func _combate() -> void:
	await _seco()
	var w := WeaponInstance.new(m.weapons[0])
	p.inventory.slots[0] = w
	p.inventory.current = 0
	p.inventory.ammo[w.data.ammo_type] = 90
	p.inventory.granadas = 3
	p.inventory.granada_slot = 1
	p._on_weapon_changed()
	await _passos(40)
	p.input.fire = true
	p.input.fire_pressed = true
	await _passos(20)
	_ok(w.mag < w.data.magazine, "em terra a arma atira")
	_por(_ponto(0, 0.25, 0.4) - Vector3.UP * 0.2)
	p.input.fire = true
	await _passos(5)
	var mag := w.mag
	var mun: int = p.inventory.ammo[w.data.ammo_type]
	p.input.aim = true
	for i in 60:
		p.input.fire = true
		p.input.fire_pressed = true
		p.input.reload_pressed = i % 7 == 0
		p.input.escudo = 1 if i % 9 == 0 else 0
		if i == 30:
			p.input.switch_to = 1
		await get_tree().physics_frame
	_ok(w.mag == mag and p.inventory.ammo[w.data.ammo_type] == mun, "água rasa: não atira nem recarrega")
	_ok(p.inventory.granadas == 3 and p.granadas_lancadas == 0, "água rasa: não lança granada")
	_ok(not p.aiming and p.visual._weapon_model == null, "água rasa: sem mira e arma guardada")
	_ok(p.inventory.current == 0, "a arma escolhida não muda")
	p.escudo = EscudoEnergia.new(p)
	p.add_child(p.escudo)
	await get_tree().physics_frame
	_ok(not p.escudo.ligar(1), "água rasa: escudo não liga")
	p.inventory.shield_potions = 2
	p.start_heal(Inventory.ENERGETICO)
	_ok(p.using_item() == "", "água rasa: energético bloqueado")
	# sai com o botão ainda apertado: só atira depois de soltar
	await _seco(true)
	await _passos(60)
	_ok(p.visual._weapon_model != null, "fora da água a arma volta para a mão")
	_ok(w.mag == mag, "botão preso não dispara ao sair")
	p.input.fire = false
	await _passos(3)
	p.input.fire = true
	p.input.fire_pressed = true
	await _passos(20)
	_ok(w.mag < mag, "soltou e apertou: atira normal")
	p.input.fire = false
	_ok(p.escudo.ligar(1), "fora da água o escudo liga")
	_por(_ponto(0, 0.25, 0.4) - Vector3.UP * 0.2)
	await _passos(5)
	_ok(not p.escudo.ligado(), "entrou na água: o escudo desliga")

func _kit_e_drone() -> void:
	var q := _ponto(0, 9.0, 30.0)
	for fundo: float in [1.44, 5.0]:
		_por(q - Vector3.UP * fundo)
		if p.drone == null:
			p.drone = DroneElevacao.new(p)
			p.add_child(p.drone)
			p.inventory.drone_slot = 2
		p.drone.recarga_ate = 0.0
		p.drone._encerrar(false) if p.drone.ativo() else null
		p.drone.recarga_ate = 0.0
		await _passos(5)
		if fundo > 2.0:
			a.mergulhado = true
		p.input.drone_pressed = true
		await get_tree().physics_frame
		_ok(p.drone.ativo(), "drone liga na água (%.1f m)" % fundo)
		var topo := -INF
		for i in 420:
			await get_tree().physics_frame
			topo = maxf(topo, p.global_position.y)
			if p.state == Actor.State.PARACHUTE:
				break
		_ok(p.state == Actor.State.PARACHUTE and topo > q.y + 22.0, "drone tira da água e abre o planador (%.0f m acima)" % (topo - q.y))
		p.state = Actor.State.GROUND
	# morrer com o drone ligado: ele some junto
	_por(q - Vector3.UP * 1.44)
	p.drone.recarga_ate = 0.0
	await _passos(5)
	p.input.drone_pressed = true
	await _passos(20)
	var ligado := p.drone.ativo()
	var b: Actor = m.brains[0].actor
	b.drone = DroneElevacao.new(b)
	b.add_child(b.drone)
	b.state = Actor.State.GROUND
	b.global_position = q + Vector3(6, -1.44, 0)
	await _passos(5)
	b.usar_drone()
	await _passos(20)
	var bl := b.drone.ativo()
	b.take_damage(9999.0, null, false, "Afogamento", true)
	_ok(ligado and bl and not b.drone.ativo() and not EscudoEnergia.barreiras.has(b.drone), "morrer com o drone ligado desliga o drone")
	await _passos(420)
	p.state = Actor.State.GROUND
	# pousa de planador no mar
	_por(q + Vector3.UP * 30.0)
	p.state = Actor.State.SKYDIVE
	await _passos(400)
	_ok(p.state == Actor.State.GROUND and a.nadando and p.health == 100.0, "cair do céu no mar vira nado")

func _veiculo() -> void:
	var v: Veiculo = m.veiculos[0]
	var q := _ponto(0, 6.0, 9.0)
	_por(q + Vector3.UP * 2.0)
	v.global_position = q + Vector3.UP * 0.4
	v.velocity = Vector3.ZERO
	p._entrar_veiculo(v)
	a.folego.reiniciar()
	p.input.move = Vector2(0, 1)
	await _passos(90)
	_ok(v.agua.apagado, "água funda: motor apaga (%.2f m)" % v.agua.fundo)
	_ok(p.veiculo == v, "o motorista continua no carro (pode sair)")
	var y0 := v.global_position.y
	var x0 := Vector2(v.global_position.x, v.global_position.z)
	await _passos(120)
	_ok(v.global_position.y < y0 - 0.6, "carro afunda (%.1f m em 2 s)" % (y0 - v.global_position.y))
	_ok(Vector2(v.global_position.x, v.global_position.z).distance_to(x0) < 4.0, "sem aceleração na água")
	await _passos(150)
	_ok(a.folego.valor < 100.0 and v.agua.estado == VehicleWaterController.Estado.SUBMERGED, "cabeça submersa no carro gasta fôlego (%.0f)" % a.folego.valor)
	var ar := a.folego.valor
	p.swap_with_nearest()
	await get_tree().physics_frame
	_ok(p.veiculo == null and absf(a.folego.valor - ar) < 1.0, "sai submerso com o mesmo fôlego")
	await _passos(3)
	_ok(a.nadando and p.global_position.distance_to(v.global_position) < 4.5, "sai nadando ao lado do carro")
	_ok(not v.pode_entrar(p), "carro perdido: ninguém entra de novo")
	p.input.jump_held = true
	await _passos(240)
	_ok(not a.cabeca_submersa(), "sobe até a superfície depois de sair")
	# água rasa não mata o carro
	var v2: Veiculo = m.veiculos[1]
	v2.global_position = _ponto(0, 0.25, 0.4)
	v2.velocity = Vector3.ZERO
	await _passos(120)
	_ok(not v2.agua.apagado and v2.agua.estado == VehicleWaterController.Estado.WADING, "água rasa: carro segue funcionando (%s)" % v2.agua.estado)

func _bots() -> void:
	m.set_physics_process(true)
	var q := _ponto(0, 3.0, 6.0)
	var lista: Array[Actor] = []
	for b in m.brains:
		if lista.size() >= 6:
			break
		var x: Actor = b.actor
		if x == p or not x.alive:      # uma etapa anterior pode ter eliminado o bot
			continue
		x.state = Actor.State.GROUND
		x.visible = true
		x.collision_layer = Actor.LAYER_ACTORS
		x.global_position = q + Vector3(lista.size() * 1.5, -1.0, 0)
		x.inventory.slots[0] = WeaponInstance.new(m.weapons[0])
		x.inventory.current = 0
		lista.append(x)
	_por(q + Vector3(0, 60, 0))
	p.state = Actor.State.DEAD
	var atirou := 0
	var mags := []
	var saiu := {}
	for x in lista:
		mags.append(x.inventory.slots[0].mag if x.inventory.slots[0] else 0)
	for i in 60 * 45:
		await get_tree().physics_frame
		for k in lista.size():
			var x: Actor = lista[k]
			x.health = 100.0       # em terra eles brigam: aqui só importa a água
			if not x.agua.molhado():
				saiu[x] = true
			if x.agua.molhado() and x.inventory.slots[0] and x.inventory.slots[0].mag < mags[k]:
				atirou += 1
			elif x.inventory.slots[0]:
				mags[k] = x.inventory.slots[0].mag
	var afogou := 0.0
	for x in lista:
		afogou += x.agua.folego.dano_total
	for x in lista:
		if not saiu.has(x) or x.agua.folego.dano_total > 0.0:
			print("BOT NA AGUA %s vivo=%s em %s inicio=%s dano=%.0f" % [x.display_name, x.alive, x.global_position, q, x.agua.folego.dano_total])
	_ok(saiu.size() == lista.size() and afogou == 0.0, "bots saíram do mar fundo sem se afogar (%d de %d em 45 s)" % [saiu.size(), lista.size()])
	_ok(atirou == 0, "nenhum bot atirou molhado")
