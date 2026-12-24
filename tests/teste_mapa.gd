extends Node
## Minimapa, mapa grande e marcações: conversão reversível, nomes sem sobreposição com a nave,
## toque, pinça, arrasto, teclas, destino em cada estado, equipe e validação de rede.
## Uso: godot --headless --fixed-fps 60 --path . res://tests/teste_mapa.tscn [-- --casas=<casas.png>]
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var falhas := 0
var m: MatchController
var guardado := {}

func _ok(c: bool, t: String) -> void:
	falhas += 0 if c else 1
	print(("OK    " if c else "FALHA ") + t)

func _q(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _toque(i: int, p: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = on
	get_viewport().push_input(e, true)

func _arrasta(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	get_viewport().push_input(e, true)

func _tecla(t: int) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = t
		e.keycode = t
		e.pressed = on
		get_viewport().push_input(e, true)

func _mouse(b: int, p: Vector2, on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.position = p
	e.pressed = on
	get_viewport().push_input(e, true)

func _ready() -> void:
	for a in ARQS:
		guardado[a] = FileAccess.get_file_as_bytes(a) if FileAccess.file_exists(a) else null
	Settings.hud_layout = {}
	Settings.mapa_rotativo = false
	Settings.participantes = 50
	Settings.force_touch = true
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _q(5)
	_conversao()
	m._fechar_sala()
	await _q(5)
	await _voo()
	await _gestos()
	await _teclado()
	await _estados()
	_rede()
	await _casas()
	for a in ARQS:
		if guardado[a] != null:
			FileAccess.open(a, FileAccess.WRITE).store_buffer(guardado[a])
	print("MAPA_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas else 0)

func _conversao() -> void:
	var c := Cartografia.new(m.island.limites_mapa())
	_ok(c.limites.size == Vector2(3000, 3000) and c.world_to_map(Vector3(-1500, 0, -1500)) == Vector2.ZERO and c.world_to_map(Vector3(1500, 0, 1500)) == Vector2.ONE, "limites reais do mapa nos cantos da carta")
	var pts: Array[Vector2] = [Vector2.ZERO, Vector2(-1500, -1500), Vector2(1500, -1500), Vector2(1500, 1500), Vector2(-1500, 1500)]
	for v in m.island.village_info:
		pts.append(Vector2(v.pos.x, v.pos.z))
	for p in m.island.loot_points:
		pts.append(Vector2(p.x, p.z))
	var pior := 0.0
	for tela in [Rect2(1000, 12, 205, 205), Rect2(40, 20, 1200, 680), Rect2(90, 0, 2200, 1015)]:
		for giro in [0.0, 0.7, PI, -2.3]:
			for zoom in [0.23, 1.0, 4.0]:
				c.tela = tela
				c.rot = giro
				c.escala = zoom
				c.centro = Vector2(312, -640)
				for p in pts:
					pior = maxf(pior, c.mundo(c.ponto(p)).distance_to(p))
					pior = maxf(pior, c.map_to_world(c.screen_to_map(c.world_to_minimap(Vector3(p.x, 9, p.y)))).distance_to(p))
	_ok(pior < 0.02, "ida e volta mundo -> tela -> mundo em %d pontos (pior erro %.4f m)" % [pts.size(), pior])
	c.rot = 0.0
	_ok(c.ponto(c.centro + Vector2(0, -100)).y < c.ponto(c.centro).y and c.ponto(c.centro + Vector2(100, 0)).x > c.ponto(c.centro).x, "norte para cima, leste à direita")
	c.rot = 0.9
	var frente := c.ponto(c.centro + Vector2(-sin(0.9), -cos(0.9)) * 50.0) - c.ponto(c.centro)
	_ok(absf(frente.x) < 0.01 and frente.y < 0.0, "girando com a câmera, a frente fica para cima")

func _voo() -> void:
	var mini := m.hud.minimapa
	var g := m.mapa
	g.abrir()
	var bate := 0
	var trocas := 0
	var quadros := 0
	var visiveis := 0
	# a nave cruza o mapa inteiro com o mapa aberto, em 3 rotas
	for rota in [[Vector3(-1400, 200, -300), Vector3(1400, 200, 500)], [Vector3(0, 200, 1400), Vector3(150, 200, -1400)], [Vector3(1300, 200, 1300), Vector3(-1300, 200, -900)]]:
		m.ship.start_point = rota[0]
		m.ship.end_point = rota[1]
		for i in 90:
			m.ship.global_position = (rota[0] as Vector3).lerp(rota[1], i / 90.0)
			await get_tree().process_frame
			for v: VistaMapa in [g, mini]:
				v._dt = 0.03
				v._arrumar_nomes(_livres(v))
				quadros += 1
				visiveis += v.rects_nomes.size()
				for r in v.rects_nomes:
					bate += 1 if r.intersects(v.rect_nave) else 0
					trocas += 0 if v.carta.tela.encloses(r) else 1
				for a in v.rects_nomes.size():
					for b in a:
						bate += 1 if v.rects_nomes[a].intersects(v.rects_nomes[b]) else 0
	_ok(bate == 0 and trocas == 0 and visiveis > quadros * 4, "nomes nunca tocam a nave nem outro nome (%d desenhos, %.1f nomes em média)" % [quadros, visiveis / float(quadros)])
	_ok(m.player.state == Actor.State.IN_SHIP and m.marcacoes.set_waypoint(m.player, Vector2(300, 700)), "marcar o pouso ainda dentro da nave")
	await _q(30)
	_ok(m.marcacoes.marcas.has(m.player), "marca continua durante o voo")
	g.fechar()
	await _q(15)
	_ok(not g.visible and not g.is_processing(), "fechado: o mapa grande não processa nem desenha")

func _livres(v: VistaMapa) -> Array[Rect2]:
	var l: Array[Rect2] = v.reservado()
	v.rect_nave = v._quadro(v.carta.world_to_minimap(m.ship.global_position), 21.0 * v.icone * v.k)
	l.append(v.rect_nave)
	return l

func _gestos() -> void:
	var g := m.mapa
	var mc := m.marcacoes
	mc.remove_waypoint(m.player)
	var mini := m.hud.minimapa
	await _q(3)
	var p := mini.carta.tela.get_center()
	var yaw := m.rig.yaw
	_toque(0, p, true)
	_arrasta(0, p + Vector2(4, 3))
	_ok(not m.touch.is_down("fire") and m.touch._look_fingers.is_empty(), "toque no minimapa não atira nem gira a câmera")
	_toque(0, p, false)
	await _q(12)
	_ok(g.aberto and is_equal_approx(yaw, m.rig.yaw), "toque no minimapa abre o mapa")
	var area := g.carta.tela.size / get_viewport().get_visible_rect().size
	_ok(area.x >= 0.85 and area.x <= 0.95 and area.y >= 0.85 and area.y <= 0.95, "mapa ocupa %d%% da tela" % roundi(area.x * 100))
	var alvo := g.carta.ponto(Vector2(-300, 420))
	_toque(1, alvo, true)
	_toque(1, alvo, false)
	_ok(mc.marcas.has(m.player) and Vector2(mc.marcas[m.player].pos.x, mc.marcas[m.player].pos.z).distance_to(Vector2(-300, 420)) < 0.1, "toque curto marca o ponto exato")
	await get_tree().create_timer(0.3, true, false, true).timeout
	OS.delay_msec(220)
	var antes: Vector3 = mc.marcas[m.player].pos
	var c := g.carta.tela.get_center()
	# pinça: abre em volta de um ponto, que fica parado
	_toque(0, c - Vector2(60, 0), true)
	_toque(1, c + Vector2(60, 0), true)
	var meio := g.carta.mundo(c)
	for i in 12:
		_arrasta(0, c - Vector2(60 + i * 10, 0))
		_arrasta(1, c + Vector2(60 + i * 10, 0))
	_ok(g.zoom > 2.3 and g.carta.mundo(c).distance_to(meio) < 12.0, "pinça dá zoom (%.1fx) no lugar" % g.zoom)
	_toque(0, c, false)
	_toque(1, c, false)
	_ok(mc.marcas[m.player].pos == antes, "pinça não cria marcação")
	var cc := g.carta.centro
	_toque(0, c, true)
	for i in 8:
		_arrasta(0, c + Vector2(-20 * i, -9 * i))
	_toque(0, c + Vector2(-140, -63), false)
	_ok(g.carta.centro.distance_to(cc + Vector2(140, 63) / g.carta.escala) < 1.0 and mc.marcas[m.player].pos == antes, "arrastar move o mapa sem marcar")
	# trocar e tirar
	_toque(0, c, true)
	_toque(0, c, false)
	_ok(mc.marcas.size() == 1 and mc.marcas[m.player].pos != antes, "marcar de novo substitui a anterior")
	_toque(0, c, true)
	_toque(0, c, false)
	_ok(mc.marcas.is_empty(), "tocar na marca tira")
	_toque(0, g.rect_centro().get_center(), true)
	_toque(0, g.rect_centro().get_center(), false)
	await _q(4)
	var eu := Vector2(m.player.global_position.x, m.player.global_position.z)
	_ok(mc.marcas.is_empty() and g.zoom >= 3.0 and g._segue and g.carta.tela.has_point(g.carta.ponto(eu)), "botão centraliza no jogador")
	_toque(0, g.rect_fechar().get_center(), true)
	_toque(0, g.rect_fechar().get_center(), false)
	_ok(not g.aberto and mc.marcas.is_empty(), "X fecha")
	await _q(10)
	g.abrir()
	m.voltar()
	_ok(not g.aberto and not get_tree().paused, "botão voltar do Android fecha o mapa sem pausar")
	# joystick já pressionado continua valendo
	var j := m.touch._joy_base()
	_toque(3, j, true)
	_arrasta(3, j + Vector2(0, -60) * m.touch._scale)
	g.abrir()
	_ok(m.touch.move_vector().y > 0.5, "quem já estava andando continua andando")
	_toque(3, j, false)
	_ok(m.touch.move_vector() == Vector2.ZERO, "soltar o joystick com o mapa aberto para de andar")
	# marca longe, presa na borda com zoom: o toque nela tira (não cria outra)
	g.fechar()
	g.abrir()
	m.marcacoes._ultima.clear()
	m.marcacoes.set_waypoint(m.player, Vector2(-900, -900))
	g.dar_zoom(6.0, g.carta.world_to_minimap(Vector3(600, 0, 600)))
	var pb := g._prender(g.carta.world_to_minimap(m.marcacoes.marcas[m.player].pos), 13.0 * g.icone * g.k)
	_toque(0, pb, true)
	_toque(0, pb, false)
	_ok(not m.marcacoes.marcas.has(m.player), "tocar na marca presa à borda tira a marca")
	get_tree().paused = true
	_ok(not g.visible and not g.aberto, "pausar o jogo esconde o mapa na hora")
	get_tree().paused = false
	var meu := m.actors.find(m.player)
	_ok(not m.marcacoes.receber(m.player, {"id": meu, "equipe": m.player.team}) and not m.marcacoes.receber(null, {"id": -1, "equipe": 0, "tem": false}), "pacote incompleto ou sem dono é recusado")
	g.fechar()
	await _q(10)

func _teclado() -> void:
	Settings.force_touch = false
	var g := m.mapa
	_tecla(KEY_M)
	_ok(g.aberto and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "M abre")
	var c := g.carta.tela.get_center()
	var ponto := c + Vector2(150, 40)
	var mundo := g.carta.mundo(ponto)
	for i in 5:
		_mouse(MOUSE_BUTTON_WHEEL_UP, ponto, true)
	_ok(g.zoom > 2.0 and g.carta.mundo(ponto).distance_to(mundo) < 0.5, "roda dá zoom no cursor (%.1fx)" % g.zoom)
	OS.delay_msec(220)
	_mouse(MOUSE_BUTTON_LEFT, c, true)
	_mouse(MOUSE_BUTTON_LEFT, c, false)
	_ok(m.marcacoes.marcas.has(m.player), "clique marca")
	await _q(3)
	_ok(not m.player.input.fire and not m.player.input.fire_pressed, "clique no mapa não atira")
	_mouse(MOUSE_BUTTON_RIGHT, c, true)
	_ok(m.marcacoes.marcas.is_empty(), "clique direito tira")
	_tecla(KEY_M)
	_ok(not g.aberto, "M fecha")
	_tecla(KEY_M)
	_tecla(KEY_ESCAPE)
	_ok(not g.aberto and not get_tree().paused, "ESC fecha sem abrir a pausa")
	Settings.tecla_mapa = KEY_N
	Settings.aplicar_tecla_mapa()
	_tecla(KEY_M)
	var com_m := g.aberto
	_tecla(KEY_N)
	_ok(not com_m and g.aberto, "tecla do mapa pode ser trocada")
	g.fechar()
	Settings.tecla_mapa = KEY_M
	Settings.aplicar_tecla_mapa()
	Settings.force_touch = true

func _estados() -> void:
	var mc := m.marcacoes
	var pl := m.player
	for i in 3:
		OS.delay_msec(210)
		pl.state = [Actor.State.SKYDIVE, Actor.State.PARACHUTE, Actor.State.GROUND][i]
		pl.global_position = Vector3(0, 300, 0)
		var ok := mc.set_waypoint(pl, Vector2(0, 700))
		await _q(16)
		var d: float = mc.marcas[pl].dist if mc.marcas.has(pl) else -1.0
		_ok(ok and absf(d - pl.global_position.distance_to(mc.marcas[pl].pos)) < 12.0, "destino e distância em %s (%d m)" % [["queda livre", "planador", "chão"][i], d])
	var alvo: Vector3 = mc.marcas[pl].pos
	_ok(alvo.y >= m.island.height_at(0, 700) - 0.1, "marca na superfície (%.1f m)" % alvo.y)
	pl.global_position = alvo + Vector3(25, 1, 0)
	await _q(14)
	_ok(mc.marcas.has(pl), "a 25 m a marca continua")
	pl.global_position = alvo + Vector3(6, 1, 0)
	await _q(14)
	_ok(not mc.marcas.has(pl), "chegando a 10 m a marca some")

func _rede() -> void:
	var mc := m.marcacoes
	var pl := m.player
	var amigo: Actor = m.actors.filter(func(a: Actor) -> bool: return a != pl and a.alive)[0]
	var rival: Actor = m.actors.filter(func(a: Actor) -> bool: return a != pl and a != amigo and a.alive)[0]
	var time := amigo.team
	amigo.team = pl.team
	OS.delay_msec(220)
	_ok(mc.set_waypoint(amigo, Vector2(100, 100)) and mc.set_waypoint(rival, Vector2(200, 100)), "aliado e rival marcam")
	_ok(mc.visiveis(pl) == [amigo], "vejo a marca do aliado e não a do rival")
	_ok(mc.cor(pl) != mc.cor(amigo), "cada integrante tem a sua cor")
	var pac: Dictionary = mc.pacote(amigo)
	_ok(pac.keys().size() == 4 and pac.xz == Vector2(100, 100), "pacote leva só id, equipe, estado e posição")
	OS.delay_msec(220)
	var id: int = m.actors.find(amigo)
	_ok(mc.receber(amigo, {"id": id, "equipe": pl.team, "tem": true, "xz": Vector2(50, 60)}), "pacote válido aceito")
	_ok(not mc.receber(amigo, {"id": id, "equipe": pl.team, "tem": true, "xz": Vector2(51, 60)}), "excesso de marcações recusado")
	OS.delay_msec(220)
	var ruins := [{"id": id, "equipe": pl.team, "tem": true, "xz": Vector2(9000, 0)}, {"id": id, "equipe": pl.team, "tem": true, "xz": Vector2(NAN, 0)},
		{"id": m.actors.find(pl), "equipe": pl.team, "tem": true, "xz": Vector2.ZERO}, {"id": id, "equipe": rival.team, "tem": true, "xz": Vector2.ZERO}, {"tem": true}, {"id": id, "equipe": pl.team, "tem": true, "xz": "x"}]
	_ok(ruins.all(func(d: Dictionary) -> bool: return not mc.receber(amigo, d)), "fora do mapa, NaN, em nome de outro ou incompleto: recusado")
	mc.receber(amigo, {"id": id, "equipe": pl.team, "tem": false})
	_ok(mc.visiveis(pl).is_empty(), "remoção sincronizada")
	amigo.team = time

## Cada telhado da carta existe no mundo e cada construção alta aparece na carta.
func _casas() -> void:
	var arq := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--casas="):
			arq = a.trim_prefix("--casas=")
	if arq == "":
		return
	var img := Image.load_from_file(arq)
	var c := Cartografia.new(m.island.limites_mapa())
	# a colisão dos telhados só existe perto do jogador: aqui carrega a do mapa todo
	var corpo := StaticBody3D.new()
	for t: Vector2i in m.island._content.construcoes._tiles:
		var arq_c := "res://maps/yamato/colisao/s_%02d_%02d.res" % [t.x, t.y]
		if ResourceLoader.exists(arq_c):
			var f := CollisionShape3D.new()
			f.shape = load(arq_c)
			corpo.add_child(f)
	m.add_child(corpo)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var esp := m.get_world_3d().direct_space_state
	var na_carta := 0
	var certos := 0
	for y in range(8, 2040, 3):
		for x in range(8, 2040, 3):
			if img.get_pixel(x, y).r < 0.95:
				continue
			var miolo := true      # só o miolo: a borda depende do arredondamento do pixel
			for d in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]:
				miolo = miolo and img.get_pixel(x + d.x, y + d.y).r > 0.95
			if not miolo:
				continue
			na_carta += 1
			var w := c.map_to_world(Vector2(x + 0.5, y + 0.5) / 2048.0)
			var r := esp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(w.x, 400, w.y), Vector3(w.x, -5, w.y), 1))
			if r and r.position.y > m.island.height_at(w.x, w.y) + 1.8:
				certos += 1
			else:
				print("sem telhado em ", w)
	_ok(na_carta > 200 and certos >= na_carta * 0.97, "telhados da carta existem no mundo: %d de %d pontos" % [certos, na_carta])
	var vistos := 0
	var total := 0
	for cena in m.island._content.construcoes.locais:
		total += 1
		var px := Vector2i(c.world_to_map(cena.global_position) * 2048.0)
		var achou := false
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				achou = achou or img.get_pixel(px.x + dx, px.y + dy).r > 0.5
		vistos += 1 if achou else 0
	_ok(vistos == total, "prédios com nome na carta: %d de %d" % [vistos, total])
