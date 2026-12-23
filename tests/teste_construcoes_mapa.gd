extends Node
## Teste de integração com a física da partida, inclusive no LOD de bots a 30 Hz.
const L := preload("res://scripts/yamato/yamato_layout.gd")
var partida: MatchController
var mapa: YamatoMap
var falhas := 0
var casos := []
var vias: Array
var _ja_isolado := {}
var _prox_bot := 0

func _ok(condicao: bool, msg: String) -> void:
	if not condicao:
		print("FALHA ", msg)
		falhas += 1

func _ready() -> void:
	Settings.map_id = "yamato"
	partida = load("res://scenes/match.tscn").instantiate()
	add_child(partida)
	mapa = partida.island
	# Suspende as decisões coletivas e a contagem da sala. Os Actors continuam
	# simulados pelo jogo, e cada cérebro recebe uma atualização por tick.
	partida.set_physics_process(false)
	partida.set_process(false)
	partida.zone.set_process(false)
	partida.controller.process_mode = Node.PROCESS_MODE_DISABLED
	for a in partida.actors:
		a.state = Actor.State.IN_SHIP
		a.collision_layer = 0
	partida.zone.radius = 3000
	vias = FileAccess.open(YamatoMap.DIR+"estradas.dat", FileAccess.READ).get_var().estradas
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	var tipos := {}
	for c in mapa._content.construcoes.locais:
		tipos[c.tipo] = true
		_validar(c)
	for nome in ["biblioteca","escola","castelo","hospital","hotel","delegacia","bombeiros","prefeitura","residencial","residencial_grande","arranha_ceu"]:
		_ok(tipos.has(nome), "ausente "+nome)
	# Percursos em rodadas de construções a mais de 130 m umas das outras: o isolamento
	# (90 m) e a escolha do bot não se misturam entre vizinhas de um mesmo complexo, e os
	# bots são reaproveitados de uma rodada para a outra.
	var restantes: Array = mapa._content.construcoes.locais.duplicate()
	# depuração: -- --tipo=escola testa só um tipo
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tipo="):
			restantes = restantes.filter(func(c): return c.tipo == arg.substr(7))
	var rodada_n := 0
	while not restantes.is_empty():
		var rodada: Array = []
		for c in restantes:
			if rodada.size() >= partida.brains.size():
				break
			var longe := true
			for outro in rodada:
				if outro.global_position.distance_to(c.global_position) < 130.0:
					longe = false
					break
			if longe:
				rodada.append(c)
		for c in rodada:
			restantes.erase(c)
		for caso in casos:
			caso.brain.actor.state = Actor.State.IN_SHIP
			caso.brain.actor.visible = false
			caso.brain.actor.collision_layer = 0
			caso.brain._think = 0
		casos.clear()
		partida.zone.radius = 3000
		rodada_n += 1
		print("RODADA %d: %d construções" % [rodada_n, rodada.size()])
		for c in rodada:
			# bots novos primeiro; um reaproveitado volta sem mochila e sem rota antiga
			var brain: BotBrain = partida.brains[_prox_bot % partida.brains.size()]
			_prox_bot += 1
			if _prox_bot > partida.brains.size():
				brain.actor.reiniciar_para_balao(brain.actor.inventory.melee.data)
				brain.target_pickup = null
				brain._rota = PackedVector3Array()
				brain._destino = Vector3.INF
				brain.mode = BotBrain.Mode.LOOT
			_preparar_bot(c, brain)
		await _percorrer(false)
		partida.zone.radius = 50.0
		await _percorrer(true)
	if "--todos" in OS.get_cmdline_user_args():
		await _todos_os_pontos()
	print("CONSTRUCOES_MAPA_FIM falhas=%d" % falhas)
	get_tree().quit(int(falhas > 0))

