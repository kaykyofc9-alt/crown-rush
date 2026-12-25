extends Node
## 4x4 sem internet, do começo ao fim. O jogador fica parado (ou joga, com --autopilot).
##   ... res://tests/teste_4x4.tscn -- --sem-perfil [--autopilot] [--vel=4] [--fotos=pasta] [--tempo=60]
var m: Partida4x4Local
var falhas := 0
var _foto := ""
var _tempo := 0.0
var _quadros := 0
var _pior := 0.0

func ok(nome: String, certo: bool, extra := "") -> void:
	print("%s %s %s" % ["ok   " if certo else "FALHA", nome, extra])
	if not certo:
		falhas += 1

func _arg(n: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return padrao

func _ready() -> void:
	_foto = _arg("fotos", "")
	_tempo = float(_arg("tempo", "0"))
	Engine.time_scale = float(_arg("vel", "1"))
	Engine.max_physics_steps_per_frame = 16
	Settings.participantes = 100          # a escolha do lobby não pode mudar o 4x4
	Settings.map_id = "coroa"
	m = load("res://scenes/partida_4x4.tscn").instantiate()
	add_child(m)
	_rodar.call_deferred()

func _process(delta: float) -> void:
	if m and m.regras.rodada > 0 and _tempo > 0.0:
		_quadros += 1
		_pior = maxf(_pior, delta)

func _tirar(n: String) -> void:
	if _foto != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/q4_%s.jpg" % [_foto, n], 0.88)

func _espera(cond: Callable, limite: float) -> bool:
	var t := 0.0
	while not cond.call():
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > limite:
			return false
	return true

func _rodar() -> void:
	var r := m.regras
	var fins := []
	m.match_ended.connect(func(v: bool, l: int) -> void: fins.append([v, l]))
	ok("8 participantes no Yamatō", m.actors.size() == 8 and m.island is YamatoMap)
	ok("4 em cada time", m.actors.filter(func(a: Actor) -> bool: return a.team == m.player.team).size() == 4)
	ok("a rodada começa", await _espera(func() -> bool: return r.rodada == 1, 40.0), "aos %.1f s de sala" % m.espera_restante)
	var visto := 0
	var parado := m.player.global_position
	await get_tree().create_timer(2.5).timeout
	await _tirar("preparo")
	ok("ninguém anda no preparo", m.actors.all(func(a: Actor) -> bool: return a.global_position.distance_to(r.pos[m.actors.find(a)]) < 1.5), str(parado))
	var ini := m.player.health
	m.player.take_damage(30.0, m.actors[1], false, "teste")
	ok("sem dano no preparo", m.player.health == ini)
	ok("a luta começa", await _espera(func() -> bool: return r.fase == Rodadas4x4.Fase.LUTA, 8.0))
	var ali: Actor = m.actors.filter(func(a: Actor) -> bool: return a != m.player and a.team == m.player.team)[0]
	var v0 := ali.health + ali.shield
	ali.take_damage(20.0, m.player, false, "teste")
	ok("aliado não fere aliado", ali.health + ali.shield == v0)
	var t0 := Time.get_ticks_msec()
	var q0 := _quadros
	var viu_plateia := false
	var voltou := 0
	var nl := 0
	while fins.is_empty():
		await get_tree().process_frame
		var s := (Time.get_ticks_msec() - t0) / 1000.0
		if _foto != "" and s > nl * 6.0 + 3.0 and nl < 5:
			nl += 1
			await _tirar("luta%d" % nl)
		if m.espectador != null:
			if not viu_plateia:
				await get_tree().create_timer(0.8).timeout
				await _tirar("assistindo")
			viu_plateia = true
			if m.espectador and m.espectador.alvo and m.espectador.alvo.team != m.player.team and m.actors.any(func(a: Actor) -> bool: return a.alive and a.team == m.player.team):
				ok("assiste só ao próprio time", false)
		if r.rodada != visto:
			if visto > 0:
				voltou += 1
				ok("rodada %d: todos vivos de novo" % r.rodada, m.actors.all(func(a: Actor) -> bool: return a.alive) and m.espectador == null and m.foco == m.player and m.alive_count == 8, "placar %s" % [r.placar])
				await get_tree().create_timer(0.5).timeout
				if m.controller.process_mode == Node.PROCESS_MODE_DISABLED:
					ok("controles voltam", false)
			visto = r.rodada
		if _tempo > 0.0 and s > _tempo:
			print("Q4 fps=%.1f pior=%.0f ms draws=%d tri=%dk" % [(_quadros - q0) / s, _pior * 1000.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
			break
		if s > 230.0:
			ok("a partida acaba", false, "rodada %d placar %s" % [r.rodada, r.placar])
			break
	if not fins.is_empty():
		ok("a partida acaba uma vez", fins.size() == 1 and maxi(r.placar[0], r.placar[1]) == r.meta, "placar %s em %d rodadas, venceu=%s lugar=%d abates=%d" % [r.placar, r.rodada, fins[0][0], fins[0][1], m.player.kills])
		ok("o resultado bate com o placar", fins[0][0] == (r.placar[m.player.team] == r.meta))
		await get_tree().create_timer(3.0 * Engine.time_scale).timeout
		ok("tela de resultado aberta", is_instance_valid(m.hud._end_panel))
		await _tirar("fim")
	print("teste_4x4 falhas=%d" % falhas)
	Engine.time_scale = 1.0
	get_tree().quit(falhas)
