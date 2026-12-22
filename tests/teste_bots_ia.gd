extends Node
## IA dos bots contra o jogador, num campo plano:
##  A) bot armado não fica colado: mantém distância mínima e contorna;
##  B) bot apanhando recua (de costas, atirando);
##  C) bot só com a picareta foge de quem atira (não corre para cima).
## Uso: godot --path . res://tests/teste_bots_ia.tscn   (guarda e devolve perfil/config)
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var m: MatchController
var p: Actor
var falhas := 0
var _guardados := {}

func _ready() -> void:
	for f in ARQS:
		_guardados[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.set("aquecendo", false)
	m.espera_restante = 99999.0
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	p = m.player
	var base := _plano(p.global_position)
	_por(p, base)
	_base = base
	m.rig.follow_actor(p)
	# só um bot ativo por vez; os outros ficam na nave
	var br: BotBrain = null
	for b in m.brains:
		if b.actor != p:
			br = b
			break
	var bot := br.actor
	br.skill = 0.6
	await _cena_a(br, bot, base)
	await _cena_b(br, bot, base)
	await _cena_c(br, bot, base)
	await _cena_d(br, bot, base)
	await _cena_e(br, bot, base)
	await _cena_f(br, bot, base)
	print("BOTSIA_FIM falhas=%d" % falhas)
	for f in ARQS:
		if _guardados[f] == null:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		else:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(_guardados[f])
	get_tree().quit(1 if falhas > 0 else 0)

func _ok(c: bool, t: String) -> void:
	print(("OK    " if c else "FALHA ") + t)
	if not c:
		falhas += 1

func _por(a: Actor, pos: Vector3) -> void:
	a.state = Actor.State.GROUND
	a.visible = true
	a.collision_layer = Actor.LAYER_ACTORS
	a.global_position = pos + Vector3(0, 0.1, 0)
	a.velocity = Vector3.ZERO
	a._peak_y = a.global_position.y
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
		for d in [Vector3(16, 0, 0), Vector3(-16, 0, 0), Vector3(0, 0, 16), Vector3(0, 0, -16), Vector3(11, 0, 11), Vector3(-11, 0, -11), Vector3(11, 0, -11), Vector3(-11, 0, 11)]:
			if absf(_chao(c.x + d.x, c.z + d.z) - y0) > 0.6:
				ok = false
				break
		if ok:
			return Vector3(c.x, y0, c.z)
	return de

var _base := Vector3.ZERO
func _preparar(br: BotBrain, bot: Actor, pos: Vector3, arma: int) -> void:
	_por(p, _base)
	_por(bot, pos)
	bot.alive = true
	bot.max_health = 900.0
	bot.health = 900.0
	bot.shield = 0.0
	for i in Inventory.SLOTS:
		bot.inventory.slots[i] = null
	if arma >= 0:
		bot.inventory.slots[0] = WeaponInstance.new(m.weapons[arma], true)
		bot.inventory.ammo = {1: 400, 2: 400, 3: 400, 4: 400}
		bot.inventory.current = 0
	else:
		bot.inventory.current = -1
	bot.inventory.granadas = 0
	br.enemy = p
	br.mode = BotBrain.Mode.FIGHT
	br._reaction = 0.0
	br._recuo_t = 0.0
	br._fuga_t = 0.0
	br._evitar_t = 0.0
	br._melee_pausa = 0.0
	br._dano_rec = 0.0
	br._cover_pos = Vector3.INF
	br._cover_t = 0.0
	br._cover_cd = 99.0   # sem correr para cobertura: mede só o recuo/distância
	br._granada_cd = 99.0
	await get_tree().create_timer(0.3).timeout

func _vida_jogador() -> void:
	p.health = p.max_health
	p.velocity = Vector3.ZERO

func _arma(kind: int) -> int:
	for i in m.weapons.size():
		if m.weapons[i].kind == kind:
			return i
	return 0

func _cena_a(br: BotBrain, bot: Actor, base: Vector3) -> void:
	await _preparar(br, bot, base + Vector3(1.4, 0, 0), _arma(WeaponData.Kind.SMG))
	var t := 0.0
	var colado := 0.0
	var soma := 0.0
	var n := 0
	while t < 6.0:
		_vida_jogador()
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		if t < 1.5:
			continue
		var d := Vector2(bot.global_position.x - p.global_position.x, bot.global_position.z - p.global_position.z).length()
		soma += d
		n += 1
		if d < 2.0:
			colado += dt
	print("  A: distância média %.1f m, colado (<2 m) %.1f s de 4,5 s" % [soma / maxi(n, 1), colado])
	_ok(soma / maxi(n, 1) > 3.3 and colado < 0.7, "bot com SMG não fica colado no jogador")

func _cena_b(br: BotBrain, bot: Actor, base: Vector3) -> void:
	await _preparar(br, bot, base + Vector3(9, 0, 0), _arma(WeaponData.Kind.RIFLE))
	await get_tree().create_timer(1.0).timeout
	var d0 := bot.global_position.distance_to(p.global_position)
	# rajada do jogador: 4 tiros de 70 em 1 s
	for k in 4:
		bot.take_damage(70.0, p, false, "teste")
		_vida_jogador()
		await get_tree().create_timer(0.25).timeout
	var t := 0.0
	var d_max := d0
	while t < 1.6:
		_vida_jogador()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		d_max = maxf(d_max, bot.global_position.distance_to(p.global_position))
	print("  B: distância %.1f -> até %.1f m (recuo %.1f s restantes)" % [d0, d_max, br._recuo_t])
	_ok(d_max > d0 + 1.5, "bot apanhando recua")

func _cena_c(br: BotBrain, bot: Actor, base: Vector3) -> void:
	await _preparar(br, bot, base + Vector3(-5, 0, 0), -1)
	var rifle := _arma(WeaponData.Kind.RIFLE)
	p.inventory.slots[0] = WeaponInstance.new(m.weapons[rifle], true)
	p.inventory.equip(0)
	await get_tree().create_timer(0.3).timeout
	var d0 := bot.global_position.distance_to(p.global_position)
	bot.take_damage(40.0, p, false, "teste")
	var t := 0.0
	var mais_perto := d0
	while t < 3.0:
		_vida_jogador()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		mais_perto = minf(mais_perto, bot.global_position.distance_to(p.global_position))
	var d1 := bot.global_position.distance_to(p.global_position)
	print("  C: picareta contra rifle: %.1f -> %.1f m (mais perto %.1f)" % [d0, d1, mais_perto])
	_ok(d1 > d0 + 8.0 and mais_perto > 2.5, "bot só com a picareta foge de quem atira")

## Picareta contra picareta: bate e se afasta (não fica colado matando em 2 s).
func _cena_d(br: BotBrain, bot: Actor, base: Vector3) -> void:
	for i in Inventory.SLOTS:
		p.inventory.slots[i] = null
	p.inventory.current = -1
	await _preparar(br, bot, base + Vector3(3, 0, 0), -1)
	p.shield = 0.0
	_vida_jogador()
	await get_tree().create_timer(0.3).timeout
	var perdeu := 0.0
	var t := 0.0
	var colado := 0.0
	var d_min := 99.0
	var tiros := 0
	while t < 6.0:
		var antes := p.health
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		perdeu += maxf(antes - p.health, 0.0)
		if p.health < 30.0:
			p.health = p.max_health
		var d := Vector2(bot.global_position.x - p.global_position.x, bot.global_position.z - p.global_position.z).length()
		if d < 1.7:
			colado += dt
		d_min = minf(d_min, d)
		if bot.input.fire:
			tiros += 1
		if OS.has_environment("CR_DIAG") and Engine.get_physics_frames() % 20 == 0:
			print("    d=%.1f modo=%d pausa=%.1f fire=%s mv=%s bot=%s p=%s yaw=%.2f vel=%s st=%d" % [d, br.mode, br._melee_pausa, bot.input.fire, bot.input.move, bot.global_position, p.global_position, bot.yaw, bot.velocity, bot.state])
	_vida_jogador()
	print("  D: picareta x picareta: dano %.0f em 6 s, colado %.1f s, mais perto %.1f, quadros com golpe %d" % [perdeu, colado, d_min, tiros])
	_ok(perdeu <= 120.0 and perdeu >= 20.0 and colado < 3.5, "bot de picareta bate e se afasta (dano %.0f em 6 s)" % perdeu)

## De picareta na mão mas com arma no inventário: ao levar tiro saca a arma.
func _cena_e(br: BotBrain, bot: Actor, base: Vector3) -> void:
	await _preparar(br, bot, base + Vector3(5, 0, 0), _arma(WeaponData.Kind.RIFLE))
	bot.inventory.equip(-1)
	await get_tree().create_timer(0.3).timeout
	var rifle := _arma(WeaponData.Kind.RIFLE)
	p.inventory.slots[0] = WeaponInstance.new(m.weapons[rifle], true)
	p.inventory.equip(0)
	bot.take_damage(30.0, p, false, "teste")
	await get_tree().create_timer(1.0).timeout
	var h := bot.inventory.held()
	print("  E: depois do tiro segura %s" % (h.data.display_name if h else "nada"))
	_ok(h != null and not h.is_melee(), "bot de picareta na mão saca a arma ao levar tiro")

## Só com a picareta e o jogador armado (sem atirar ainda): não vai para cima.
func _cena_f(br: BotBrain, bot: Actor, base: Vector3) -> void:
	await _preparar(br, bot, base + Vector3(6, 0, 0), -1)
	br.mode = BotBrain.Mode.ROAM
	br.enemy = null
	var rifle := _arma(WeaponData.Kind.RIFLE)
	p.inventory.slots[0] = WeaponInstance.new(m.weapons[rifle], true)
	p.inventory.equip(0)
	var t := 0.0
	var mais_perto := 99.0
	while t < 3.0:
		_vida_jogador()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		mais_perto = minf(mais_perto, bot.global_position.distance_to(p.global_position))
	print("  F: picareta vendo jogador armado: mais perto %.1f m" % mais_perto)
	_ok(mais_perto > 3.0, "bot só com picareta não parte para cima de quem está armado")