func _validar(c: Node3D) -> void:
	var r: Rect2 = c.registro.lote
	var nome: String = c.tipo
	_ok(mapa.region_name(c.global_position) == c.registro.nome, nome+" região")
	var espaco := mapa.get_world_3d().direct_space_state
	var corpo: StaticBody3D = c.get_node("Construcao/Fisica")
	var solo: StaticBody3D = mapa.get_node("Relevo")
	mapa._content.update_streaming(Vector3(0,500,0), true)
	_ok(not c.get_node("Construcao/Interior").is_visible_in_tree(), nome+" interior distante")
	if c.dados.has("meia_planta"):
		var distante := c.global_position+Vector3.BACK*300
		c.atualizar_visibilidade(distante,false,900.0)
		_ok(c.get_node("Construcao/Panorama").is_visible_in_tree() and not c.get_node("Construcao/Estrutura").visible,nome+" panorama")
	var maior := 0.0
	var raios := 0
	# casas da expansão ficam em lote com caimento sobre embasamento de 1,5 m (urbanas.gd)
	var embasada: bool = c.tipo.begins_with("casa")
	var prof := 1.7 if embasada else 1.0
	for x in 5:
		for z in 5:
			var p := r.position + r.size * Vector2(x,z) / 4.0
			var base := Vector3(p.x, c.global_position.y, p.y)
			var q := PhysicsRayQueryParameters3D.create(base+Vector3.UP, base-Vector3.UP*prof, 1, [corpo.get_rid()])
			var hit := espaco.intersect_ray(q)
			if not hit.is_empty() and hit.collider == solo:
				raios += 1
				maior = maxf(maior, absf(hit.position.y - base.y))
	_ok(raios == 25 and maior < (1.5 if embasada else 0.09), nome+" apoio no relevo (folga %.2f m)" % maior)
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(r.size.x, 20, r.size.y)
	var teste := PhysicsShapeQueryParameters3D.new()
	teste.shape = caixa
	teste.collision_mask = 1
	teste.exclude = [solo.get_rid(), corpo.get_rid()]
	teste.transform.origin = Vector3(r.get_center().x, c.global_position.y+9.9, r.get_center().y)
	_ok(espaco.intersect_shape(teste,1).is_empty(), nome+" interseção física")
	_ok(not _estrada(r), nome+" sobre estrada ou calçada")
	for outro in mapa._content.construcoes.locais:
		_ok(c == outro or not r.intersects(outro.registro.lote), nome+" lotes sobrepostos")
	for arr: PackedFloat32Array in mapa._content.vegetacao._dados.values():
		for i in range(0,arr.size(),6):
			_ok(not r.grow(4).has_point(Vector2(arr[i], arr[i+2])), nome+" vegetação")
	if c.dados.has("meia_planta"):
		# O grafo precisa ligar as duas entradas a cada destino no piso certo,
		# incluindo o telhado após o trecho fechado da torre.
		for p: Vector3 in c.loot:
			for lado: float in [-1,1]:
				var caminho: PackedVector3Array = c.rotas.caminho(Vector3(0,0,9.5*lado),p,true)
				_ok(not caminho.is_empty() and caminho[-1].is_equal_approx(p),nome+" rota de loot "+str(p))
				for e in c.dados.escadas:
					if e.fim.y <= p.y:
						_ok(caminho.has(e.a) and caminho.has(e.fim),nome+" rota sem lance "+str(e.a))
	var itens := 0
	var baus := 0
	for ponto: Vector3 in c.loot:
		var p := c.to_global(ponto)
		var hit := espaco.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.2,p-Vector3.UP*0.1,1))
		_ok(not hit.is_empty() and hit.collider == corpo, nome+" colisão distante "+str(p))
		var quant := partida.pickups_near(p,0.06).size()
		var bau := int(partida.bau_perto(p,0.06) != null)
		_ok(quant+bau == 1, nome+" spawn "+str(p))
		itens += quant
		baus += bau
	mapa._content.update_streaming(c.global_position, false)
	_ok(c.get_node("Construcao/Interior").is_visible_in_tree(), nome+" interior próximo")
	if c.dados.has("meia_planta"):
		_ok(not c.get_node("Construcao/Panorama").visible and c.get_node("Construcao/Estrutura").visible,nome+" estrutura próxima")
	print("%s pos=%s raios=%d folga_max=%.4f pickups=%d baus=%d" % [nome,c.global_position,raios,maior,itens,baus])

func _estrada(r: Rect2) -> bool:
	# As avenidas internas, incluindo calçadas, são malhas sem colisão.
	var k := L.poi_position("kyoto")
	for d in [-110,0,110]:
		if r.intersects(Rect2(k+Vector2(-230,d-9),Vector2(460,18))) or r.intersects(Rect2(k+Vector2(d-9,-200),Vector2(18,400))):
			return true
	for via in vias:
		var area := r.grow(via.width * 0.5)
		var pts: PackedVector3Array = via.pts
		for i in range(1,pts.size()):
			var a := Vector2(pts[i-1].x, pts[i-1].z)
			var b := Vector2(pts[i].x, pts[i].z)
			if area.intersects(Rect2(a,b-a).abs().grow(0.01)):
				return true
	return false

