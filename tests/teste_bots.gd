extends Node
## IA tática dos bots numa partida real: brigam entre si, deslizam, constroem,
## jogam granada e juntam material. Uso: godot --path . res://tests/teste_bots.tscn -- [pasta_fotos]
var m: MatchController
var falhas := 0
var _pasta := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			_pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.set("aquecendo", false)
	var base := _plano(m.player.global_position)
	# jogador longe e invisível para não atrapalhar
	m.player.global_position = base + Vector3(0, 200, 0)
	m.player.state = Actor.State.IN_SHIP
	var lutadores: Array[Actor] = []
	var cerebros: Array[BotBrain] = []
	var coletor: BotBrain = null
	for br in m.brains:
		var a := br.actor
		if a == m.player:
			continue
		if lutadores.size() < 4:
			lutadores.append(a)
			cerebros.append(br)
		elif coletor == null:
			coletor = br
	var ang := 0.0
	for i in lutadores.size():
		var a := lutadores[i]
		var pos := base + Vector3(cos(ang) * 11.0, 0, sin(ang) * 11.0)
		ang += TAU / lutadores.size()
		_por(a, pos)
		a.inventory.slots[0] = WeaponInstance.new(m.weapons[i % 3], true)
		a.inventory.ammo = {1: 400, 2: 400, 3: 400, 4: 400}
		a.inventory.granadas = 3
		a.inventory.granada_slot = 2
		a.inventory.materiais = [60, 30, 0]
		a.inventory.current = 0
		cerebros[i].skill = 0.5 + i * 0.15
		cerebros[i].mode = BotBrain.Mode.ROAM
	# coletor: sem material, perto de árvores, longe da briga
	var cpos := _perto_de_arvore(base)
	_por(coletor.actor, cpos)
	coletor.actor.inventory.materiais = [0, 0, 0]
	coletor.actor.inventory.slots[0] = WeaponInstance.new(m.weapons[0], true)
	coletor.mode = BotBrain.Mode.ROAM
	coletor._farm_cd = 0.0
	# os demais bots continuam na nave
	m.rig.follow_actor(lutadores[0])
	# espera assentar no chão (o teletransporte pode vir com velocidade da nave)
	for a in lutadores:
		a.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	for a in lutadores + [coletor.actor]:
		a.max_health = 900.0
		a.health = a.max_health
	for i in lutadores.size():
		var idx := i
		lutadores[i].damaged.connect(func(v: float, _h: bool, at: Actor) -> void:
			if OS.has_environment("BOTS_DEBUG"):
				print("DANO %d <- %s %.0f (hp %.0f)" % [idx, at.name if at else "?", v, lutadores[idx].health]))
	var deslizes := 0
	var deslizando := {}
	var dano_bots := 0.0
	var hp0 := {}
	for a in lutadores:
		hp0[a] = a.health + a.shield
	var t := 0.0
	var fotos := 0
	while t < 26.0:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		for a in lutadores:
			var s := a._slide_t > 0.0
			if s and not deslizando.get(a, false):
				deslizes += 1
			deslizando[a] = s
		if OS.has_environment("BOTS_DEBUG") and (absf(fmod(t, 2.0)) < 0.017 or lutadores.any(func(a): return a.inventory.current == 2)):
			var linha := "t=%.0f" % t
			for i in lutadores.size():
				var a: Actor = lutadores[i]
				linha += " | %d g%d j%.1f m%d hp%.0f mat%s cur%d inim%s" % [i, a.inventory.granadas, cerebros[i]._jogando_granada, cerebros[i].mode, a.health, str(a.inventory.materiais), a.inventory.current, "s" if cerebros[i].enemy else "n"]
			print(linha)
		if _pasta != "" and fotos < 3 and t > 6.0 + fotos * 6.0:
			fotos += 1
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/bots_%d.png" % [_pasta, fotos])
	var construidas := 0
	var granadas := 0
	for a in lutadores:
		dano_bots += maxf(float(hp0[a]) - (a.health + a.shield), 0.0) if a.alive else float(hp0[a])
		construidas += a.pecas_construidas
		granadas += a.granadas_lancadas
	var mats: Array = coletor.actor.inventory.materiais
	print("COLETOR modo=%d alvo=%s dist=%.1f" % [coletor.mode, coletor._farm_alvo, coletor.actor.global_position.distance_to(cpos)])
	print("BOTS dano=%.0f deslizes=%d construidas=%d granadas=%d material_coletor=%d vivos=%d" % [dano_bots, deslizes, construidas, granadas, int(mats[0]) + int(mats[1]) + int(mats[2]), lutadores.filter(func(a): return a.alive).size()])
	_ok(dano_bots > 100.0, "bots se ferem entre si")
	_ok(deslizes > 0, "bots deslizam no combate")
	# construção desligada (DestruicaoDados.CONSTRUCAO_ATIVA): bots não constroem nem coletam material
	if DestruicaoDados.CONSTRUCAO_ATIVA:
		_ok(construidas > 0, "bots constroem ao tomar dano")
	else:
		_ok(construidas == 0, "construção desligada: bots não constroem")
	_ok(granadas > 0, "bots jogam granada")
	if DestruicaoDados.CONSTRUCAO_ATIVA:
		_ok(int(mats[0]) + int(mats[1]) + int(mats[2]) > 0, "bot sem material vai quebrar árvore/objeto")
	print("BOTS_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)

func _ok(cond: bool, nome: String) -> void:
	print(("OK    " if cond else "FALHA ") + nome)
	if not cond:
		falhas += 1

func _por(a: Actor, pos: Vector3) -> void:
	a.state = Actor.State.GROUND
	a.visible = true
	a.collision_layer = Actor.LAYER_ACTORS
	a.global_position = pos + Vector3(0, 0.1, 0)
	a.velocity = Vector3.ZERO
	a._peak_y = a.global_position.y   # altura da nave não vira dano de queda
	a.reset_physics_interpolation()

func _chao(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -50, z), 1)
	var h := m.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if h else m.island.height_at(x, z)

func _plano(de: Vector3) -> Vector3:
	for k in 300:
		var a := k * 0.7
		var c := de + Vector3(cos(a), 0, sin(a)) * (20.0 + k * 4.0)
		var y0 := _chao(c.x, c.z)
		if y0 < 4.0 or y0 > 40.0 or absf(y0 - m.island.height_at(c.x, c.z)) > 0.4:
			continue
		var ok := true
		for d in [Vector3(13, 0, 0), Vector3(-13, 0, 0), Vector3(0, 0, 13), Vector3(0, 0, -13), Vector3(9, 0, 9), Vector3(-9, 0, -9)]:
			if absf(_chao(c.x + d.x, c.z + d.z) - y0) > 0.6:
				ok = false
				break
		if ok:
			return Vector3(c.x, y0, c.z)
	return de

## Ponto a ~6 m de uma árvore, 120+ m longe da briga.
func _perto_de_arvore(longe_de: Vector3) -> Vector3:
	var space := m.get_world_3d().direct_space_state
	var esf := SphereShape3D.new()
	esf.radius = 10.0
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = esf
	pq.collision_mask = Actor.LAYER_WORLD
	for k in 60:
		var a := k * 0.9
		var c := longe_de + Vector3(cos(a), 0, sin(a)) * (130.0 + k * 6.0)
		c.y = _chao(c.x, c.z)
		if c.y < 3.0:
			continue
		pq.transform = Transform3D(Basis(), c)
		for h in space.intersect_shape(pq, 16):
			if not m.island.consultar(h.collider, int(h.shape)).is_empty():
				return c
	return longe_de + Vector3(150, 0, 0)
