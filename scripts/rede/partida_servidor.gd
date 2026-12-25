class_name PartidaServidor
extends MatchController
## A partida que vale: roda no servidor dedicado, sem câmera, HUD nem som. Usa as mesmas
## regras da partida solo (MatchController); aqui entram as pessoas pela rede, a compensação
## de atraso e o que cada uma recebe.

const FILA_IDEAL := 2            # comandos guardados para absorver a variação da rede
const FILA_MAX := 20
const ESPERA_CARREGAR := 45.0
const HISTORICO := 30            # passos guardados para a compensação de atraso (0,5 s)

## Uma pessoa conectada (ou que caiu e ainda pode voltar).
class Pessoa:
	var peer := 0                # 0 = caiu
	var ficha := ""              # segredo dela, para voltar ao mesmo lugar
	var id := 0
	var ator: Actor
	var pronto := false
	var fila: Array = []         # [seq, visto, bytes]
	var seq := -1                # último comando simulado
	var seq_fila := -1
	var credito := 0.0
	var seco := 0                # passos sem comando
	var caiu_em := 0.0
	var inv := true              # inventário mudou
	var inv_t := 0.0
	var tiros := 0
	var foto_n := 0
	var trocas := 0.0            # cota de ações
	var assiste: Actor           # eliminada: quem ela acompanha

var rede: ServidorRede
var cfg: ConfigServidor
var pessoas: Array[Pessoa] = []
var por_peer := {}
var _pacote_fim := PackedByteArray()
var _slides_bot := 4
var _por_ator := {}              # Actor -> Pessoa
var passo := 0                   # relógio da partida (60 por segundo)
var semente := 0
var _hist: Array = []            # anel de PackedVector3Array, uma posição por participante
var _alturas: Array = []         # idem, altura da cápsula (agachado, deitado)
var _tiro: Dictionary = {}
var _itens := {}                 # número -> LootPickup
var _prox_item := 0
var _itens_do_mapa := 0          # os primeiros são iguais em todos os aparelhos (mesma semente)
var _iniciado := false
var _zona_t := 0.0
var _fim_t := -1.0
var _relogio_ms := 0.0
var pior_ms := 0.0
var media_ms := 0.0
var partes := [0.0, 0.0, 0.0]    # ms: pessoas, bots e regras, fotos
var _escritos: Array[PackedByteArray] = []   # cada participante é escrito uma vez por passo...
var _ja_escritos := PackedByteArray()        # ...e o mesmo pedaço serve para todos

func _init() -> void:
	servidor = true

var _mudancas: Array = []        # o cenário que já mudou, na ordem (para quem chegar depois)
func _cenario_mudou(m: Array) -> void:
	if not _iniciado:
		return
	if m[0] != "g":
		_mudancas.append(m.slice(0, 3) if m[0] == "v" else m)
	_para_todos(Protocolo.dic(Protocolo.Msg.CENARIO, {"m": m}))

func _semear() -> void:
	CenarioRede.avisar = _cenario_mudou
	semente = cfg.semente if cfg.semente != 0 else randi() | 1
	_rng.seed = semente

func _total() -> int:
	return cfg.participantes

func _build_ui() -> void:
	# câmera de mentira, longe de tudo: os efeitos por distância se desligam sozinhos
	rig = CameraRig.new()
	add_child(rig)
	rig.setup(camera_cfg)
	rig.set_process(false)
	rig.set_physics_process(false)
	rig.global_position = Vector3(0, -9000, 0)
	rig.camera.global_position = Vector3(0, -9000, 0)
	marcacoes = Marcacoes.new()
	add_child(marcacoes)
	marcacoes.setup(self)
	marcacoes.mudou.connect(func(d: Actor) -> void: _para_equipe(d.team, Protocolo.dic(Protocolo.Msg.MARCA_VISTA, marcacoes.pacote(d))))

