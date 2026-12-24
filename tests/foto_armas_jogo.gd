extends Node
## Armas dentro da partida: na mão, mirando e no chão. Uso (com --armas=2):
## godot --path . res://tests/foto_armas_jogo.tscn -- <pasta> --sem-espera --armas=2 [--ciclo=1 --hora=17]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const IDS := ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"]
func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [OS.get_cmdline_user_args()[0], nome], 0.92)

func _ready() -> void:
	var m: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var p := m.player
	var xz: Vector2 = L.BAIRRO_RECT.get_center()
	p.state = Actor.State.GROUND
	p.visible = true
	p.global_position = Vector3(xz.x, m.island.height_at(xz.x, xz.y) + 1.0, xz.y)
	p.reset_physics_interpolation()
	m.rig.follow_actor(p)
	m.rig.yaw = 2.2
	m.rig.pitch = 0.0
	await get_tree().create_timer(3.0).timeout
	m.zone.visible = false
	for id in IDS:
		p.inventory.slots[1] = WeaponInstance.new(load("res://resources/weapons/%s.tres" % id))
		p.inventory.equip(1)
		p.visual.set_weapon(p.inventory.held().data)
		p.input.aim = false
		await get_tree().create_timer(0.7).timeout
		await _foto("jogo_" + id)
		p.input.aim = true
		await get_tree().create_timer(0.7).timeout
		await _foto("mira_" + id)
	p.input.aim = false
	m.hud.visible = false
	# de perto, de lado: câmera própria
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 40
	p.inventory.slots[1] = WeaponInstance.new(load("res://resources/weapons/faisca_ar.tres"))
	p.inventory.equip(1)
	p.visual.set_weapon(p.inventory.held().data)
	var f := -p.global_basis.z
	for i in 5:
		m.spawn_weapon_pickup(load("res://resources/weapons/%s.tres" % IDS[i]), p.global_position + Vector3(i * 1.25 - 2.5, 0, 6.0))
	cam.make_current()
	cam.global_position = p.global_position + Vector3(0, 1.7, 9.2)
	cam.look_at(p.global_position + Vector3(0, 0.3, 6.0))
	await get_tree().create_timer(1.0).timeout
	await _foto("chao")
	for lado in [1.0, -1.0]:
		cam.global_position = p.global_position + p.visual.global_basis.x * 2.2 * lado + p.visual.global_basis.z * 0.9 + Vector3.UP * 1.5
		cam.look_at(p.global_position + Vector3.UP * 1.15)
		await get_tree().create_timer(0.4).timeout
		await _foto("perto_%d" % int(lado))
	print("ARMASJOGO_FIM ", f)
	get_tree().quit()
