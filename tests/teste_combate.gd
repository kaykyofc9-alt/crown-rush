extends Node
## Granada, materiais e construção numa partida real.
## Uso: godot --path . res://tests/teste_combate.tscn -- --sem-espera [pasta_fotos]
var m: MatchController
var p: Actor
var falhas := 0
var _pasta := ""
var base := Vector3.ZERO

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			_pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	p = m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	base = _plano()
	print("BASE ", base)
	await _teste_granada()
	await _teste_loot_granada()
	if has_method("_teste_materiais"):
		await call("_teste_materiais")
	if has_method("_teste_construcao"):
		await call("_teste_construcao")
	await _teste_gelo_lava()
	print("COMBATE_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)

func _ok(cond: bool, nome: String) -> void:
	print(("OK    " if cond else "FALHA ") + nome)
	if not cond:
		falhas += 1

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	if _pasta == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_pasta, nome])

func _chao(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -50, z), 1)
	var h := m.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if h else m.island.height_at(x, z)

## Trecho plano de ~16 m longe de prédios.
func _plano() -> Vector3:
	for k in 200:
		var a := k * 0.7
		var c := p.global_position + Vector3(cos(a), 0, sin(a)) * (20.0 + k * 4.0)
		var y0 := _chao(c.x, c.z)
		var ok := y0 > 4.0 and y0 < 40.0
		if ok and absf(y0 - m.island.height_at(c.x, c.z)) > 0.4:
			ok = false   # algo em cima (telhado, árvore): quer terreno aberto
		# inclui o canto da construção (-8, -8) e onde a parede nasce, à frente dele
		for d in [Vector3(8, 0, 0), Vector3(-8, 0, 0), Vector3(0, 0, 8), Vector3(0, 0, -8),
				Vector3(-8, 0, -8), Vector3(-8, 0, -11), Vector3(-11, 0, -8), Vector3(8, 0, 8)]:
			if absf(_chao(c.x + d.x, c.z + d.z) - y0) > 0.3:
				ok = false
				break
		if ok:
			return Vector3(c.x, y0, c.z)
	return p.global_position

func _por(a: Actor, pos: Vector3) -> void:
	a.global_position = pos + Vector3(0, 0.05, 0)
	a.velocity = Vector3.ZERO
	a.reset_physics_interpolation()

## Bot parado como alvo (sem cérebro).
func _alvo(i: int, pos: Vector3) -> Actor:
	var b: Actor = m.actors[i + 1]
	m.actors.erase(b)
	m.actors.append(b)   # continua na lista (dano/kill), mas o teste controla
	b.state = Actor.State.GROUND
	b.visible = true
	b.collision_layer = Actor.LAYER_ACTORS
	b.set_meta("teste", true)
	for br in m.brains.duplicate():
		if br.actor == b:
			m.brains.erase(br)
	b.input.move = Vector2.ZERO
	b.health = b.max_health
	b.shield = 0.0
	_por(b, pos)
	return b

