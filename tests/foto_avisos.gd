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
		if b.actor.team != p.team and bots.size() < 2:
			bots.append(b.actor)
			b.actor.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.5).timeout
	for b in m.brains:
		b.actor.process_mode = Node.PROCESS_MODE_DISABLED   # ninguém bate no jogador durante a foto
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
	var tiro_ok := false
	bots[1].global_position = base + rt * 30.0 + fw * 5.0
	m.on_tiro_inimigo(bots[1])
	for x: Array in m.hud._sons:
		tiro_ok = tiro_ok or int(x[2]) == 1
	print("TIROS ouvido marcado=%s (times %d e %d)" % [tiro_ok, p.team, bots[1].team])
	m.hud.marcar_som(base - fw * 10.0 - rt * 9.0, 0)
	Granada.lancar(m, bots[1], base + fw * 6.0 + Vector3.UP * 2.0, (fw + Vector3.UP * 0.2).normalized() * 0.05)
	Granada.lancar(m, bots[1], base - fw * 9.0 + rt * 3.0 + Vector3.UP * 1.0, Vector3.DOWN * 0.02)
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta + "/avisos.png")
	# levando tiro: escudo (esquerda), vida (atrás, rajada) e capa (frente à direita)
	for g in get_tree().get_nodes_in_group("granadas"):
		g.queue_free()
	var de := func(v: Vector3, dano: float, capa: bool, esc: float) -> void:
		var b := bots[0] if v.dot(rt) < 0.0 else bots[1]
		b.global_position = base + v
		p.shield = esc
		p.health = p.max_health
		p.take_damage(dano, b, capa, "teste")
	de.call(-rt * 20.0, 25.0, false, 100.0)
	var antes := m.hud._tiros.size()
	de.call(rt * 9.0 - fw * 14.0, 30.0, false, 0.0)
	de.call(rt * 9.0 - fw * 14.0, 30.0, false, 0.0)
	print("TIROS azul=%s rajada junta=%s vermelha=%s" % [antes == 1 and m.hud._tiros[0].cor == HUD.TIRO_ESCUDO, m.hud._tiros.size() == 2, m.hud._tiros[1].cor == HUD.TIRO_VIDA])
	bots[1] = m.brains[7].actor
	de.call(rt * 9.0 + fw * 14.0, 80.0, true, 0.0)
	p.take_damage(5.0, null, false, "Queda", true)
	print("TIROS capa=%s queda sem seta=%s" % [m.hud._tiros[2].cor == HUD.TIRO_CAPA, m.hud._tiros.size() == 3])
	await get_tree().create_timer(0.22).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta + "/tiros.png")
	await get_tree().create_timer(HUD.TIRO_DURA + 0.2).timeout
	print("TIROS somem=%s" % m.hud._tiros.is_empty())
	print("FOTO_AVISOS sons=%d granadas=%d" % [m.hud._sons.size(), get_tree().get_nodes_in_group("granadas").size()])
	for f in ARQS:
		if _guardados[f] == null:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		else:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(_guardados[f])
	get_tree().quit()
