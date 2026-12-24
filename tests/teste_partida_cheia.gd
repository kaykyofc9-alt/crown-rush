extends Node
## Partida inteira só com bots (o jogador também é controlado pela IA), com as contas do modo.
## Uso: godot --headless --path . --fixed-fps 60 res://tests/teste_partida_cheia.tscn -- --sem-espera --autopilot --participantes=100 [--limite=900]
var m: MatchController
var falhas := 0
var antes := {}
var saltos := 0
var parados := {}
var minuto := 0
var primeiro_tiro := -1.0
var primeiro_abate := -1.0
var danos := 0
var costas := 0
var lado := 0
var investigou := 0
var flancos := 0
var emboscadas := 0
var causas := {}
var humanos := 0
var alvos_no_jogador := 0
var amostras_alvo := 0
var limite := 1500.0
var _st := {}
var _marca := {}      # posição há 30 s, para achar quem ficou preso
var presos_amostras := 0
var amostras := 0

func _ok(c: bool, t: String) -> void:
	if not c:
		falhas += 1
	print(("OK  " if c else "FALHA ") + t)

func _ready() -> void:
	var quer := 50
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--participantes="):
			quer = int(a.get_slice("=", 1))
		elif a.begins_with("--limite="):
			limite = float(a.get_slice("=", 1))
	process_physics_priority = 100
	if "--sem-lod" in OS.get_cmdline_user_args():      # comparação: todos no movimento completo
		var sim := Actor.SIM
		sim.movimento_leve = false
		sim.ameaca = 1.0e6
		sim.passo_combate_longe = 2
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	_ok(m.actors.size() == quer, "participantes = %d" % m.actors.size())
	_ok(m.alive_count == quer, "contador de vivos = %d" % m.alive_count)
	var nomes := {}
	for a in m.actors:
		nomes[a.display_name] = true
		a.damaged.connect(func(_q: float, _h: bool, de: Actor) -> void:
			if de == null or de == a:
				return
			danos += 1
			var v := (de.global_position - a.global_position) * Vector3(1, 0, 1)
			var ang := rad_to_deg((-a.global_basis.z).angle_to(v.normalized())) if v.length() > 0.5 else 0.0
			if ang > 120.0:
				costas += 1
			elif ang > 60.0:
				lado += 1)
		a.died.connect(func(_v: Actor, quem: Actor, fonte: String, _hs: bool) -> void:
			causas[fonte] = causas.get(fonte, 0) + 1
			if quem != null and primeiro_abate < 0.0:
				primeiro_abate = m.match_time)
	_ok(nomes.size() == quer, "nomes diferentes = %d" % nomes.size())

func _physics_process(_d: float) -> void:
	if m == null:
		return
	m.hud._lobby_t = -1.0      # o jogador caiu: não volta sozinho para o lobby
	for a in m.actors:
		if a.alive and a.state == Actor.State.GROUND and a.veiculo == null and not a.is_vaulting():
			var p := a.global_position
			if antes.has(a):
				var d := p.distance_to(antes[a])
				# o maior passo honesto: 10 m/s durante 6 passos pulados = 1 m
				if d > 2.2 and not (a.drone != null and a.drone.ativo()) and a._arremesso_t <= 0.0:
					saltos += 1
					if saltos <= 8:
						print("SALTO %.2f m %s de %s para %s lod=%d" % [d, a.display_name, antes[a], p, a._lod])
			antes[a] = p
		else:
			antes.erase(a)
		if primeiro_tiro < 0.0 and a.input.fire and a.state == Actor.State.GROUND and a.inventory.best_slot() >= 0:
			primeiro_tiro = m.match_time
	if Engine.get_physics_frames() % 30 == 0:
		for b in m.brains:
			if not b.actor.alive:
				continue
			var e: int = 1 if b.mode == BotBrain.Mode.INVESTIGAR else (2 if b._flanco != Vector3.INF else 0)
			if e == 1 and b._espreita > 0.0:
				e = 3
			if e != _st.get(b, 0):
				investigou += int(e == 1)
				flancos += int(e == 2)
				emboscadas += int(e == 3)
			_st[b] = e
			if b.enemy != null:
				amostras_alvo += 1
				alvos_no_jogador += int(b.enemy == m.player)
	if Engine.get_physics_frames() % 1800 == 0:
		_presos()
	if int(m.match_time / 60.0) > minuto:
		minuto = int(m.match_time / 60.0)
		var modos := {}
		for b in m.brains:
			if b.actor.alive:
				var n: String = BotBrain.Mode.keys()[b.mode]
				modos[n] = modos.get(n, 0) + 1
		print("MINUTO %d vivos=%d zona=%.0f ram=%.0fMB nos=%d %s" % [minuto, m.alive_count, m.zone.radius, OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), modos])
	if m.alive_count <= 1 or m.match_time > limite:
		_fim()

func _presos() -> void:
	for b in m.brains:
		var a := b.actor
		if not a.alive or a.state != Actor.State.GROUND:
			continue
		var p := a.global_position
		if _marca.has(a) and b.mode in [BotBrain.Mode.LOOT, BotBrain.Mode.ROAM, BotBrain.Mode.ZONE]:
			amostras += 1
			if p.distance_to(_marca[a]) < 4.0:
				presos_amostras += 1
				print("PRESO %s %s em %s alvo=%s dist=%.1f dy=%.1f rota=%d/%d lod=%d agua=%s" % [a.display_name, BotBrain.Mode.keys()[b.mode], p.snapped(Vector3.ONE * 0.1), b.target_pos.snapped(Vector3.ONE * 0.1), Vector2(p.x - b.target_pos.x, p.z - b.target_pos.z).length(), b.target_pos.y - p.y, b._passo, b._rota.size(), a._lod, a.agua.molhado()])
		_marca[a] = p

func _fim() -> void:
	var vivos := 0
	for a in m.actors:
		vivos += int(a.alive)
	_ok(vivos == m.alive_count, "vivos contados = %d" % vivos)
	_ok(m.alive_count <= 1, "partida terminou (%.0f s, vivos=%d)" % [m.match_time, m.alive_count])
	_ok(saltos == 0, "teleportes = %d" % saltos)
	print("PARTIDA n=%d dur=%.0fs 1o_tiro=%.0fs 1o_abate=%.0fs danos=%d costas=%.0f%% lado=%.0f%% investigou=%d emboscadas=%d flancos=%d mira_no_jogador=%.1f%% causas=%s" % [m.actors.size(), m.match_time, primeiro_tiro, primeiro_abate, danos,
		100.0 * costas / maxi(danos, 1), 100.0 * lado / maxi(danos, 1), investigou, emboscadas, flancos, 100.0 * alvos_no_jogador / maxi(amostras_alvo, 1), causas])
	print("PRESOS %d de %d amostras de 30 s (%.0f%%)" % [presos_amostras, amostras, 100.0 * presos_amostras / maxi(amostras, 1)])
	print("PARTIDA_FIM falhas=%d" % falhas)
	m = null
	get_tree().quit()