func _spawn_actors(seed_value: int) -> void:
	_itens_do_mapa = _prox_item
	var nomes := BOT_NAMES.duplicate()
	for i in range(nomes.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var x: String = nomes[i]
		nomes[i] = nomes[j]
		nomes[j] = x
	for i in cfg.participantes:
		var a := _make_actor(nomes[i % nomes.size()], false, BOT_COLORS[i % BOT_COLORS.size()])
		var b := BotBrain.new()
		b.setup(a, self, seed_value + i * 31)
		brains.append(b)
		a._fase = i
	alive_count = actors.size()
	_ja_escritos.resize(actors.size())
	for i in actors.size():
		var e := PackedByteArray()
		e.resize(Protocolo.TAM_ATOR)
		_escritos.append(e)
	_espera.resize(brains.size())
	for i in HISTORICO:
		var h := PackedVector3Array()
		h.resize(actors.size())
		_hist.append(h)
		var c := PackedFloat32Array()
		c.resize(actors.size())
		_alturas.append(c)

func _make_actor(n: String, eh: bool, cor: Color) -> Actor:
	var a := super(n, eh, cor)
	a.dealt_damage.connect(_ao_dar_dano.bind(a))
	a.damaged.connect(_ao_levar_dano.bind(a))
	a.inventory_changed.connect(func() -> void:
		var p := _pessoa_de(a)
		if p:
			p.inv = true)
	return a

func _comecar() -> void:
	rules.waiting_time = 1.0e9       # a sala só conta quando alguém chega
	_abrir_sala()
	_iniciado = true

# ---------------------------------------------------------------- pessoas
func _pessoa_de(a: Actor) -> Pessoa:
	return _por_ator.get(a)

func conectadas() -> int:
	return por_peer.size()

## Alguém pediu para entrar: volta ao lugar dela, ou ocupa o de um bot enquanto há sala.
func entrar(peer: int, d: Dictionary) -> String:
	var ficha := str(d.get("ficha", "")).left(64)
	for p in pessoas:
		if ficha.length() >= 16 and p.ficha == ficha:
			if p.peer != 0:
				por_peer.erase(p.peer)
				rede.derrubar(p.peer, "entrou em outro aparelho")
			p.peer = peer
			p.pronto = false
			p.fila.clear()
			p.seq = -1
			p.seq_fila = -1
			por_peer[peer] = p
			_enviar_inicio(p)
			return ""
	if not aquecendo:
		return "A partida já começou."
	if pessoas.size() >= cfg.max_pessoas:
		return "Servidor cheio."
	var livre := -1
	for i in actors.size():
		if not actors[i].humano:
			livre = i
			break
	if livre < 0:
		return "Servidor cheio."
	var p := Pessoa.new()
	p.peer = peer
	p.ficha = ficha
	p.id = livre
	p.ator = actors[livre]
	pessoas.append(p)
	_por_ator[p.ator] = p
	por_peer[peer] = p
	var a := p.ator
	a.display_name = _nome_limpo(str(d.get("nome", "")), livre)
	var quem := str(d.get("personagem", ""))
	a.personagem = quem if quem in ["ghost", "feminina", "benny", "aurora"] else "ghost"
	a.humano = true
	_slides_bot = a.max_slides
	a.max_slides = 6
	a.set_physics_process(false)     # anda quando os comandos chegam
	a.input = ActorInput.new()
	a.velocity = Vector3.ZERO
	a._lod = 1
	a._leve = false
	a.state = Actor.State.GROUND
	a.visible = true
	a.collision_layer = Actor.LAYER_ACTORS
	a.global_position = sala.ponto(livre % NA_SALA)
	if pessoas.size() == 1:
		espera_restante = cfg.espera
	_enviar_inicio(p)
	_para_todos(Protocolo.dic(Protocolo.Msg.PARTICIPANTE, {"id": livre, "p": _ficha_ator(a)}), p)
	return ""

static func _nome_limpo(n: String, id: int) -> String:
	var s := ""
	for c in n.strip_edges().left(16):
		if c.unicode_at(0) >= 32 and not c in ["[", "]", "<", ">"]:
			s += c
	return s if s.strip_edges() != "" else "Jogador %d" % (id + 1)

func _ficha_ator(a: Actor) -> Array:
	return [a.display_name, a.personagem, a.hoodie_color, a.team, a.humano, a.alive, a.kills, a.place]

func _enviar_inicio(p: Pessoa) -> void:
	var lista := []
	for a in actors:
		lista.append(_ficha_ator(a))
	rede.enviar(p.peer, Protocolo.dic(Protocolo.Msg.INICIO, {"semente": semente, "eu": p.id, "atores": lista, "modo": cfg.modo, "fotos": cfg.fotos_por_segundo}))

## Saiu ou caiu. Na sala o lugar volta a ser de um bot; na partida fica guardado um tempo.
func saiu(peer: int) -> void:
	var p: Pessoa = por_peer.get(peer)
	if p == null:
		return
	por_peer.erase(peer)
	p.peer = 0
	p.pronto = false
	p.caiu_em = passo / 60.0
	p.fila.clear()
	if aquecendo:
		p.ator.display_name = "Bot %d" % (p.id + 1)
		_devolver_ao_bot(p)
		if pessoas.is_empty():
			espera_restante = 1.0e9

## O lugar de quem saiu volta a ser jogado por um bot.
func _devolver_ao_bot(p: Pessoa) -> void:
	pessoas.erase(p)
	_por_ator.erase(p.ator)
	var a := p.ator
	a.humano = false
	a.max_slides = _slides_bot
	a.input = ActorInput.new()
	if not aquecendo:
		var b := BotBrain.new()
		b.setup(a, self, _rng.randi())
		b.mode = BotBrain.Mode.SHIP if a.state == Actor.State.IN_SHIP else (BotBrain.Mode.ROAM if a.state == Actor.State.GROUND else BotBrain.Mode.SKY)
		brains[p.id] = b
	if a.alive:
		a.set_physics_process(true)
	_para_todos(Protocolo.dic(Protocolo.Msg.PARTICIPANTE, {"id": p.id, "p": _ficha_ator(a)}))

## Quem caiu e não voltou no prazo perde o lugar, mesmo com outras pessoas jogando.
func _vencer_reservas() -> void:
	for p: Pessoa in pessoas.duplicate():
		if p.peer == 0 and passo / 60.0 - p.caiu_em > cfg.tempo_reconexao:
			_devolver_ao_bot(p)
			print("VAGA de %s voltou para um bot (vivo=%s)" % [p.ator.display_name, p.ator.alive])

func receber(peer: int, b: PackedByteArray) -> void:
	var p: Pessoa = por_peer.get(peer)
	if p == null or b.is_empty():
		return
	match b[0]:
		Protocolo.Msg.PRONTO:
			if not p.pronto:
				p.pronto = true
				p.inv = true
				_enviar_estado(p)
				if not _pacote_fim.is_empty():
					rede.enviar(peer, _pacote_fim)     # voltou quando já tinha acabado
		Protocolo.Msg.ENTRADA:
			_guardar_entradas(p, b)
		Protocolo.Msg.ACAO:
			if b.size() == 4 and p.trocas < 20.0:
				p.trocas += 1.0
				_acao(p, b[1], b.decode_s8(2), b.decode_s8(3))
		Protocolo.Msg.MARCA:
			if p.trocas < 20.0:
				p.trocas += 1.0
				marcacoes.receber(p.ator, Protocolo.ler_dic(b))

func _guardar_entradas(p: Pessoa, b: PackedByteArray) -> void:
	# [msg][seq do último u32][passo que a pessoa via u32][n u8][n comandos, do mais antigo ao mais novo]
	if b.size() < 10:
		return
	var n := b[9]
	if n < 1 or n > 16 or b.size() != 10 + n * Protocolo.TAM_ENTRADA:
		return
	var ultimo := b.decode_u32(1)
	var visto := b.decode_u32(5)
	if p.seq_fila >= 0 and ultimo > p.seq_fila + 600:
		if p.seco < Protocolo.HZ:
			return                   # salto impossível
		# a internet dela ficou muda por um bom tempo: recomeça a contagem daqui
		p.fila.clear()
		p.seq_fila = ultimo - n
	for k in n:
		var s := ultimo - (n - 1 - k)
		if s <= p.seq_fila:
			continue
		p.fila.append([s, visto, b.slice(10 + k * Protocolo.TAM_ENTRADA, 10 + (k + 1) * Protocolo.TAM_ENTRADA)])
		p.seq_fila = s
	while p.fila.size() > FILA_MAX:
		p.fila.pop_front()           # atrasou demais: descarta o antigo, nunca acelera

func _acao(p: Pessoa, qual: int, x: int, y: int) -> void:
	var a := p.ator
	if not a.alive:
		if qual == Protocolo.Acao.ASSISTIR and x >= 0 and x < actors.size() and _pode_assistir(a, actors[x]):
			p.assiste = actors[x]
		return
	match qual:
		Protocolo.Acao.SALTAR:
			eject(a)
		Protocolo.Acao.INTERAGIR:
			a.swap_with_nearest()
		Protocolo.Acao.TROCAR_CASAS:
			if x >= 0 and x < 5 and y >= 0 and y < 5:
				a.trocar_casas(x, y)
		Protocolo.Acao.DESCARTAR_CASA:
			if x >= 0 and x < 5:
				a.descartar_casa(x)
		Protocolo.Acao.DESCARTAR_MUNICAO:
			a.descartar_municao(x)

# ---------------------------------------------------------------- simulação
func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	passo += 1
	for p in pessoas:
		p.trocas = maxf(p.trocas - delta * 8.0, 0.0)
		_andar(p, delta)
		if p.ator.alive and p.ator.state == Actor.State.GROUND:
			grade.mover(p.ator)      # é por aqui que os bots enxergam as pessoas
	if passo % Protocolo.HZ == 0 and not aquecendo:
		_vencer_reservas()
	var t1 := Time.get_ticks_usec()
	super(delta)
	var t2 := Time.get_ticks_usec()
	var h: PackedVector3Array = _hist[passo % HISTORICO]
	var c: PackedFloat32Array = _alturas[passo % HISTORICO]
	for i in actors.size():
		h[i] = actors[i].global_position
		c[i] = actors[i]._capsule.height
	_hist[passo % HISTORICO] = h
	_alturas[passo % HISTORICO] = c
	@warning_ignore("integer_division")
	var ciclo := Protocolo.HZ / cfg.fotos_por_segundo
	_ja_escritos.fill(0)
	for i in pessoas.size():
		# cada pessoa num passo diferente: o trabalho não cai todo no mesmo instante
		if pessoas[i].pronto and (passo + i) % ciclo == 0:
			_foto(pessoas[i])
	var t3 := Time.get_ticks_usec()
	_colisao_perto()
	partes[0] = lerpf(partes[0], (t1 - t0) / 1000.0, 0.02)
	partes[1] = lerpf(partes[1], (t2 - t1) / 1000.0, 0.02)
	partes[2] = lerpf(partes[2], (t3 - t2) / 1000.0, 0.02)
	_mexer_veiculos(delta)
	_relogio_ms = (Time.get_ticks_usec() - t0) / 1000.0
	media_ms = lerpf(media_ms, _relogio_ms, 0.02)
	pior_ms = maxf(pior_ms, _relogio_ms)

## Um passo da pessoa por comando recebido. O crédito enche no ritmo do relógio: mandar
## comandos mais depressa não faz ninguém andar mais depressa.
func _andar(p: Pessoa, delta: float) -> void:
	p.credito = minf(p.credito + 1.0, 10.0)
	var a := p.ator
	var n := 1
	if p.fila.size() > FILA_IDEAL + 3:
		n = 2                        # recupera o atraso aos poucos
	while n > 0 and p.credito >= 1.0 and not p.fila.is_empty():
		var e: Array = p.fila.pop_front()
		n -= 1
		p.credito -= 1.0
		p.seco = 0
		p.seq = e[0]
		if a.alive:
			Protocolo.ler_entrada(e[2], 0, a)
			if congelado:
				a.travar_comandos()
			a.atraso_mira = clampi(passo - int(e[1]), 0, mini(cfg.compensacao_ms * Protocolo.HZ / 1000, HISTORICO - 2))
			a._physics_process(delta)
	if n > 0 and p.fila.is_empty() and p.seco >= 0:
		p.seco += 1
		if p.seco > 12 and a.alive and a.state != Actor.State.IN_SHIP:
			# sem notícias dela: o corpo continua no mundo (cai, pousa, para), sem atirar
			a.input.clear_pulses()
			a.input.move = Vector2.ZERO
			a.input.fire = false
			a.input.aim = false
			a._physics_process(delta)

## Quem está andando (ou mudou há pouco) vai nas fotos; estacionado não gasta rede.
func _mexer_veiculos(delta: float) -> void:
	for n in veiculos.size():
		var v: Veiculo = veiculos[n]
		if v.motorista != null or absf(v.velocidade) > 0.05 or v.vida != v.get_meta("vida", Veiculo.CONFIG.vida) or v.velocity.length_squared() > 0.04:
			v.set_meta("vida", v.vida)
			v.parado_rede = 0.0
		else:
			var antes := v.parado_rede
			v.parado_rede += delta
			if antes <= 1.5 and v.parado_rede > 1.5 or antes <= 0.0:
				# parou, explodiu ou ficou vazio: a posição final chega a todos, sem falta
				var b := PackedByteArray([Protocolo.Msg.VEICULOS, 0, 0, 0, 0])
				b.encode_u32(1, passo)
				b.resize(5 + Protocolo.TAM_VEICULO)
				Protocolo.escrever_veiculo(b, 5, n, v, 255)
				_para_todos(b)

func distancia_publico(p: Vector3) -> float:
	var m := 1.0e9
	for q in pessoas:
		if q.ator.alive or q.peer != 0:
			m = minf(m, q.ator.global_position.distance_to(p))
	return m

## Onde alguém bate numa bala, com cada alvo na posição que tinha `atras` passos antes.
func raio_compensado(quem: Actor, de: Vector3, ate: Vector3, atras: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(de, ate, Actor.LAYER_WORLD | Actor.LAYER_VIDRO, [quem.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var dir := ate - de
	var melhor := de.distance_to(hit.position) / maxf(dir.length(), 0.001) if hit else 1.0
	var k := posmod(passo - 1 - atras, HISTORICO)
	var h: PackedVector3Array = _hist[k]
	var c: PackedFloat32Array = _alturas[k]
	var alvo: Actor = null
	for i in actors.size():
		var a := actors[i]
		if a == quem or not a.alive or a.collision_layer == 0 or a.team == quem.team and a != quem:
			continue
		var pos := h[i] if atras > 0 and passo > HISTORICO else a.global_position
		var t := _raio_capsula(de - pos, dir, a._capsule.radius, c[i] if atras > 0 and passo > HISTORICO else a._capsule.height)
		if t >= 0.0 and t < melhor:
			melhor = t
			alvo = a
			# o ponto volta para o presente: a conta de cabeça/corpo usa a posição atual
			hit = {"position": de + dir * t - pos + a.global_position, "normal": -dir.normalized(), "collider": a, "shape": 0}
	return hit

## Entrada do segmento num cilindro em pé de altura h com os pés na origem (0..1, ou -1).
static func _raio_capsula(o: Vector3, d: Vector3, r: float, h: float) -> float:
	var a := d.x * d.x + d.z * d.z
	var b := o.x * d.x + o.z * d.z
	var c := o.x * o.x + o.z * o.z - r * r
	if a > 0.000001:
		var s := b * b - a * c
		if s < 0.0:
			return -1.0
		var t := (-b - sqrt(s)) / a
		if c <= 0.0:
			t = 0.0
		if t >= 0.0 and t <= 1.0:
			var y := o.y + d.y * t
			if y >= 0.0 and y <= h:
				return t
	elif c > 0.0:
		return -1.0
	# de cima ou de baixo
	if absf(d.y) < 0.000001:
		return -1.0
	var t2 := ((h if d.y < 0.0 else 0.0) - o.y) / d.y
	if t2 < 0.0 or t2 > 1.0:
		return -1.0
	var x := o.x + d.x * t2
	var z := o.z + d.z * t2
	return t2 if x * x + z * z <= r * r else -1.0

## Pisos e telhados detalhados: carrega em volta das pessoas (as paredes existem sempre).
var _col_t := 0
func _colisao_perto() -> void:
	_col_t += 1
	if _col_t % 30 == 0 and island is YamatoMap:
		var pts := PackedVector2Array()
		for p in pessoas:
			if p.ator.alive and p.ator.state != Actor.State.IN_SHIP:
				pts.append(Vector2(p.ator.global_position.x, p.ator.global_position.z))
		island._content.construcoes.colisao_em_volta(pts, 110.0)
		island._content.vegetacao.ativar_em_volta(pts, 45.0)

func _process(delta: float) -> void:
	if not _iniciado:
		return
	if sala == null:
		match_time += delta
	if island is YamatoMap:
		island._content.construcoes._poll_colisao()
	if is_instance_valid(ship):
		for a in actors:
			if a.state == Actor.State.IN_SHIP:
				a.global_position = ship.global_position
	_crown_timer -= delta
	if _crown_timer <= 0.0:
		_crown_timer = 1.0
		_bots_abrem_baus()
		_all_pickups = _all_pickups.filter(func(x: Variant) -> bool: return is_instance_valid(x) and not x.taken)
	_zona_t -= delta
	if _zona_t <= 0.0 and sala == null:
		_zona_t = 2.0
		_para_todos(_pacote_zona())
	for p in pessoas:
		p.inv_t -= delta
		if p.inv and p.pronto and p.inv_t <= 0.0:
			p.inv = false
			p.inv_t = 0.1
			_enviar_inventario(p)
	if _fim_t >= 0.0:
		_fim_t += delta

# ---------------------------------------------------------------- sala e nave
func _abrir_sala() -> void:
	aquecendo = true
	espera_restante = rules.waiting_time
	sala = SalaEspera.new()
	add_child(sala)
	sala.montar(Vector3(0, island.height_at(0, 0) + 260.0, 0))
	for i in mini(actors.size(), NA_SALA):
		var a := actors[i]
		a.state = Actor.State.GROUND
		a.visible = true
		a.collision_layer = Actor.LAYER_ACTORS
		a.global_position = sala.ponto(i)
		a.yaw = _rng.randf() * TAU
	var treino := [weapons[0], weapons[4], weapons[1]]
	for k in treino.size():
		var pos: Vector3 = sala.centro + Vector3(-4.0 + k * 4.0, 0.0, -9.0)
		_sala_pickups.append(spawn_weapon_pickup(treino[k], pos))
		_sala_pickups.append(_spawn_item(LootPickup.Kind.AMMO, 200, pos + Vector3(0, 0, 1.4), treino[k].ammo_type))

func _tick_sala(delta: float) -> void:
	if pessoas.is_empty():
		espera_restante = 1.0e9
	espera_restante -= delta
	for a in actors:
		if not a.humano and a.state == Actor.State.GROUND:
			sala.vagar(a, delta)
	if passo % 60 == 0:
		_para_todos(Protocolo.dic(Protocolo.Msg.NAVE, {"espera": espera_restante}))
	if espera_restante <= 0.0:
		# quem ainda está carregando o mapa segura a largada, até um limite
		var carregando := pessoas.any(func(p: Pessoa) -> bool: return p.peer != 0 and not p.pronto)
		if not carregando or espera_restante < -ESPERA_CARREGAR:
			_fechar_sala()

func _fechar_sala() -> void:
	aquecendo = false
	for p in _sala_pickups:
		if is_instance_valid(p) and not p.taken:
			take_pickup(p, null)
	_sala_pickups.clear()
	for a in actors:
		a.reiniciar_para_balao(melee)
	sala.queue_free()
	sala = null
	_start_ship()

func _start_ship() -> void:
	if stress:
		_start_stress()
		return
	var a := _rng.randf() * TAU
	var dir := Vector3(cos(a), 0, sin(a))
	var meia := rules.map_size * 0.5
	var lado := Vector3(-dir.z, 0, dir.x) * _rng.randf_range(-0.2, 0.2) * meia
	ship = DropShip.new()
	add_child(ship)
	ship.setup(-dir * meia * 0.95 + lado + Vector3.UP * rules.ship_height, dir * meia * 0.95 + lado + Vector3.UP * rules.ship_height, rules.ship_speed)
	ship.finished.connect(_on_ship_finished)
	_para_todos(_pacote_nave())

## Teste (--stress): todos no chão, armados e perto uns dos outros.
func _start_stress() -> void:
	for a in actors:
		a.global_position = island.random_land_point(_rng, 45.0) + Vector3.UP
		a._peak_y = a.global_position.y
		a.velocity = Vector3.ZERO
		a.state = Actor.State.GROUND
		a.visible = true
		a.collision_layer = Actor.LAYER_ACTORS
		var w := weapons[_rng.randi() % weapons.size()]
		a.inventory.slots[0] = WeaponInstance.new(w)
		a.inventory.ammo[w.ammo_type] = 300
		a.inventory.current = 0
		a._on_weapon_changed()
	for b in brains:
		b.mode = BotBrain.Mode.ROAM
	_para_todos(_pacote_nave())
	zone.start(20.0)

func _pacote_nave() -> PackedByteArray:
	var d := {"espera": espera_restante if aquecendo else -1.0}
	if is_instance_valid(ship):
		d.merge({"de": ship.start_point, "para": ship.end_point, "vel": ship.speed, "prog": ship.progress})
	return Protocolo.dic(Protocolo.Msg.NAVE, d)

func _pacote_zona() -> PackedByteArray:
	var z := zone
	return Protocolo.dic(Protocolo.Msg.ZONA, {"z": [z.phase, z.phase_index, z.time_left, z._phase_total, z.center, z.radius, z.next_center, z.next_radius, z._from_center, z._from_radius], "t": match_time})

func eject(a: Actor) -> void:
	if a.state != Actor.State.IN_SHIP or aquecendo:
		return
	a.global_position = (ship.drop_position() if is_instance_valid(ship) else Vector3(0, rules.ship_height, 0)) + Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3))
	a.state = Actor.State.SKYDIVE
	a.visible = true
	a.collision_layer = Actor.LAYER_ACTORS
	if is_instance_valid(ship):
		a.velocity = (ship.end_point - ship.start_point).normalized() * 6.0

# ---------------------------------------------------------------- o que vai para cada um
func _para_todos(b: PackedByteArray, menos: Pessoa = null) -> void:
	for p in pessoas:
		if p.pronto and p != menos:
			rede.enviar(p.peer, b)

func _para_equipe(time: int, b: PackedByteArray) -> void:
	for p in pessoas:
		if p.pronto and p.ator.team == time:
			rede.enviar(p.peer, b)

func _perto(pos: Vector3, raio: float, b: PackedByteArray, canal: int, menos: Actor = null) -> void:
	for p in pessoas:
		if p.pronto and p.ator != menos and _olhos(p).distance_squared_to(pos) < raio * raio:
			rede.enviar(p.peer, b, canal)

## De onde a pessoa vê a partida (eliminada: do lugar de quem ela assiste).
func _olhos(p: Pessoa) -> Vector3:
	if not p.ator.alive and p.assiste != null:
		return p.assiste.global_position
	return p.ator.global_position

## Eliminado no 4x4 só vê pelos olhos do próprio time, enquanto houver alguém dele vivo.
func _pode_assistir(a: Actor, alvo: Actor) -> bool:
	if alvo == a or not alvo.alive:
		return false
	return not equipes or alvo.team == a.team or not actors.any(func(o: Actor) -> bool: return o.alive and o.team == a.team)

func _enviar_estado(p: Pessoa) -> void:
	var fora := PackedInt32Array()
	for i in _itens_do_mapa:
		if not _itens.has(i):
			fora.append(i)
	var novos := []
	for n: int in _itens:
		if n >= _itens_do_mapa:
			novos.append(_descrever(n, _itens[n]))
	var abertos := PackedInt32Array()
	for i in _baus.size():
		if _baus[i].aberto:
			abertos.append(i)
	var gente := []
	for a in actors:
		gente.append(_ficha_ator(a))
	rede.enviar(p.peer, Protocolo.dic(Protocolo.Msg.ESTADO, {"fora": fora, "novos": novos, "baus": abertos, "atores": gente, "vivos": alive_count,
		"do_mapa": _itens_do_mapa, "tempo": match_time, "sala": aquecendo,
		"torres": torres, "cenario": _mudancas}))
	_enviar_veiculos(p, true)
	rede.enviar(p.peer, _pacote_nave())
	if not aquecendo:
		rede.enviar(p.peer, _pacote_zona())
	for d: Actor in marcacoes.visiveis(p.ator):
		rede.enviar(p.peer, Protocolo.dic(Protocolo.Msg.MARCA_VISTA, marcacoes.pacote(d)))

func _descrever(n: int, p: LootPickup, de := Vector3.INF, atraso := 0.0) -> Array:
	var pos := p._voo_para if p.em_voo() else p.global_position
	return [n, p.kind, weapons.find(p.weapon) if p.kind == LootPickup.Kind.WEAPON else 0, p.ammo_type, p.amount, p.pente, pos, de, atraso]

func _enviar_inventario(p: Pessoa) -> void:
	var v := p.ator.inventory
	var casas := []
	for w: WeaponInstance in v.slots:
		casas.append(null if w == null else [weapons.find(w.data), w.mag])
	rede.enviar(p.peer, Protocolo.dic(Protocolo.Msg.INVENTARIO, {"c": casas, "m": v.current, "a": [v.ammo[1], v.ammo[2], v.ammo[3], v.ammo[4]],
		"i": [v.bandages, v.medkits, v.shield_potions, v.granadas, v.granada_slot, v.drone_slot], "mat": v.materiais,
		"n": p.ator.escudo != null, "d": p.ator.drone != null, "t": p.tiros, "s": maxi(p.seq, 0)}))

## Foto: o estado exato da pessoa (para ela conferir a própria previsão) e os participantes
## que importam para ela, com mais frequência quanto mais perto.
func _enviar_veiculos(p: Pessoa, todos := false) -> void:
	var b := PackedByteArray([Protocolo.Msg.VEICULOS, 0, 0, 0, 0])
	b.encode_u32(1, passo)
	for n in mini(veiculos.size(), 255):
		var v: Veiculo = veiculos[n]
		if v.parado_rede > (1.0e9 if todos else 1.5) or not todos and v.global_position.distance_squared_to(_olhos(p)) > 420.0 * 420.0:
			continue
		var k := b.size()
		b.resize(k + Protocolo.TAM_VEICULO)
		Protocolo.escrever_veiculo(b, k, n, v, actors.find(v.motorista) if v.motorista else 255)
	if b.size() > 5:
		rede.enviar(p.peer, b, 0 if todos else 1)

func _foto(p: Pessoa) -> void:
	_enviar_veiculos(p)
	p.foto_n += 1
	var a := p.ator
	var olho := _olhos(p)
	var quem := PackedInt32Array()
	for i in actors.size():
		var o := actors[i]
		if o == a or not o.alive or o.state == Actor.State.IN_SHIP or not o.visible:
			continue
		var d := o.global_position.distance_to(olho)
		var cada := 1
		if o.team != a.team and d > cfg.raio_perto:
			cada = 4 if d < cfg.raio_medio else cfg.fotos_por_segundo
		if (p.foto_n + i) % cada == 0:
			quem.append(i)
	const EU := 52
	var b := PackedByteArray()
	b.resize(EU)
	b[0] = Protocolo.Msg.FOTO
	b.encode_u32(1, passo)
	b.encode_u32(5, maxi(p.seq, 0))
	b[9] = a.state | (a.stance << 3) | (0x80 if a.alive else 0)
	b[10] = p.fila.size()
	b.encode_float(11, a.global_position.x)
	b.encode_float(15, a.global_position.y)
	b.encode_float(19, a.global_position.z)
	b.encode_half(23, a.velocity.x)
	b.encode_half(25, a.velocity.y)
	b.encode_half(27, a.velocity.z)
	b.encode_half(29, a.health)
	b.encode_half(31, a.shield)
	b.encode_half(33, a.escudo.energia if a.escudo else 0.0)
	b.encode_half(35, a.escudo.integridade if a.escudo else 0.0)
	b[37] = a.escudo.tipo if a.escudo else 0
	b.encode_half(38, a.drone.recarga_restante() if a.drone else 0.0)
	b[40] = a.drone.fase if a.drone else 0
	b.encode_half(41, a.agua.folego.valor)
	b.encode_u16(43, a.kills)
	b.encode_u16(45, alive_count)
	b.encode_float(47, match_time)
	b[51] = quem.size()
	for i in quem:
		if _ja_escritos[i] == 0:
			_ja_escritos[i] = 1
			var e := _escritos[i]
			Protocolo.escrever_ator(e, 0, i, actors[i])
			_escritos[i] = e
		b.append_array(_escritos[i])
	rede.enviar(p.peer, b, 1)

# ---------------------------------------------------------------- acontecimentos
func _register_pickup(p: LootPickup) -> void:
	super(p)
	p.set_meta("n", _prox_item)
	_itens[_prox_item] = p
	_prox_item += 1
	if _iniciado:
		_anunciar.call_deferred(p)     # depois que a posição final e o voo foram definidos

func _anunciar(p: LootPickup) -> void:
	if is_instance_valid(p) and not p.taken:
		_para_todos(Protocolo.dic(Protocolo.Msg.ITEM_NOVO, {"i": _descrever(p.get_meta("n"), p, p.global_position if p.em_voo() else Vector3.INF, p._voo_atraso)}))

func take_pickup(p: LootPickup, who: Actor) -> void:
	var n: int = p.get_meta("n", -1)
	_itens.erase(n)
	super(p, who)
	var b := PackedByteArray()
	b.resize(6)
	b[0] = Protocolo.Msg.ITEM_FORA
	b.encode_u32(1, n)
	b[5] = actors.find(who) if who != null else 255
	_para_todos(b)

func abrir_bau_perto(a: Actor) -> bool:
	var b := bau_perto(a.global_position)
	if not super(a):
		return false
	_para_todos(Protocolo.dic(Protocolo.Msg.BAU, {"n": _baus.find(b), "q": actors.find(a)}))
	return true

func spawn_tiro(atirador: Actor, d: WeaponData, cano: Vector3, dir: Vector3) -> void:
	_tiro = {"a": atirador, "d": d, "de": cano, "dir": dir, "fim": Vector3.INF, "tipo": 0}

func spawn_tracer(_de: Vector3, ate: Vector3, _cor: Color, _tipo := 0) -> void:
	if not _tiro.is_empty() and _tiro.fim == Vector3.INF:
		_tiro.fim = ate

func spawn_impact(_pos: Vector3, _n: Vector3) -> void:
	if not _tiro.is_empty():
		_tiro.tipo = 1

func spawn_sangue(_pos: Vector3, _dir: Vector3, _forte: bool) -> void:
	if not _tiro.is_empty():
		_tiro.tipo = 2

func spawn_projectile(shooter: Actor, d: WeaponData, from: Vector3, dir: Vector3) -> void:
	super(shooter, d, from, dir)
	if not _tiro.is_empty():
		_tiro.fim = from + dir * 200.0
		_tiro.tipo = 3

func registrar_tiro(a: Actor) -> void:
	super(a)
	var p := _pessoa_de(a)
	if p:
		p.tiros += 1
	if _tiro.is_empty() or _tiro.a != a:
		return
	var fim: Vector3 = _tiro.fim if _tiro.fim != Vector3.INF else _tiro.de + _tiro.dir * 60.0
	var b := PackedByteArray()
	b.resize(12)
	b[0] = Protocolo.Msg.TIRO
	b[1] = actors.find(a)
	b[2] = weapons.find(_tiro.d)
	b[3] = _tiro.tipo
	Protocolo.por_pos(b, 4, fim)
	_perto(_tiro.de, 420.0, b, 2, a)
	_tiro = {}

func _ao_dar_dano(alvo: Actor, dano: float, cabeca: bool, ponto: Vector3, quebrou: bool, a: Actor) -> void:
	var p := _pessoa_de(a)
	if p and p.pronto:
		rede.enviar(p.peer, Protocolo.dic(Protocolo.Msg.DANO_FEITO, {"a": actors.find(alvo), "d": dano, "c": cabeca, "p": ponto, "q": quebrou,
			"e": a.ultimo_no_escudo, "v": a.ultimo_na_vida, "m": not alvo.alive}))

func _ao_levar_dano(dano: float, cabeca: bool, de: Actor, a: Actor) -> void:
	var p := _pessoa_de(a)
	if p and p.pronto:
		rede.enviar(p.peer, Protocolo.dic(Protocolo.Msg.DANO_LEVADO, {"d": dano, "c": cabeca, "a": actors.find(de) if de else -1}))

func _coletar_alma(_v: Actor) -> void:
	pass

func _on_actor_died(victim: Actor, killer: Actor, source: String, headshot: bool) -> void:
	grade.tirar(victim)
	victim.place = alive_count
	alive_count -= 1
	_para_todos(_pacote_morte(victim, killer, source, headshot))
	if alive_count <= 1 and not finished:
		finished = true
		_fim_t = 0.0
		zone.phase_index = -1        # acabou: a tempestade não machuca mais ninguém
		for a in actors:
			if a.alive:
				a.place = 1
				vencedor = a
		_pacote_fim = Protocolo.dic(Protocolo.Msg.FIM, {"v": actors.find(vencedor)})
		_para_todos(_pacote_fim)

func _pacote_morte(victim: Actor, killer: Actor, source: String, headshot: bool) -> PackedByteArray:
	return Protocolo.dic(Protocolo.Msg.MORTE, {"v": actors.find(victim), "k": actors.find(killer) if killer else -1, "f": source, "c": headshot,
		"l": victim.place, "p": victim.global_position, "n": killer.kills if killer else 0})

func _update_crown() -> void:
	pass

func on_tiro_inimigo(_a: Actor) -> void:
	pass

func _sons_perto(_d: float) -> void:
	pass

## Acabou (com um tempo para as pessoas verem o resultado) ou todo mundo foi embora.
func terminou() -> bool:
	return _fim_t > 20.0 or (not aquecendo and por_peer.is_empty() and (_fim_t >= 0.0 or pessoas.all(func(p: Pessoa) -> bool: return (not equipes and not p.ator.alive) or passo / 60.0 - p.caiu_em > cfg.tempo_reconexao)))
