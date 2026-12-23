extends Node
## Teste das mecânicas novas numa partida real (sem sala de espera):
## picareta em carro e árvore, baú, degrau, pausa e tela de eliminado.
## Uso: godot --path . res://tests/teste_mecanicas.tscn -- --sem-espera [pasta_fotos]

var m: MatchController
var p: Actor
var falhas := 0
var _pasta := ""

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
	await _teste_carro()
	await _teste_arvore()
	await _teste_bau()
	await _teste_degrau()
	await _teste_slots()
	await _teste_pausa()
	await _teste_eliminado()
	print("MECANICAS_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)

func _ok(cond: bool, nome: String) -> void:
	print(("OK    " if cond else "FALHA ") + nome)
	if not cond:
		falhas += 1

## A pose do jogador (arma, kit e lata na mão) é atualizada em _process, depois do passo
## de física: espera dois quadros desenhados para conferir o que aparece. Quem chama confere
## logo depois e só então volta ao ritmo da física (ver _sincronizar).
func _pose() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

## Volta ao início de um passo de física: os pulsos de entrada dados a seguir são lidos no passo.
func _sincronizar() -> void:
	await get_tree().physics_frame

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	if _pasta == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_pasta, nome])

func _por(pos: Vector3, olhar: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	var d := olhar - pos
	p.yaw = atan2(-d.x, -d.z)
	m.rig.yaw = p.yaw

## Golpeia com a picareta mirando no ponto até `n` vezes (respeita a cadência).
func _golpear(alvo: Vector3, n: int, parar: Callable) -> int:
	var w := p.inventory.melee
	p.inventory.equip(-1)
	for i in n:
		p.input.aim_dir = (alvo - p.eye_position()).normalized()
		w.cooldown = 0.0
		p._melee(w)
		# o dano sai no impacto da animação: aplica já, mirando a partir dos olhos
		p.input.aim_origin = p.eye_position()
		p.apply_pickaxe_hit()
		await _esperar(0.12)
		if parar.call():
			return i + 1
	return n

func _teste_slots() -> void:
	var pickup := p._pickup_timer
	p._pickup_timer = 1.0
	var anterior := p.inventory
	var vida := p.health
	var escudo := p.shield
	var inv := Inventory.new(anterior.melee.data)
	p.inventory = inv
	p.health = p.max_health * 0.5
	p.shield = 0.0
	inv.medkits = 1
	inv.shield_potions = 1
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	# Entrega os pulsos ao mesmo ciclo de física que lê mouse e touch.
	await get_tree().physics_frame
	p.input.switch_to = 1
	p.input.fire_pressed = true
	await get_tree().physics_frame
	_ok(inv.current == 1 and inv.held() == null, "slot vazio deixa as mãos vazias")
	await _pose()
	_ok(p.visual._weapon_model == null and not p.visual._weapon_holder.visible and not p.visual.rig.arma_visivel, "slot vazio esconde a arma")
	await _sincronizar()
	p.input.switch_to = Inventory.KIT
	p.input.fire = true
	await get_tree().physics_frame
	_ok(p.using_item() == "" and inv.medkits == 1 and p.health == p.max_health * 0.5, "selecionar kit não cura nem com tiro já segurado")
	await _pose()
	_ok(p.visual.rig._kit != null and p.visual.rig._kit.visible and inv.held() == null, "kit aparece na mão")
	await _sincronizar()
	p.input.fire = false
	p.input.fire_pressed = true
	await get_tree().physics_frame
	_ok(p.using_item() == "medkit" and p.health < p.max_health and inv.medkits == 1, "tiro inicia o tempo de uso do kit")
	p._update_healing(p.rules.medkit_time)
	_ok(p.health == p.max_health and inv.medkits == 0 and p.using_item() == "", "kit cura e consome uma unidade no fim")
	p.input.fire_pressed = true
	await get_tree().physics_frame
	await _pose()
	_ok(p.using_item() == "" and not p.visual.rig._kit.visible, "kit esgotado não usa energético")
	await _sincronizar()
	p.input.switch_to = Inventory.ENERGETICO
	await get_tree().physics_frame
	await _pose()
	_ok(p.using_item() == "" and p.visual.rig._lata.visible, "selecionar energético só mostra a lata")
	await _sincronizar()
	p.input.fire_pressed = true
	await get_tree().physics_frame
	_ok(p.using_item() == "shield", "tiro inicia o energético")
	p.input.switch_to = 0
	await get_tree().physics_frame
	_ok(p.using_item() == "" and inv.shield_potions == 1 and p.shield == 0.0, "trocar de slot cancela sem gastar")
	p._pickup_timer = pickup
	p.inventory = anterior
	p.health = vida
	p.shield = escudo
	p._select_slot(-1)
	m.controller.process_mode = Node.PROCESS_MODE_INHERIT

func _teste_carro() -> void:
	var carros: Carros = m.island._content.carros
	_ok(carros._carros.size() > 0, "carros existem no mapa (%d)" % carros._carros.size())
	if carros._carros.is_empty():
		return
	var corpo: StaticBody3D = carros._carros.keys()[0]
	var c := corpo.global_position
	var lado := corpo.global_basis.x
	_por(c + lado * 1.6, c)
	await _esperar(0.5)
	var antes := carros._carros.size()
	var golpes := await _golpear(c + Vector3(0, 0.9, 0), 12, func() -> bool: return carros._carros.size() < antes)
	_ok(carros._carros.size() == antes - 1, "picareta destrói carro (%d golpes)" % golpes)
	await _foto("carro")

func _teste_arvore() -> void:
	var veg: YamatoVegetacao = m.island._content.vegetacao
	# acha uma célula ativa com árvore perto do jogador
	await _esperar(1.0)
	var achou := false
	for c in veg._ativas:
		var no: Node3D = veg._ativas[c]
		for corpo in no.get_children():
			if corpo is StaticBody3D and corpo.has_meta("formas"):
				var formas: Array = corpo.get_meta("formas")
				for fi in formas.size():
					var item: Array = veg._cel[c][formas[fi]]
					if item[0] in ["folhosa", "sakura", "pinheiro"]:
						var base: Vector3 = item[3].origin
						var xf0: Transform3D = item[3]
						var r: float = Veg_raio(item[0]) * xf0.basis.get_scale().x
						_por(base + Vector3(r + 0.9, 0.05, 0), base + Vector3(0, 0, 0))
						await _esperar(0.4)
						var chave := "%d_%d_%d" % [c.x, c.y, formas[fi]]
						var golpes := await _golpear(base + Vector3(0, 1.0, 0), 14, func() -> bool: return veg._quebradas.has(chave))
						_ok(veg._quebradas.has(chave), "picareta derruba árvore (%d golpes)" % golpes)
						var cs := corpo.get_child(fi) as CollisionShape3D
						await _esperar(0.3)
						_ok(cs != null and cs.disabled, "árvore derrubada perde a colisão")
						await _foto("arvore")
						return
		if achou:
			break
	print("AVISO nenhuma árvore ativa perto do teste (pulado)")

static func Veg_raio(e: String) -> float:
	return preload("res://scripts/yamato/vegetacao_yamato.gd").raio_tronco(e)

func _teste_bau() -> void:
	_ok(m._baus.size() > 0, "baús espalhados (%d)" % m._baus.size())
	if m._baus.is_empty():
		return
	# o teste do botão usa um baú no térreo (fora de prédio): a mecânica é a mesma
	var b: Bau = m._baus[0]
	for x: Bau in m._baus:
		if absf(x.global_position.y - m.island.height_at(x.global_position.x, x.global_position.z)) < 0.4:
			b = x
			break
	_por(b.global_position + b.global_basis.z * 1.5 + Vector3(0, 0.3, 0), b.global_position)
	var aberto_antes := b.aberto
	await _esperar(0.6)
	if m.touch.context_swap != "Abrir baú":
		print("DBG bau aberto_antes=%s aberto=%s estado=%s dist=%.2f ctx='%s' pos=%s bau=%s" % [aberto_antes, b.aberto, p.state, p.global_position.distance_to(b.global_position), m.touch.context_swap, p.global_position, b.global_position])
	_ok(m.touch.context_swap == "Abrir baú", "botão de contexto mostra 'Abrir baú'")
	var n_antes := m._all_pickups.size()
	p.swap_with_nearest()
	_ok(b.aberto, "baú abre pelo botão")
	_ok(m._all_pickups.size() >= n_antes + 3, "baú solta arma + munição + item")
	await _esperar(0.6)
	await _foto("bau")

	# nenhum baú flutuando: tem chão (terreno ou piso) logo abaixo de cada um
	# (só os de perto: a colisão das construções carrega por região, em volta da câmera)
	var soltos := 0
	var perto := 0
	var espaco := p.get_world_3d().direct_space_state
	for x: Bau in m._baus:
		# ao ar livre e perto (dentro de prédio o piso de cima carrega com a colisão interna)
		if x.global_position.distance_to(p.global_position) > 40.0 or x.global_position.y - m.island.height_at(x.global_position.x, x.global_position.z) > 2.0:
			continue
		perto += 1
		var ini := x.global_position + Vector3.UP * 0.3
		var q := PhysicsRayQueryParameters3D.create(ini, ini + Vector3.DOWN * 1.0, Actor.LAYER_WORLD)
		if espaco.intersect_ray(q).is_empty() and absf(x.global_position.y - m.island.height_at(x.global_position.x, x.global_position.z)) > 0.4:
			soltos += 1
			print("  baú sem chão em ", x.global_position)
	_ok(soltos == 0, "os %d baús ao ar livre perto do jogador têm chão embaixo" % perto)

func _chao(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -50, z), 1)
	var h := m.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if h else m.island.height_at(x, z)

