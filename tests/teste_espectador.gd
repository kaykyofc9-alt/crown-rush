extends Node
## Drone com as casas cheias (pegar trocando e destrocar), tela de eliminado (posição, dano,
## abates, tempo), modo espectador, troca de assistido e volta automática ao lobby.
## Guarda e devolve o perfil. Uso: godot --path . res://tests/teste_espectador.tscn -- --sem-espera [pasta]
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var _guardado := {}
var falhas := 0
var pasta := ""
var m: MatchController

func _ok(c: bool, t: String) -> void:
	print(("OK    " if c else "FALHA ") + t)
	if not c:
		falhas += 1

func _t(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(n: String) -> void:
	if pasta == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/esp_%s.png" % [pasta, n])

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	for a in ARQS:
		if FileAccess.file_exists(a):
			_guardado[a] = FileAccess.get_file_as_bytes(a)
	# sai da cena atual para sobreviver à volta ao lobby
	await get_tree().process_frame
	var raiz := get_tree().root
	get_parent().remove_child(self)
	raiz.add_child(self)
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	while not (get_tree().current_scene is MatchController):
		await get_tree().process_frame
	m = get_tree().current_scene
	await _t(1.5)
	await _drone()
	await _morte()
	print("ESPECTADOR_FIM falhas=%d" % falhas)
	for a in _guardado:
		var f := FileAccess.open(a, FileAccess.WRITE)
		f.store_buffer(_guardado[a])
		f.close()
	get_tree().quit()

func _no_chao(a: Actor, pos: Vector3) -> void:
	a.state = Actor.State.GROUND
	a.visible = true
	a.collision_layer = Actor.LAYER_ACTORS
	a.global_position = pos
	a.velocity = Vector3.ZERO
	a.reset_physics_interpolation()

func _drone() -> void:
	var p := m.player
	var v: Veiculo = m.veiculos[0]
	# longe do veículo (senão o botão vira "Dirigir")
	var pos := v.global_transform * Vector3(-9.0, 1.0, 0)
	pos.y = m.island.height_at(pos.x, pos.z) + 0.3
	_no_chao(p, pos)
	m.rig.follow_actor(p)
	await _t(0.6)
	for i in 3:
		p.inventory.slots[i] = WeaponInstance.new(m.weapons[i], true)
	p.inventory.current = 1
	p._on_weapon_changed()
	var arma1: String = p.inventory.slots[1].data.id
	m._spawn_item(LootPickup.Kind.DRONE, 1, p.global_position + Vector3(0.3, 0.2, 0))
	await _t(1.2)
	_ok(p.drone == null, "casas cheias: não pega o drone sozinho")
	_ok(m.touch.context_swap == "Trocar: Drone Crow Lift", "aparece o botão: '%s'" % m.touch.context_swap)
	await _foto("drone")
	p.swap_with_nearest()
	_ok(p.drone != null and p.inventory.drone_slot == 1 and p.inventory.slots[1] == null, "Trocar: drone entra na casa selecionada")
	await _t(1.2)
	_ok(m.touch.context_swap.begins_with("Trocar: ") and not m.touch.context_swap.contains("Drone"), "a arma largada pode ser pega de volta: '%s'" % m.touch.context_swap)
	p.swap_with_nearest()
	_ok(p.drone == null and p.inventory.slots[1] != null and p.inventory.slots[1].data.id == arma1, "destrocar: arma volta e o drone cai no chão")
	await _t(1.2)
	p.swap_with_nearest()
	_ok(p.drone != null, "pega o drone de novo")
	await _t(0.3)
	var y0 := p.global_position.y
	var usou := p.usar_drone()
	await _t(1.6)
	_ok(usou and p.global_position.y > y0 + 5.0, "drone sobe o personagem (%.1f m)" % (p.global_position.y - y0))
	p._perder_drone()

func _morte() -> void:
	var p := m.player
	# bots no chão, espalhados perto
	for i in m.actors.size():
		var a := m.actors[i]
		if a != p and i < 6:
			var q := p.global_position + Vector3(6.0 * i, 0, 8)
			q.y = m.island.height_at(q.x, q.z) + 0.3
			_no_chao(a, q)
	var autor := m.actors[1]
	p.damage_dealt = 321.0
	p.kills = 4
	p.take_damage(99999.0, autor, false, "Teste", true)
	var total := m.actors.size()
	await _t(1.8)
	await _foto("faixa")
	var t := 0.0
	while m.hud._end_panel == null and t < 6.0:
		await _t(0.2)
		t += 0.2
	await _t(0.3)
	_ok(m.hud._end_panel != null, "tela de eliminado aparece")
	var txt := ""
	for l in m.hud._end_panel.find_children("*", "Label", true, false):
		txt += (l as Label).text + "|"
	print("  textos: ", txt.replace("\n", " "))
	_ok("VOCÊ FOI ELIMINADO" in txt and "#%d de %d" % [p.place, total] in txt and "321" in txt and "ABATES" in txt and "TEMPO VIVO" in txt, "mostra posição, dano, abates e tempo")
	_ok(m.hud._lobby_t > 40.0 and m.hud._btn_lobby.text.contains("(4"), "contagem: " + m.hud._btn_lobby.text)
	var pn := (m.hud._end_panel.get_child(0) as Control).get_global_rect()
	var tela := m.hud.get_viewport_rect().size
	_ok(pn.get_center().distance_to(tela * 0.5) < 3.0 and pn.size.y < tela.y, "painel centralizado e dentro da tela")
	await _foto("resultado")
	# clique de verdade no botão (não só o sinal): nada pode estar por cima dele
	var alvo_b := m.hud._btn_assistir.get_global_rect().get_center()
	for ap in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = ap
		ev.position = m.hud.get_viewport().get_final_transform() * alvo_b
		ev.global_position = ev.position
		Input.parse_input_event(ev)
		await _t(0.15)
	_ok(m.espectador != null, "clique em ASSISTIR funciona")
	if m.espectador == null:
		m.hud._assistir()
	await _t(1.0)
	_ok(m.foco == autor and m.rig.target == autor, "assiste quem eliminou (%s)" % m.foco.display_name)
	_ok(m.hud._lobby_t < 0.0 and m.hud._end_panel == null, "assistindo: sem contagem")
	_ok(m.rig.camera.global_position.distance_to(autor.global_position) < 8.0, "câmera perto do assistido (%.1f m)" % m.rig.camera.global_position.distance_to(autor.global_position))
	await _foto("assistindo")
	m.espectador.trocar(1)
	await _t(0.3)
	var segundo := m.foco
	_ok(segundo != autor and segundo.alive, "troca de assistido (%s)" % segundo.display_name)
	segundo.take_damage(99999.0, autor, false, "Teste", true)
	await _t(2.2)
	_ok(m.foco == autor, "assistido caiu: passa para quem o eliminou")
	for a in m.actors:
		if a.alive and a != autor:
			a.take_damage(99999.0, autor, false, "Teste", true)
	await _t(3.2)
	_ok(m.vencedor == autor and m.hud._end_panel != null and not m.hud._btn_assistir.visible, "sobrou um: tela final com o vencedor")
	await _foto("fim")
	m.hud._lobby_t = 0.5
	await _t(4.0)
	var c := get_tree().current_scene
	_ok(c != null and not (c is MatchController), "contagem zerou: voltou ao lobby")
