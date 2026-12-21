extends Node
## Fotos dos efeitos de tiro e da mira: fogo do cano + cápsulas + traçante, sangue,
## poeira de pouso/deslize, mira de quadril e luneta de sniper.
## Uso: godot --path . res://tests/foto_tiro.tscn -- <pasta>
var m: MatchController
var p: Actor
var pasta := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	p = m.player
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	p.state = Actor.State.GROUND
	p.visible = true
	m.rig.follow_actor(p)
	var c := Vector3(260, 0, -120)
	c.y = m.island.height_at(c.x, c.z) + 0.5
	p.global_position = c
	p.velocity = Vector3.ZERO
	p.inventory.slots[1] = WeaponInstance.new(load("res://resources/weapons/faisca_ar.tres"), true)
	p.inventory.slots[2] = WeaponInstance.new(load("res://resources/weapons/agulha.tres"), true)
	p.inventory.equip(1)
	p.inventory_changed.emit()
	await _esperar(2.0)
	var fps0 := Engine.get_frames_per_second()
	# 1) rajada de fuzil vista de lado
	var cam := Camera3D.new()
	add_child(cam)
	var frente := -p.global_basis.z
	var lado := frente.cross(Vector3.UP).normalized()
	cam.global_position = p.global_position + lado * 2.6 + Vector3(0, 1.5, 0) + frente * 1.2
	cam.look_at(p.global_position + frente * 2.0 + Vector3(0, 1.3, 0))
	cam.current = true
	m.hud.visible = false
	var cano := p.visual.muzzle_position()
	for k in 6:
		m.spawn_tiro(p, p.inventory.slots[1].data, cano, frente)
		m.spawn_tracer(cano, cano + frente * 60.0 + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), 0), Color.WHITE, 0)
		await get_tree().create_timer(0.1).timeout
	m.spawn_tiro(p, p.inventory.slots[1].data, cano, frente)
	m.spawn_tracer(cano, cano + frente * 60.0, Color.WHITE, 0)
	await get_tree().process_frame
	Engine.time_scale = 0.03
	var ef: EfeitosTiro = m.effects.tiro
	var vis := 0
	for f in ef._fogo_p:
		if f.visible:
			vis += 1
	var tv := 0
	for t in ef._tra:
		if t.visible:
			tv += 1
	print("DEBUG fogos=%d tracantes=%d cano=%s cam=%s" % [vis, tv, cano, m.rig.camera.global_position])
	await _foto("tiro_lado")
	cam.global_position = cano + lado * 1.1 + Vector3(0, 0.12, 0) + frente * 0.2
	cam.look_at(cano + frente * 0.25)
	await get_tree().process_frame
	for f in ef._fogo_p:
		if f.visible:
			print("DEBUG2 fogo=%s tela=%s" % [f.global_position, cam.unproject_position(f.global_position)])
	await _foto("tiro_perto")
	Engine.time_scale = 1.0
	# 2) sangue e impacto
	var alvo := p.global_position + frente * 4.0 + Vector3(0, 1.4, 0)
	m.spawn_sangue(alvo, frente, true)
	m.spawn_impact(alvo + frente * 2.0 + Vector3(0, -1.0, 0), Vector3.UP)
	cam.global_position = alvo - lado * 1.6 - frente * 0.4
	cam.look_at(alvo + frente * 0.4)
	await _esperar(0.08)
	await _foto("sangue")
	# 3) poeira de pouso + deslize
	m.spawn_poeira(p.global_position, 1.0, true)
	for k in 6:
		m.spawn_poeira(p.global_position + frente * k * 0.5, 0.8, false)
	cam.global_position = p.global_position + lado * 4.0 + Vector3(0, 1.8, 0)
	cam.look_at(p.global_position + Vector3(0, 0.3, 0))
	await _esperar(0.25)
	await _foto("poeira")
	# loot no chão (várias raridades + itens)
	var armas := ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"]
	for k in armas.size():
		var d: WeaponData = load("res://resources/weapons/%s.tres" % armas[k])
		var pos := p.global_position + frente * 6.0 + lado * (k - 2) * 1.8
		pos.y = m.island.height_at(pos.x, pos.z)
		m.spawn_weapon_pickup(d, pos)
	cam.global_position = p.global_position + frente * 1.5 + Vector3(0, 1.6, 0)
	cam.look_at(p.global_position + frente * 6.0 + Vector3(0, 0.4, 0))
	await _esperar(0.4)
	await _foto("loot")
		# 4) mira de quadril (câmera do jogo) e 5) luneta
	cam.current = false
	m.rig.camera.current = true
	m.hud.visible = true
	await _esperar(0.5)
	var pc := p.global_position
	var fr := -m.rig.camera.global_basis.z
	var ld := m.rig.camera.global_basis.x
	m.hud.marcar_som(pc + ld * 10.0 + fr * 4.0, 0)
	m.hud.marcar_som(pc - fr * 12.0 - ld * 6.0, 0)
	m.hud.marcar_som(pc - ld * 40.0 + fr * 30.0, 1)
	await _esperar(0.1)
	await _foto("mira")
	p.inventory.equip(2)
	p.inventory_changed.emit()
	p.input.aim = true
	p.aiming = true
	m.rig.zoom = 8.0
	m.rig.scoped = true
	m.hud.teste_luneta = true
	m.rig.zoom = 8.0
	m.rig.camera.fov = 70.0 / 8.0
	await _esperar(0.6)
	await _foto("luneta")
	print("FOTO_TIRO_FIM fps=%d" % fps0)
	get_tree().quit()

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, nome])
