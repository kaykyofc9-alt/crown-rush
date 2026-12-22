extends Node
## Vidraças das janelas numa partida real (Bairro Hanami): tiro quebra e segue, a visão dos
## bots atravessa o vidro inteiro, o corpo atravessa quebrando, golpe e granada quebram,
## e o cano encostado numa parede não atira através dela.
## Uso: godot --path . res://tests/teste_vidro.tscn [pasta_fotos]   (guarda e devolve perfil/config)
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var m: MatchController
var p: Actor
var falhas := 0
var _pasta := ""
var _guardados := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			_pasta = a
	for f in ARQS:
		_guardados[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	m.espera_restante = 99999.0
	p = m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var vids: Dictionary = m.island._content.construcoes.vidracas
	var total := 0
	for t in vids:
		total += (vids[t] as Vidracas).quantos()
	_ok(total > 2000, "vidraças montadas no mapa (%d)" % total)
	await _teste_tiro(vids)
	await _teste_atravessar(vids)
	await _teste_golpe_granada(vids)
	await _teste_cano_na_parede()
	print("VIDRO_FIM falhas=%d" % falhas)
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

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	if _pasta == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_pasta, nome])

func _carregar(pos: Vector3) -> void:
	m.island.preload_around(pos)
	for k in 60:
		m.island.update_streaming(pos)
		p.global_position = pos + Vector3.UP * 0.4
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		await get_tree().process_frame
		if k > 12 and not m.island._content.construcoes.pending():
			break
	await get_tree().physics_frame

func _chao(x: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(x + Vector3.UP * 1.0, x + Vector3.DOWN * 4.0, Actor.LAYER_WORLD)
	var h := p.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if h else -INF

## Painéis no bairro: [vidracas, índice, lado livre (normal para onde o jogador fica)].
## baixo=true: vitrine que começa perto do chão (dá para atravessar andando).
func _achar(vids: Dictionary, baixo: bool, pular := 0, janela := false) -> Array:
	var achados := 0
	for t in vids:
		var v: Vidracas = vids[t]
		for i in v.quantos():
			if not v.inteiro(i):
				continue
			var c := v.centro(i)
			if not L_BAIRRO.has_point(Vector2(c.x, c.z)):
				continue
			var xf: Transform3D = v._xf[i]
			if absf(xf.basis.z.y) > 0.1:
				continue
			var lista: PackedFloat32Array = PackedFloat32Array()
			var alt: float = _tam(v, i).y
			var larg: float = _tam(v, i).x
			if baixo and (larg < 1.2 or alt < 1.8):
				continue
			for lado in [1.0, -1.0]:
				var n: Vector3 = xf.basis.z * lado
				var pe := c + n * 2.5
				var ch := _chao(pe)
				if ch == -INF or c.y - ch > (1.9 if baixo else 2.2) or c.y - ch < 0.6:
					continue
				if baixo and (c.y - alt * 0.5) - ch > 0.45:
					continue
				# janela de pular: peitoril de 0,6–1,2 m e vão de pelo menos 1,2 m de altura
				if janela and (alt < 1.2 or (c.y - alt * 0.5) - ch < 0.6 or (c.y - alt * 0.5) - ch > 1.2 or larg < 0.8):
					continue
				# vão aberto de verdade: fora do caixilho central, nada sólido na passagem
				# (há vitrines decorativas com parede atrás)
				var alvo := c + xf.basis.x * larg * 0.25
				var space := p.get_world_3d().direct_space_state
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(alvo + n * 1.5, alvo - n * 1.5, Actor.LAYER_WORLD)).is_empty():
					continue
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(alvo + n * 1.5, alvo - n * 0.2, Actor.MASCARA_BALA)).get("collider") != v:
					continue
				if baixo:
					var pe2 := alvo + Vector3.UP * ((ch + 0.7) - alvo.y)
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(pe2 + n * 1.5, pe2 - n * 1.5, Actor.LAYER_WORLD)).is_empty():
						continue
				achados += 1
				if achados > pular:
					return [v, i, n, Vector3(pe.x, ch, pe.z), alvo]
	return []

const L_BAIRRO := YamatoLayout.BAIRRO_RECT
static func _tam(v: Vidracas, i: int) -> Vector2:
	var b: Basis = v._mm.get_instance_transform(i).basis
	return Vector2(b.x.length(), b.y.length())

