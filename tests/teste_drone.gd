extends Node
## Eliminação: loot espalha em arcos e o drone coleta a alma; o corpo some no fim.
## Uso: godot --path . res://tests/teste_drone.tscn -- <pasta>
var m: MatchController
var falhas := 0
var pasta := ""
var BASE := Vector3(0, 600, 0)

func _ok(c: bool, t: String) -> void:
	print(("OK    " if c else "FALHA ") + t)
	if not c:
		falhas += 1

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	# um ponto de terra firme na ilha (o loot usa a altura do terreno)
	for r in range(0, 400, 20):
		var h: float = m.island.height_at(r, r * 0.5)
		if h > 2.0:
			BASE = Vector3(r, h + 0.6, r * 0.5)
			break
	var chao := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(40, 1, 40)
	cs.shape = bx
	chao.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bx.size
	mi.mesh = bm
	chao.add_child(mi)
	m.add_child(chao)
	chao.global_position = BASE + Vector3(0, -0.5, 0)
	# parede perto: o loot não pode atravessar
	var parede := StaticBody3D.new()
	var cs2 := CollisionShape3D.new()
	var bx2 := BoxShape3D.new()
	bx2.size = Vector3(0.3, 3, 6)
	cs2.shape = bx2
	parede.add_child(cs2)
	m.add_child(parede)
	parede.global_position = BASE + Vector3(1.2, 1.5, 0)
	await get_tree().physics_frame
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var bot: Actor = m.brains[0].actor
	m.brains.clear()
	m.actors.erase(bot)
	bot.input.move = Vector2.ZERO
	bot.state = Actor.State.GROUND
	bot.visible = true
	bot.collision_layer = Actor.LAYER_ACTORS
	bot.global_position = BASE + Vector3(0, 0.05, 0)
	bot.reset_physics_interpolation()
	for i in 3:
		bot.inventory.slots[i] = WeaponInstance.new(load(["res://resources/weapons/faisca_ar.tres", "res://resources/weapons/trovao.tres", "res://resources/weapons/agulha.tres"][i]))
	bot.inventory.ammo = {1: 60, 2: 90, 3: 12, 4: 5}
	bot.inventory.medkits = 2
	bot.inventory.shield_potions = 1
	# barra de armas do jogador cheia (confere os ícones 2D das armas nos slots)
	for i in 3:
		m.player.inventory.slots[i] = WeaponInstance.new(load(["res://resources/weapons/vespa_smg.tres", "res://resources/weapons/rojao.tres", "res://resources/weapons/agulha.tres"][i]))
	m.player.inventory.medkits = 1
	m.player.inventory.shield_potions = 2
	m.player.inventory.equip(0)
	m.player.global_position = BASE + Vector3(-4, 0.1, 4)
	m.player.reset_physics_interpolation()
	m.player.state = Actor.State.GROUND
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = BASE + Vector3(-4.5, 2.6, 5.5)
	cam.look_at(BASE + Vector3(0, 1.3, 0))
	cam.current = true
	await get_tree().create_timer(0.5).timeout
	var antes := m._all_pickups.size()
	bot._die(null, "teste", false)
	var novos: Array = m._all_pickups.slice(antes)
	_ok(novos.size() == 9, "loot do eliminado: %d itens (3 armas, 4 munições, kit, poção)" % novos.size())
	var voando := 0
	for p in novos:
		if (p as LootPickup).em_voo():
			voando += 1
	_ok(voando == novos.size(), "todos saem voando do corpo (%d)" % voando)
	_ok(m._drones.size() == 1, "drone coletor criado")
	var fotos := [0.25, 0.9, 1.6, 2.3, 2.8, 3.4, 4.3]
	var k := 0
	var t := 0.0
	while t < 5.6:
		await get_tree().process_frame
		t += get_process_delta_time()
		cam.current = true
		cam.global_position = BASE + Vector3(-2.6, 2.4, 3.2)
		cam.look_at(BASE + Vector3(0, 1.6, 0))
		if k < fotos.size() and t >= fotos[k]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/drone_%d.png" % [pasta, k])
			k += 1
	var dist_ok := true
	var pousou := true
	var atravessou := false
	for p in novos:
		var lp := p as LootPickup
		var d := Vector2(lp.global_position.x - BASE.x, lp.global_position.z - BASE.z).length()
		dist_ok = dist_ok and d > 0.2 and d < 2.8
		# o chão do teste é uma caixa; onde o relevo fica acima dela, o loot pousa no relevo
		var piso := maxf(BASE.y, m.island.height_at(lp.global_position.x, lp.global_position.z))
		pousou = pousou and not lp.em_voo() and absf(lp.global_position.y - piso) < 0.2
		atravessou = atravessou or lp.global_position.x - BASE.x > 1.05
	_ok(dist_ok, "loot espalhado em volta (0,2–2,8 m)")
	_ok(pousou, "loot assentou no chão e pode ser pego")
	_ok(not atravessou, "loot não atravessa a parede")
	_ok(m.pickups_near(BASE, 3.0).size() == novos.size(), "loot aparece na busca de coleta")
	_ok(not bot.visual.visible, "corpo some depois da coleta")
	var vivos := 0
	for d in m._drones:
		if is_instance_valid(d):
			vivos += 1
	_ok(vivos == 0, "drone foi embora e foi liberado")
	m._coletar_alma(bot)   # chamar de novo com drone liberado na lista não pode dar erro
	print("DRONE_FIM falhas=%d" % falhas)
	get_tree().quit()