func _teste_granada() -> void:
	m.set("aquecendo", false)
	_por(p, base)
	var alvo := _alvo(0, base + Vector3(0, 0, -5))
	var escondido := _alvo(1, base + Vector3(4, 0, -9))
	# parede de pedra entre a explosão e o escondido
	var parede := DestructiblePiece.new()
	parede.forma = DestructiblePiece.Forma.PAREDE
	parede.material_type = DestructiblePiece.MaterialType.PEDRA
	m.add_child(parede)
	parede.global_position = base + Vector3(3.0, 0, -7.0)
	parede.look_at(parede.global_position + Vector3(1, 0, -1), Vector3.UP)
	await _esperar(0.3)
	var hp_par := parede.hp
	print("ANTES_GRANADA escondido vida=%.0f vivo=%s pos=%s" % [escondido.health, escondido.alive, escondido.global_position])
	# granada cai entre o alvo e a parede
	var g := Granada.lancar(m, p, base + Vector3(1.0, 1.0, -5.5), Vector3(0, -1, 0))
	g.vel = Vector3.ZERO
	await _esperar(0.4)
	await _foto("granada_antes")
	print("PRE_EXPLOSAO escondido vida=%.0f pos=%s" % [escondido.health, escondido.global_position])
	await _esperar(Granada.PAVIO)
	await _foto("granada_explosao")
	_ok(alvo.health < alvo.max_health, "granada fere alvo exposto (vida %.0f)" % alvo.health)
	_ok(escondido.health >= escondido.max_health, "parede protege alvo escondido (vida %.0f)" % escondido.health)
	_ok(not is_instance_valid(parede) or parede.hp < hp_par, "explosão danifica a parede")
	_ok(not is_instance_valid(g), "granada some depois de explodir")
	# arremesso pelo jogador gasta granada
	p.inventory.granadas = 2
	p.inventory.granada_slot = Inventory.KIT
	p.inventory.bandages = 0
	p.inventory.medkits = 0
	p.inventory.current = Inventory.KIT
	p.input.aim_dir = Vector3(0, 0.2, -1).normalized()
	p.input.fire_pressed = true
	await _esperar(0.2)
	_ok(p.inventory.granadas == 1 and p.granadas_lancadas == 1, "jogador arremessa (restam %d)" % p.inventory.granadas)
	await _esperar(Granada.PAVIO + 0.3)

func _teste_loot_granada() -> void:
	# barra cheia: não pega sozinho; com "Trocar", substitui a casa selecionada
	var inv := p.inventory
	inv.granadas = 0
	inv.granada_slot = Inventory.SEM_CASA
	for i in Inventory.SLOTS:
		inv.slots[i] = WeaponInstance.new(m.weapons[i], true)
	inv.medkits = 1
	inv.shield_potions = 1
	inv.current = 1
	_por(p, base + Vector3(-6, 0, 6))
	m._spawn_item(LootPickup.Kind.GRENADE, 2, p.global_position + Vector3(0.5, 0, 0))
	await _esperar(0.5)
	_ok(inv.granadas == 0, "barra cheia: não pega granada sozinho")
	p.swap_with_nearest()
	await _esperar(0.2)
	_ok(inv.granadas == 2 and inv.granada_slot == 1 and inv.slots[1] == null, "Trocar: granada entra na casa da arma selecionada")
	# casa do energético livre: granada nova empilha na mesma casa
	m._spawn_item(LootPickup.Kind.GRENADE, 1, p.global_position + Vector3(-0.5, 0, 0))
	await _esperar(0.5)
	_ok(inv.granadas == 3 and inv.granada_slot == 1, "granadas empilham na mesma casa")
	await _foto("granada_barra")

func _golpear(alvo: Vector3, n: int) -> void:
	var w := p.inventory.melee
	p.inventory.equip(-1)
	for i in n:
		p.input.aim_dir = (alvo - p.eye_position()).normalized()
		w.cooldown = 0.0
		p._melee(w)
		p.input.aim_origin = p.eye_position()
		p.apply_pickaxe_hit()
		await _esperar(0.12)

func _teste_materiais() -> void:
	var inv := p.inventory
	inv.materiais = [0, 0, 0]
	_por(p, base + Vector3(0, 0, 10))
	var pc := DestructiblePiece.new()
	pc.forma = DestructiblePiece.Forma.PAREDE
	pc.material_type = DestructiblePiece.MaterialType.MADEIRA
	m.add_child(pc)
	pc.global_position = base + Vector3(0, 0, 8.6)
	await _esperar(0.2)
	await _golpear(pc.centro(), 3)
	_ok(inv.materiais[0] >= 2 * DestruicaoDados.MATERIAL_POR_GOLPE[0], "picareta em madeira dá madeira (%d)" % inv.materiais[0])
	inv.materiais = [DestruicaoDados.MATERIAL_MAX - 2, 0, 0]
	inv.ganhar_material(0, 50)
	_ok(inv.materiais[0] == DestruicaoDados.MATERIAL_MAX, "material para no máximo")
	if is_instance_valid(pc):
		pc.destroy()