func _teste_tiro(vids: Dictionary) -> void:
	var a := _achar(vids, false)
	_ok(not a.is_empty(), "achou janela com vidro no bairro")
	if a.is_empty():
		return
	var v: Vidracas = a[0]
	var i: int = a[1]
	var n: Vector3 = a[2]
	await _carregar(a[3])
	var c: Vector3 = a[4]
	var space := p.get_world_3d().direct_space_state
	# visão dos bots (LAYER_WORLD) atravessa o vidro; a bala (com LAYER_VIDRO) bate nele
	var olho := c + n * 1.5
	var vis := space.intersect_ray(PhysicsRayQueryParameters3D.create(olho, c - n * 0.3, Actor.LAYER_WORLD))
	var bala := space.intersect_ray(PhysicsRayQueryParameters3D.create(olho, c - n * 0.3, Actor.MASCARA_BALA))
	_ok(vis.is_empty() and bala.get("collider") == v, "bot enxerga através do vidro, a bala bate nele")
	m.rig.camera.global_position = c + n * 3.0 + Vector3.UP * 0.3
	m.rig.camera.look_at(c)
	await _foto("vidro_inteiro")
	var rifle: WeaponData = null
	for wd: WeaponData in m.weapons:
		if not wd.projectile and wd.kind != WeaponData.Kind.MELEE and rifle == null:
			rifle = wd
	p._hitscan(rifle, olho, -n, olho)
	_ok(not v.inteiro(i), "tiro quebra a vidraça")
	var depois := space.intersect_ray(PhysicsRayQueryParameters3D.create(olho, c - n * 0.3, Actor.MASCARA_BALA))
	_ok(depois.get("collider") != v, "vidro quebrado não segura mais a bala")
	await _esperar(0.15)
	await _foto("vidro_quebrando")
	# sniper (projétil): quebra o vidro e segue
	var b := _achar(vids, false, 1)
	if not b.is_empty():
		var v2: Vidracas = b[0]
		await _carregar(b[3])
		var c2: Vector3 = b[4]
		var sn: WeaponData = null
		for wd: WeaponData in m.weapons:
			if wd.projectile:
				sn = wd
		_ok(sn != null, "há arma de projétil")
		if sn:
			m.spawn_projectile(p, sn, c2 + b[2] * 2.0, -b[2])
		await _esperar(0.3)
		_ok(not v2.inteiro(b[1]), "projétil de sniper quebra a vidraça")

func _teste_atravessar(vids: Dictionary) -> void:
	# 1) vitrine da loja (peitoril de 45 cm, menor que o degrau): andando, o corpo sobe no
	#    peitoril e atravessava o vidro. Agora quebra e passa.
	var a := _achar(vids, true)
	_ok(not a.is_empty(), "achou vitrine baixa no bairro")
	if not a.is_empty():
		var v: Vidracas = a[0]
		var i: int = a[1]
		var n: Vector3 = a[2]
		var c: Vector3 = a[4]
		var pe := c + n * 2.2
		await _carregar(Vector3(pe.x, _chao(pe), pe.z))
		p.global_position = Vector3(pe.x, _chao(pe) + 0.05, pe.z)
		p.reset_physics_interpolation()
		p.velocity = Vector3.ZERO
		await _esperar(0.4)
		if OS.get_environment("CR_CONTROLE") != "":
			v.quebrar(i, c)
		for k in 150:
			var d := (c - n * 2.0) - p.global_position
			if OS.get_environment("CR_DIAG") != "" and k % 20 == 0:
				print("     k=%d lado=%.2f alt=%.2f chao=%s" % [k, (p.global_position - c).dot(n), p.global_position.y - c.y, p.is_on_floor()])
			p.yaw = atan2(-d.x, -d.z)
			m.rig.yaw = p.yaw
			p.input.move = Vector2(0, 1)
			# pula o peitoril perto da vitrine
			p.input.jump_pressed = absf((p.global_position - c).dot(n) - 0.9) < 0.15
			p.input.jump_held = p.input.jump_pressed
			await get_tree().physics_frame
		p.input.move = Vector2.ZERO
		p.input.jump_pressed = false
		p.input.jump_held = false
		_ok(not v.inteiro(i), "pular contra a vitrine quebra o vidro")
		_ok((p.global_position - c).dot(n) < -0.3, "e o corpo entra na loja (%.2f m)" % (p.global_position - c).dot(n))
	# 2) vidro baixo (vitrine/porta): correr contra ele quebra e passa
	var base := Vector3(40, 520, 0)
	var chao := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(20, 0.4, 20)
	cs.shape = bx
	chao.add_child(cs)
	add_child(chao)
	chao.global_position = base - Vector3(0, 0.2, 0)
	var vv := Vidracas.new()
	add_child(vv)
	var lista := PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, base.x, base.y + 1.1, base.z - 2.0, 2.4, 2.1])
	vv.montar(lista, 200.0)
	p.global_position = base + Vector3(0, 0.05, 1.5)
	p.reset_physics_interpolation()
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	m.rig.yaw = 0.0
	await _esperar(0.3)
	for k in 90:
		p.input.move = Vector2(0, 1)
		p.input.sprint = true
		p.yaw = 0.0
		await get_tree().physics_frame
	p.input.move = Vector2.ZERO
	p.input.sprint = false
	_ok(not vv.inteiro(0), "correr contra o vidro baixo quebra")
	_ok(p.global_position.z < base.z - 2.5, "e o corpo passa (z=%.2f)" % (p.global_position.z - base.z))
	vv.queue_free()
	chao.queue_free()