func _teste_degrau() -> void:
	# acha um trecho plano (5 m) longe de prédios e põe uma caixa de 0,30 m na frente
	var base := Vector3.ZERO
	var achou := false
	for k in 60:
		var a := k * 0.7
		var c := p.global_position + Vector3(cos(a), 0, sin(a)) * (15.0 + k * 3.0)
		var ys := [_chao(c.x, c.z), _chao(c.x, c.z - 2.5), _chao(c.x, c.z - 5.0)]
		if absf(ys[0] - ys[1]) < 0.05 and absf(ys[0] - ys[2]) < 0.05:
			base = Vector3(c.x, ys[0], c.z)
			achou = true
			break
	if not achou:
		print("AVISO sem chão plano para o teste do degrau (pulado)")
		return
	var corpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(3, 0.3, 3)
	cs.shape = bx
	corpo.add_child(cs)
	m.add_child(corpo)
	corpo.global_position = base + Vector3(0, 0.15, -3.0)
	_por(base + Vector3(0, 0.05, 0), base + Vector3(0, 0, -10))
	await _esperar(0.5)
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 50:
		p.input.move = Vector2(0, 1)
		await get_tree().physics_frame
	p.input.move = Vector2.ZERO
	m.controller.process_mode = Node.PROCESS_MODE_INHERIT
	var rel := p.global_position - base
	print("  depois: rel=%s" % rel)
	_ok(rel.z < -1.6 and rel.y > 0.25, "sobe degrau de 0,30 m (altura final %.2f m)" % rel.y)
	corpo.queue_free()

func _teste_pausa() -> void:
	m.hud.toggle_pause()
	_ok(get_tree().paused, "ESC/voltar pausa o jogo")
	m.hud.toggle_pause()
	_ok(not get_tree().paused, "Continuar despausa")

func _teste_eliminado() -> void:
	p.take_damage(99999.0, null, false, "Tempestade", true)
	_ok(m.causa_morte == "Eliminado pela tempestade", "causa da morte: " + m.causa_morte)
	await _esperar(1.6)
	_ok(m.hud._elim_t >= 0.0, "tela VOCÊ FOI ELIMINADO aparece")
	await _foto("eliminado")
	await _esperar(2.2)
	_ok(m.hud._end_panel != null, "painel com posição aparece depois")
	await _foto("resultado")