func _teste_construcao() -> void:
	var inv := p.inventory
	inv.materiais = [100, 0, 0]
	var spot := base + Vector3(-8, 0, -8)
	_por(p, spot)
	await _esperar(0.3)
	p.modo_construir = true
	p.material_construir = 0
	p.peca_construir = 0
	p.input.aim_dir = Vector3(0, 0, -1)
	p._build_cd = 0.0
	var ok := p.construir_agora()
	await _esperar(0.1)
	_ok(ok and inv.materiais[0] == 100 - DestruicaoDados.CUSTO_PECA, "constrói parede e gasta material")
	var r := Construcao.alvo(p, DestructiblePiece.Forma.PAREDE, Vector3(0, 0, -1))
	_ok(not r.ok and r.motivo == "ocupado", "não constrói duas peças no mesmo lugar")
	# parede recém-colocada cresce até a vida máxima
	var parede: DestructiblePiece = BuildingGridManager.get_piece(r.coords)
	_ok(parede != null and parede.hp < parede.max_hp, "peça nasce com parte da vida")
	await _esperar(DestruicaoDados.TEMPO_CONSTRUCAO[0] + 0.3)
	_ok(parede != null and is_equal_approx(parede.hp, parede.max_hp), "peça cresce até a vida máxima")
	# bala para na parede
	var alvo_tiro := parede.centro() if parede else p.eye_position() + Vector3(0, 0, -3)
	var q := PhysicsRayQueryParameters3D.create(p.eye_position(), p.eye_position() + (alvo_tiro - p.eye_position()) * 2.0, Actor.LAYER_WORLD)
	var h := p.get_world_3d().direct_space_state.intersect_ray(q)
	_ok(not h.is_empty() and h.collider is DestructiblePiece, "parede construída bloqueia tiro")
	# rampa olhando para outro lado; piso
	p._build_cd = 0.0
	p.peca_construir = 1
	p.input.aim_dir = Vector3(1, 0, 0)
	_ok(p.construir_agora(), "constrói rampa")
	p._build_cd = 0.0
	p.peca_construir = 2
	p.input.aim_dir = Vector3(-1, 0, 0)
	_ok(p.construir_agora(), "constrói piso")
	await _esperar(0.4)
	m.rig.follow_actor(p)
	p.input.aim_dir = Vector3(0, -0.2, -1).normalized()
	p.peca_construir = 0
	await _esperar(0.3)
	await _foto("construcao")
	# sem material: não constrói
	inv.materiais = [0, 0, 0]
	p._build_cd = 0.0
	p.input.aim_dir = Vector3(0, 0, 1)
	_ok(not p.construir_agora(), "sem material não constrói")
	p.modo_construir = false

## Lago congelado escorrega (mantém o embalo sem comando); lava queima.
func _teste_gelo_lava() -> void:
	var L := preload("res://scripts/yamato/yamato_layout.gd")
	var c: Vector2 = L.px(L.LAGOS_GELO[0][0])
	_por(p, Vector3(c.x, m.island.height_at(c.x, c.y), c.y))
	await _esperar(0.4)
	p.velocity = Vector3(6, 0, 0)
	p.input.move = Vector2.ZERO
	await _esperar(0.5)
	var vel_gelo := Vector2(p.velocity.x, p.velocity.z).length()
	_ok(m.island.piso_especial(p.global_position) == 1 and vel_gelo > 3.0, "gelo escorrega (%.1f m/s depois de 0,5 s solto)" % vel_gelo)
	_por(p, base)
	await _esperar(0.4)
	p.velocity = Vector3(6, 0, 0)
	await _esperar(0.5)
	_ok(Vector2(p.velocity.x, p.velocity.z).length() < 0.5, "chão normal freia")
	var lava: Vector3 = m.island._lava_c
	var hp := p.health
	_por(p, lava + Vector3(0, 0.2, 0))
	await _esperar(1.0)
	_ok(p.health < hp, "lava queima (vida %.0f → %.0f)" % [hp, p.health])
	p.health = p.max_health