func _teste_golpe_granada(vids: Dictionary) -> void:
	var a := _achar(vids, false)
	if a.is_empty():
		return
	var v: Vidracas = a[0]
	var i: int = a[1]
	var n: Vector3 = a[2]
	var c: Vector3 = a[4]
	var pe := c + n * 1.2
	await _carregar(Vector3(pe.x, _chao(pe), pe.z))
	p.global_position = Vector3(pe.x, _chao(pe) + 0.05, pe.z)
	p.reset_physics_interpolation()
	await _esperar(0.2)
	p.input.aim_origin = p.eye_position()
	p.input.aim_dir = (c - p.eye_position()).normalized()
	if OS.get_environment("CR_DIAG") != "":
		var hh := p.pickaxe_ray(p.inventory.melee.data.effective_range)
		print("   picareta: ", hh.get("collider"), " dist=", p.eye_position().distance_to(c), " alcance=", p.inventory.melee.data.effective_range, " estado=", p.state)
	var w := p.inventory.melee
	w.cooldown = 0.0
	p._melee(w)
	p.apply_pickaxe_hit()
	_ok(not v.inteiro(i), "golpe de picareta quebra a vidraça")
	var b := _achar(vids, false)
	if b.is_empty():
		return
	var v2: Vidracas = b[0]
	var c2: Vector3 = b[4]
	Vidracas.quebrar_raio(p.get_world_3d(), c2 + b[2] * 1.0, 2.0)
	_ok(not v2.inteiro(b[1]), "explosão perto quebra a vidraça")

func _teste_cano_na_parede() -> void:
	# parede fina entre o peito e o cano; um bot logo atrás dela
	var base := Vector3(0, 520, 0)
	var chao := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(20, 0.4, 20)
	cs.shape = bx
	chao.add_child(cs)
	add_child(chao)
	chao.global_position = base - Vector3(0, 0.2, 0)
	p.global_position = base + Vector3.UP * 0.05
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	m.rig.yaw = 0.0
	p.reset_physics_interpolation()
	var inv := p.inventory
	inv.slots[0] = WeaponInstance.new(m.weapons[0], true)
	inv.equip(0)
	await _esperar(0.6)
	var muzzle := p.visual.muzzle_position()
	var frente := Vector3(muzzle.x - p.global_position.x, 0, muzzle.z - p.global_position.z)
	var parede := StaticBody3D.new()
	var cs2 := CollisionShape3D.new()
	var bx2 := BoxShape3D.new()
	bx2.size = Vector3(4, 3, 0.12)
	cs2.shape = bx2
	parede.add_child(cs2)
	add_child(parede)
	parede.global_position = p.global_position + frente * 0.55 + Vector3.UP * 1.5
	parede.look_at(parede.global_position + frente, Vector3.UP)
	await get_tree().physics_frame
	var bot: Actor = null
	for a2 in m.actors:
		if a2 != p and a2.alive:
			bot = a2
			break
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	bot.global_position = p.global_position + frente.normalized() * 3.0
	bot.velocity = Vector3.ZERO
	bot.reset_physics_interpolation()
	var vida := bot.health + bot.shield
	_ok(not p._cano_bloqueado(p.visual.muzzle_position()).is_empty(), "cano atravessando a parede é detectado")
	for k in 5:
		p.input.aim_origin = p.eye_position() - frente.normalized() * 2.0
		p.input.aim_dir = (bot.global_position + Vector3.UP * 1.2 - p.input.aim_origin).normalized()
		inv.held().cooldown = 0.0
		inv.held().mag = 30
		p._fire(inv.held())
		await get_tree().physics_frame
	_ok(bot.health + bot.shield >= vida, "encostado na parede não acerta quem está atrás dela (%.0f -> %.0f)" % [vida, bot.health + bot.shield])
	parede.queue_free()
	chao.queue_free()
