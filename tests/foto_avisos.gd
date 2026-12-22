extends Node
## Foto do HUD com os avisos: passos de um inimigo andando atrás/à esquerda, tiro à direita
## e duas granadas (uma na frente, na tela, e outra atrás, fora dela).
## Uso: godot --path . res://tests/foto_avisos.tscn -- <pasta>   (guarda e devolve perfil/config)
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var m: MatchController
var _guardados := {}

func _ready() -> void:
	var pasta := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "."
	for f in ARQS:
		_guardados[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.set("aquecendo", false)
	m.espera_restante = 99999.0
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var p := m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	var base := p.global_position
	var bots: Array[Actor] = []
	for b in m.brains:
		if b.actor != p and bots.size() < 2:
			bots.append(b.actor)
			b.actor.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.5).timeout
	var fw := -m.rig.camera.global_basis.z
	fw.y = 0
	fw = fw.normalized()
	var rt := fw.cross(Vector3.UP)
	var ok := 0
	for t in 40:
		# inimigo "andando" atrás e à esquerda (14 m)
		bots[0].state = Actor.State.GROUND
		bots[0].alive = true
		bots[0].global_position = base - fw * 10.0 - rt * 9.0
		bots[0].velocity = rt * 4.0
		m.on_tiro_inimigo(bots[1]) if t == 30 else null
		await get_tree().process_frame
	bots[1].global_position = base + rt * 30.0 + fw * 5.0
	m.on_tiro_inimigo(bots[1])
	m.hud.marcar_som(base - fw * 10.0 - rt * 9.0, 0)
	Granada.lancar(m, bots[1], base + fw * 6.0 + Vector3.UP * 2.0, (fw + Vector3.UP * 0.2).normalized() * 0.05)
	Granada.lancar(m, bots[1], base - fw * 9.0 + rt * 3.0 + Vector3.UP * 1.0, Vector3.DOWN * 0.02)
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta + "/avisos.png")
	print("FOTO_AVISOS sons=%d granadas=%d" % [m.hud._sons.size(), get_tree().get_nodes_in_group("granadas").size()])
	for f in ARQS:
		if _guardados[f] == null:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		else:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(_guardados[f])
	get_tree().quit()