func _preparar_bot(c: Node3D, brain: BotBrain) -> void:
	var bot := brain.actor
	bot.state = Actor.State.GROUND
	bot.collision_layer = Actor.LAYER_ACTORS
	bot.visible = true
	var alvo: LootPickup
	var segundo: Vector3 = c.dados.andares[1]
	var pular := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ponto="):
			pular = int(arg.substr(8))
	for ponto: Vector3 in c.loot:
		if not is_equal_approx(ponto.y, segundo.y):
			continue
		if pular > 0:
			pular -= 1
			continue
		var itens := partida.pickups_near(c.to_global(ponto),0.06)
		if not itens.is_empty():
			alvo = itens[0]
			break
	# Se o sorteio só gerou baús neste andar, usar um dos itens do próprio baú.
	if alvo == null:
		for ponto: Vector3 in c.loot:
			if is_equal_approx(ponto.y, segundo.y):
				bot.global_position = c.to_global(ponto)
				if partida.abrir_bau_perto(bot):
					alvo = partida._all_pickups[-3]
					break
	# Já recolhido no isolamento de uma vizinha (rodada anterior): repor um item no ponto
	# real do 2º andar. O sorteio de cada ponto já foi conferido em _validar.
	if alvo == null and _ja_isolado.has(c):
		for ponto: Vector3 in c.loot:
			if is_equal_approx(ponto.y, segundo.y) and partida.bau_perto(c.to_global(ponto), 0.06) == null:
				partida._spawn_item(LootPickup.Kind.BANDAGE, 1, c.to_global(ponto))
				alvo = partida._all_pickups[-1]
				break
	_ok(alvo != null, c.tipo+" sem loot no segundo andar")
	if alvo == null:
		return
	# Isolar a escolha sem injetar uma rota ou um alvo no BotBrain.
	for item in partida._all_pickups:
		if is_instance_valid(item) and item != alvo and item.global_position.distance_to(c.global_position) < 90.0:
			partida.take_pickup(item, null)
	for outro in mapa._content.construcoes.locais:
		if outro.global_position.distance_to(c.global_position) < 90.0:
			_ja_isolado[outro] = true
	_posicionar(c, brain, alvo, Vector3(0,0.08,16 if c.tipo == "castelo" else 9.5))

func _posicionar(c: Node3D, brain: BotBrain, alvo: LootPickup, inicio: Vector3) -> void:
	var bot := brain.actor
	bot.state = Actor.State.GROUND
	bot.collision_layer = Actor.LAYER_ACTORS
	bot.visible = true
	bot.global_position = c.to_global(inicio)
	bot.velocity = Vector3.ZERO
	bot.reset_physics_interpolation()
	casos.append({"c":c, "brain":brain, "alvo":alvo, "p":alvo.global_position})

## Ensaio opcional, após verificar o sorteio real. Cada percurso começa
## atrás ou ao lado do edifício, com um único consumível no ponto ensaiado.
func _todos_os_pontos() -> void:
	var quantidade := 0
	for c in mapa._content.construcoes.locais:
		quantidade = maxi(quantidade, c.loot.size())
	for j in quantidade:
		for caso in casos:
			caso.brain.actor.state = Actor.State.IN_SHIP
			caso.brain.actor.visible = false
		casos.clear()
		partida.zone.radius = 3000
		print("PONTO ",j)
		for c in mapa._content.construcoes.locais:
			if j >= c.loot.size():
				continue
			partida._spawn_item(LootPickup.Kind.BANDAGE, 1, c.to_global(c.loot[j]))
			var inicio: Vector3 = [Vector3(-19,0.08,0),Vector3(0,0.08,-17),Vector3(19,0.08,0)][j%3]
			# Cada rodada reutiliza até onze bots. Forçar apenas a próxima
			# decisão do cérebro, pois a rodada anterior terminou em fuga.
			var brain: BotBrain = partida.brains[casos.size()]
			brain._think = 0
			_posicionar(c, brain, partida._all_pickups[-1], inicio)
		await _percorrer(false)
		partida.zone.radius = 50
		await _percorrer(true)

func _percorrer(saida: bool) -> void:
	var fila := casos.duplicate()
	var hz := Engine.physics_ticks_per_second
	var etapa := "saída" if saida else "coleta"
	for caso in fila:
		caso.brain.actor.set_physics_process(true)
	# Só o ensaio opcional de telhado percorre nove lances completos.
	var limite := 40
	for caso in fila:
		if caso.c.tipo=="arranha_ceu" and caso.c.to_local(caso.p).y > 30.0:
			limite = 100
	for i in limite*hz:
		for caso in fila.duplicate():
			var brain: BotBrain = caso.brain
			var bot := brain.actor
			var c: Node3D = caso.c
			var p := c.to_local(bot.global_position)
			if "--trace" in OS.get_cmdline_user_args() and i % 60 == 0:
				print(c.tipo, " t=", i/60, " modo=", brain.mode, " pos=",p," passo=",brain._passo, " alvo=",c.to_local(brain.target_pos))
			var chegou: bool = not is_instance_valid(caso.alvo) or caso.alvo.taken
			if saida:
				var dist := absf(p.z) if c.dados.has("meia_planta") else p.z
				chegou = brain.mode == BotBrain.Mode.ZONE and dist > (15.5 if c.tipo == "castelo" else 9.0) and absf(p.y)<0.3
			if chegou:
				if not saida:
					_ok(bot.global_position.distance_to(caso.p)<1.9 and absf(bot.global_position.y-caso.p.y)<0.25, c.tipo+" coleta fora do piso")
				print("%s %s %.2f s local=%s" % [c.tipo,etapa,float(i)/hz,p])
				bot.set_physics_process(false)
				fila.erase(caso)
			else:
				brain.update(1.0/hz)
		if fila.is_empty():
			return
		await get_tree().physics_frame
	for caso in fila:
		_ok(false, "%s %s >%ds local=%s alvo=%s passo=%d" % [caso.c.tipo,etapa,limite,caso.c.to_local(caso.brain.actor.global_position),caso.c.to_local(caso.p),caso.brain._passo])
