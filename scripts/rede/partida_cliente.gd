class_name PartidaCliente
extends MatchController
## A partida online neste aparelho. O próprio personagem é simulado aqui na hora (previsão) e
## conferido com o servidor; os outros são desenhados um pouquinho no passado, entre duas
## posições recebidas. Dano, itens, abates e resultado: só o que o servidor manda.

const LEMBRAR := 128             # comandos guardados para conferir a previsão (~2 s)
const DESISTE := 4.0             # m de erro: vai direto para o lugar certo
const ATRASO_MIN := 5.0          # passos de atraso dos outros participantes
const ATRASO_MAX := 20.0

class Fantoche:
	var estados: Array = []      # [passo, pos, yaw, pitch, vel, bits, estado, mão, vida]
	var visto := 0.0             # s desde a última notícia
	var mao := -1

var seq := 0
var _entradas: Array = []        # últimos comandos, para repetir nos pacotes
var _lembra_pos: Array = []      # onde eu estava depois de cada comando
var _lembra_est := PackedInt32Array()
var _fantoches := {}             # Actor -> Fantoche
var _relogio := 0.0              # passo atual do servidor, estimado
var _relogio_ok := false
var _variacao := 0.0
var _atraso := 8.0
var _ultima_foto := 0
var _itens := {}
var _prox_item := 0
var _itens_do_mapa := 0
var _registrando := true
var _estado_certo := false       # já recebeu o estado inicial
var _difere := 0
var _troca_em := 0
var _tiros := 0
var _mao_ant := -1
# números (tela de rede e testes)
var correcoes := 0
var teleportes := 0
var erro_max := 0.0
var perdidas := 0

func _init() -> void:
	cliente = true

func _semear() -> void:
	CenarioRede.avisar = Callable()
	CenarioRede.so_ver = true
	_rng.seed = int(Rede.inicio.semente)

func _total() -> int:
	return (Rede.inicio.atores as Array).size()

func _spawn_actors(seed_value: int) -> void:
	_itens_do_mapa = _prox_item
	_registrando = false
	for i in LEMBRAR:
		_lembra_pos.append(Vector3.INF)
	_lembra_est.resize(LEMBRAR)
	equipes = Rede.inicio.modo == "4x4"
	var lista: Array = Rede.inicio.atores
	var eu := int(Rede.inicio.eu)
	for i in lista.size():
		var f: Array = lista[i]
		var a := Actor.new()
		add_child(a)
		a.personagem = str(f[1]) if i != eu else ""
		a.setup(movement, rules, self, str(f[0]), i == eu, f[2], melee)
		a.died.connect(_on_actor_died)
		a.visible = false
		a.collision_layer = 0
		a.team = int(f[3])
		a._fase = i
		actors.append(a)
		if i == eu:
			player = a
			foco = a
		else:
			_virar_fantoche(a)
	alive_count = actors.size()
	if autopilot:
		var pb := BotBrain.new()
		pb.setup(player, self, seed_value + eu)
		brains.append(pb)
		_espera.resize(1)

func _virar_fantoche(a: Actor) -> void:
	a.fantoche = true
	a.humano = false
	a.set_physics_process(false)
	a.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	a.agua.nadando = false
	_fantoches[a] = Fantoche.new()

func _comecar() -> void:
	Diagnostico.mudar_fase("sala")
	aquecendo = true
	espera_restante = 99.0
	_abrir_sala()
	Rede.pronta.call_deferred(self)

# ---------------------------------------------------------------- comandos
func _physics_process(delta: float) -> void:
	if not _estado_certo:
		return
	_relogio += 1.0
	if autopilot and player.alive and not aquecendo and not congelado:
		for b in brains:
			b.update(delta)
	elif autopilot and aquecendo:
		sala.vagar(player, delta)
	for a: Actor in _fantoches:
		if a.alive and a.state == Actor.State.GROUND:
			grade.mover(a)
	if player.alive and player.state == Actor.State.GROUND:
		grade.mover(player)
	if not player.alive:
		return
	# o que ficou do comando anterior: onde ele me deixou
	var k := seq % LEMBRAR
	_lembra_pos[k] = player.global_position
	_lembra_est[k] = player.state
	seq += 1
	if congelado:
		player.travar_comandos()
	Protocolo.arredondar(player)
	if player.input.switch_to != -2 or player.input.cycle_weapon:
		_troca_em = Time.get_ticks_msec()
	_entradas.append(Protocolo.escrever_entrada(player))
	if _entradas.size() > Protocolo.REDUNDANCIA:
		_entradas.pop_front()
	# 30 pacotes por segundo; atirar ou pular vai na hora
	if seq % 2 == 0 or player.input.fire_pressed or player.input.jump_pressed:
		var b := PackedByteArray()
		b.resize(10)
		b[0] = Protocolo.Msg.ENTRADA
		b.encode_u32(1, seq)
		b.encode_u32(5, maxi(int(_relogio - _atraso), 0))
		b[9] = _entradas.size()
		for e: PackedByteArray in _entradas:
			b.append_array(e)
		Rede.enviar(b, 1)

func pedir(qual: int, x := 0, y := 0) -> void:
	var b := PackedByteArray([Protocolo.Msg.ACAO, qual, 0, 0])
	b.encode_s8(2, x)
	b.encode_s8(3, y)
	Rede.enviar(b)

func eject(a: Actor) -> void:
	if a == player and a.state == Actor.State.IN_SHIP and not aquecendo:
		pedir(Protocolo.Acao.SALTAR)

# ---------------------------------------------------------------- quadro a quadro
func _process(delta: float) -> void:
	super(delta)
	var alvo := clampf(60.0 / float(Rede.inicio.get("fotos", 20)) * 2.0 + _variacao * 2.5, ATRASO_MIN, ATRASO_MAX)
	_atraso = move_toward(_atraso, alvo, delta * 2.0)
	var t := _relogio - _atraso + Engine.get_physics_interpolation_fraction()
	for a: Actor in _fantoches:
		if a.fantoche:
			_mover_fantoche(a, _fantoches[a], t, delta)
	for a: Actor in _etiquetas:
		_etiquetas[a].visible = a.alive
	for d in marcacoes.marcas.keys():
		if d == player and not player.alive:
			marcacoes.remove_waypoint(player)

func _mover_fantoche(a: Actor, f: Fantoche, t: float, delta: float) -> void:
	f.visto += delta
	if f.estados.is_empty() or not a.alive:
		return
	while f.estados.size() > 2 and float(f.estados[1][0]) <= t:
		f.estados.pop_front()
	var e0: Array = f.estados[0]
	var pos: Vector3 = e0[1]
	var yaw: float = e0[2]
	var pitch: float = e0[3]
	var usa: Array = e0
	if f.estados.size() > 1 and t > float(e0[0]):
		var e1: Array = f.estados[1]
		var u := clampf((t - float(e0[0])) / maxf(float(e1[0]) - float(e0[0]), 1.0), 0.0, 1.0)
		if (e1[1] as Vector3).distance_to(pos) > 12.0:
			u = 1.0 if u > 0.5 else 0.0
		pos = pos.lerp(e1[1], u)
		yaw = lerp_angle(yaw, e1[2], u)
		pitch = lerpf(pitch, e1[3], u)
		if u > 0.5:
			usa = e1
	var passou := t - float(f.estados[-1][0])
	if passou > 0.0:
		# faltou notícia: segue no embalo por até 1/4 de segundo
		usa = f.estados[-1]
		pos = (usa[1] as Vector3) + (usa[4] as Vector3) * minf(passou, 15.0) / 60.0
		yaw = usa[2]
	if a.veiculo:
		a.visible = true
		a._dirigir(delta)
		return
	var some := f.visto > (6.0 if a.state != Actor.State.GROUND else 3.0)
	a.visible = not some
	a.collision_layer = 0 if some else Actor.LAYER_ACTORS
	if some:
		f.estados.clear()
		return
	# notícias espaçadas (longe): desliza até o lugar em vez de pular
	var d := a.global_position.distance_to(pos)
	a.global_position = pos if d > 12.0 or d < 0.4 else a.global_position.lerp(pos, 1.0 - exp(-delta * 25.0))
	a.yaw = yaw
	a.pitch = pitch
	a.rotation.y = yaw
	a.velocity = usa[4]
	var k: int = usa[5]
	var se: int = usa[6]
	var novo: Actor.State = (se & 7) as Actor.State
	if a.state != novo:
		if novo == Actor.State.PARACHUTE:
			a.visual.tempo_abertura = movement.glider_deploy_time
		elif novo == Actor.State.GROUND and a.state in [Actor.State.SKYDIVE, Actor.State.PARACHUTE]:
			a.visual.land()
		a.state = novo
	var st: Actor.Stance = ((se >> 3) & 3) as Actor.Stance
	if a.stance != st:
		a._set_stance(st)
	a.aiming = k & Protocolo.P.MIRANDO
	a._sprinting = k & Protocolo.P.CORRENDO
	a.pisando = k & Protocolo.P.CHAO
	a._slide_t = 0.2 if k & Protocolo.P.DESLIZANDO else 0.0
	a.agua.nadando = k & Protocolo.P.NADANDO
	a.agua.folego.submerso = k & Protocolo.P.SUBMERSO
	if usa[7] != f.mao:
		f.mao = usa[7]
		_por_na_mao(a, f.mao)
	var w := a.inventory.held()
	if w:
		if k & Protocolo.P.RECARREGANDO:
			w.reloading = w.data.reload_time if w.reloading <= 0.0 else maxf(w.reloading - delta, 0.01)
		else:
			w.reloading = 0.0
	a._use_kind = "medkit" if k & Protocolo.P.USANDO else ""
	a._use_left = 1.0 if k & Protocolo.P.USANDO else 0.0
	_escudo_fantoche(a, se >> 5)
	_drone_fantoche(a, k & Protocolo.P.NO_DRONE, delta)
	a.visual.rolar = (a.visual.rolar + delta if a.visual.rolar >= 0.0 else 0.5) if k & Protocolo.P.ROLANDO else -1.0
	if not a.pisando and k & Protocolo.P.PULANDO_OBST:
		a.pisando = true
	a._passos(delta) if a.pisando else a.visual.pisadas.clear()
	a._pose_acc += delta
	var passo := a._pose_step()
	if passo > 0.0 and a._pode_animar(passo):
		a._atualizar_pose()

func _por_na_mao(a: Actor, m: int) -> void:
	var v := a.inventory
	v.slots = [null, null, null]
	v.granadas = 0
	v.granada_slot = Inventory.SEM_CASA
	v.medkits = 0
	v.shield_potions = 0
	v.current = -1
	if m >= 100:
		v.current = 2
		match m - 100:
			1:
				v.current = Inventory.KIT
				v.medkits = 1
			2:
				v.current = Inventory.ENERGETICO
				v.shield_potions = 1
			3:
				v.granada_slot = 2
				v.granadas = 1
	elif m >= 1 and m <= weapons.size():
		v.slots[0] = WeaponInstance.new(weapons[m - 1])
		v.current = 0
	var w := v.held()
	a.visual.set_weapon(w.data if w else null)

func _drone_fantoche(a: Actor, ligado: bool, delta: float) -> void:
	if ligado:
		if a.drone == null:
			a.drone = DroneElevacao.new(a)
			a.add_child(a.drone)
		a.drone.mostrar_rede(delta)
	elif a.drone != null and a.drone.ativo():
		a.drone.esconder_rede()

func _escudo_fantoche(a: Actor, tipo: int) -> void:
	if tipo == 0 and a.escudo == null:
		return
	if a.escudo == null:
		a.escudo = EscudoEnergia.new(a)
		a.add_child(a.escudo)
	a.escudo.energia = 100.0
	if a.escudo.tipo != tipo:
		if tipo == 0:
			a.escudo.desligar()
		else:
			a.escudo.bloqueado_ate = 0.0
			a.escudo._troca_ate = 0.0
			a.escudo.ligar(tipo)

# ---------------------------------------------------------------- mensagens
func receber(b: PackedByteArray) -> void:
	match b[0]:
		Protocolo.Msg.FOTO:
			if _estado_certo:
				_foto(b)
		Protocolo.Msg.VEICULOS:
			if _estado_certo:
				_veiculos_vieram(b)
		Protocolo.Msg.TIRO:
			if _estado_certo:
				_tiro_de(b)
		Protocolo.Msg.ITEM_FORA:
			_item_fora(b.decode_u32(1), b[5])
		_:
			_mensagem(b[0], Protocolo.ler_dic(b))

func _mensagem(m: int, d: Dictionary) -> void:
	match m:
		Protocolo.Msg.ESTADO:
			_estado(d)
		Protocolo.Msg.PARTICIPANTE:
			_participante(int(d.id), d.p)
		Protocolo.Msg.INVENTARIO:
			_inventario(d)
		Protocolo.Msg.ITEM_NOVO:
			_item_novo(d.i)
		Protocolo.Msg.BAU:
			var a: Actor = actors[d.q] if int(d.q) >= 0 else null
			_abrir_bau(_baus[d.n], true)
			if a == player:
				hud.toast("Baú aberto!")
				rig.shake = maxf(rig.shake, 0.4)
		Protocolo.Msg.DANO_FEITO:
			var alvo: Actor = actors[d.a]
			player.ultimo_no_escudo = d.e
			player.ultimo_na_vida = d.v
			player.damage_dealt += d.d
			var vivo := alvo.alive
			alvo.alive = not d.m
			_on_player_dealt(alvo, d.d, d.c, d.p, d.q)
			alvo.alive = vivo
			alvo.visual.atingido()
			spawn_sangue(d.p, (d.p as Vector3) - player.global_position, d.c)
		Protocolo.Msg.DANO_LEVADO:
			var de: Actor = actors[d.a] if int(d.a) >= 0 else null
			player.visual.atingido()
			player._cancel_use()
			player.damaged.emit(d.d, d.c, de)
		Protocolo.Msg.MORTE:
			_morte(d)
		Protocolo.Msg.NAVE:
			_nave(d)
		Protocolo.Msg.ZONA:
			_zona(d)
		Protocolo.Msg.MARCA_VISTA:
			_marca(d)
		Protocolo.Msg.CENARIO:
			if _estado_certo:
				_cenario(d.m, true)
		Protocolo.Msg.RODADA:
			if _estado_certo:
				_rodada(d)
		Protocolo.Msg.FIM:
			if equipes and not finished:
				var venci: bool = d.time == player.team
				player.place = 1 if venci else 2
				if venci and not player.alive:
					_reviver_eu(player.global_position)
				_finish(venci, player.place)
			elif not equipes and not finished and int(d.v) == actors.find(player):
				player.place = 1         # a última eliminação foi enquanto a conexão estava caída
				alive_count = 1
				_finish(true, 1)

func _estado(d: Dictionary) -> void:
	if int(d.do_mapa) != _itens_do_mapa:
		conexao_caiu("O mapa deste aparelho é diferente do mapa do servidor. Atualize o jogo.")
		Rede.sair()
		return
	for n in d.fora:
		_item_fora(n, 255)
	for i in d.novos:
		_item_novo(i)
	for n in d.baus:
		_abrir_bau(_baus[n], false)
	for t: Array in d.torres:
		Estruturas.torre_vigia(estruturas, t[0], t[1])
	for m: Array in d.cenario:
		_cenario(m, false)
	var lista: Array = d.atores
	for i in lista.size():
		_participante(i, lista[i])
	alive_count = d.vivos
	match_time = d.tempo
	_estado_certo = true

## As torres vêm do servidor (mesmo lugar em todos os aparelhos).
func _spawn_estruturas(_seed_value: int) -> void:
	pass

## Alguma coisa do cenário quebrou, caiu ou foi construída.
func _cenario(m: Array, efeito: bool) -> void:
	match m[0]:
		"v":
			var v: Vidracas = island._content.construcoes.vidracas.get(m[1])
			if v:
				v.quebrar(m[2], m[3] if efeito else Vector3(0, -9000, 0), m[4] if efeito else Vector3.ZERO)
		"a":
			var r: Dictionary = island._content.vegetacao.derrubar(m[1], m[2])
			if efeito and not r.is_empty() and rig.camera.global_position.distance_squared_to(r.pos) < 90.0 * 90.0:
				efeito_quebra(r, ((r.pos as Vector3) - foco.global_position).normalized())
		"c":
			var c: Dictionary = island._content.carros.destruir(m[1])
			if efeito and not c.is_empty() and rig.camera.global_position.distance_squared_to(c.pos) < 90.0 * 90.0:
				efeito_quebra(c, Vector3.UP)
		"p":
			var pc := BuildingGridManager.get_piece(m[1])
			if pc:
				pc.destroy()
		"k":
			if BuildingGridManager.get_piece(m[1]):
				return
			var n := PecaConstruida.new()
			n.forma = m[2]
			n.material_type = m[3]
			n.is_grounded = m[5]
			n.dono = actors[m[6]] if m[6] >= 0 else null
			n.grid_coordinates = m[1]
			n.transform = m[4]
			add_child(n)
			if efeito:
				Sfx.play_at("construir_" + ["madeira", "pedra", "metal"][m[3]], (m[4] as Transform3D).origin, -8.0)
		"g":
			if m[1] >= 0 and actors[m[1]] == player:
				return                       # a minha já está no ar
			var g := Granada.new()
			g.arena = self
			g.dono = actors[m[1]] if m[1] >= 0 else null
			g.vel = m[3]
			g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(g)
			g.global_position = m[2]
			if g.dono and g.dono.visual:
				g.dono.visual.arremessar()

func _veiculos_vieram(b: PackedByteArray) -> void:
	var quando := b.decode_u32(1)
	var p := 5
	while p + Protocolo.TAM_VEICULO <= b.size():
		var n := b[p]
		if n < veiculos.size():
			var v: Veiculo = veiculos[n]
			if not v.estados_rede.is_empty() and quando < int(v.estados_rede[-1][0]):
				p += Protocolo.TAM_VEICULO   # notícia velha que chegou depois
				continue
			if v.estados_rede.is_empty() or quando > int(v.estados_rede[-1][0]):
				v.estados_rede.append([quando, Protocolo.ler_pos(b, p + 1), Protocolo.de_ang(b.decode_u16(p + 9)), b.decode_s16(p + 11) / 300.0, b.decode_s8(p + 13) / 127.0, b[p + 15] & 64 != 0])
				if v.estados_rede.size() > 12:
					v.estados_rede.pop_front()
			v.agua.apagado = b[p + 15] & 128 != 0
			v.vida = (b[p + 15] & 63) / 60.0 * float(Veiculo.CONFIG.vida)
			var quem: Actor = actors[b[p + 14]] if b[p + 14] < actors.size() else null
			if quem != v.motorista:
				if v.motorista:
					v.motorista._sair_veiculo()
				if quem and quem.alive:
					if quem.veiculo:
						quem._sair_veiculo()
					quem._entrar_veiculo(v)
			if v.vida <= 0.0 and not v.destruido:
				v._explodir(null)
		p += Protocolo.TAM_VEICULO

func _participante(i: int, f: Array) -> void:
	var a := actors[i]
	a.display_name = f[0]
	a.team = int(f[3])
	a.kills = int(f[6])
	if a != player and f[1] != a.personagem:
		a.personagem = f[1]
		a.visual.rebuild(a.hoodie_color, Color(0.2, 0.42, 0.95), a.personagem + "_bot")
		_fantoches[a].mao = -1
	if not f[5] and a.alive:
		a.alive = false
		a.state = Actor.State.DEAD
		a.visible = false
		a.collision_layer = 0
		if a == player and not finished and not equipes:
			player.place = int(f[7])
			_finish(false, player.place)      # voltou depois de eliminado

func _foto(b: PackedByteArray) -> void:
	if b.size() < 52:
		return
	var passo := b.decode_u32(1)
	if passo <= _ultima_foto:
		return
	_ultima_foto = passo
	# relógio: segue o do servidor sem saltos; a variação da chegada vira atraso de desenho
	if not _relogio_ok:
		_relogio_ok = true
		_relogio = passo
	var dif := passo - _relogio
	_variacao = lerpf(_variacao, absf(dif), 0.05)
	_relogio += dif * (0.1 if absf(dif) < 30.0 else 1.0)
	var a := player
	var vivo := b[9] & 0x80 != 0
	if vivo and a.alive:
		a.health = b.decode_half(29)
		a.shield = b.decode_half(31)
		if a.escudo:
			a.escudo.energia = b.decode_half(33)
			a.escudo.integridade = b.decode_half(35)
			if b[37] == 0 and a.escudo.ligado() and Time.get_ticks_msec() - _escudo_em > 600:
				a.escudo.desligar()
		if absf(a.agua.folego.valor - b.decode_half(41)) > 8.0:
			a.agua.folego.valor = b.decode_half(41)
		a.vitals_changed.emit()
		_conferir(b.decode_u32(5), Vector3(b.decode_float(11), b.decode_float(15), b.decode_float(19)),
			Vector3(b.decode_half(23), b.decode_half(25), b.decode_half(27)), (b[9] & 7) as Actor.State)
	alive_count = b.decode_u16(45)
	if absf(match_time - b.decode_float(47)) > 0.5:
		match_time = b.decode_float(47)
	for k in b[51]:
		var p := 52 + k * Protocolo.TAM_ATOR
		if p + Protocolo.TAM_ATOR > b.size():
			break
		var o := actors[b[p]]
		var f: Fantoche = _fantoches.get(o)
		if f == null or not o.alive:
			continue
		var e := [passo, Protocolo.ler_pos(b, p + 4), Protocolo.de_ang(b.decode_u16(p + 12)), b.decode_s8(p + 14) / 80.0,
			Vector3(b.decode_s8(p + 15), b.decode_s8(p + 16), b.decode_s8(p + 17)) * 0.5, b.decode_u16(p + 1), b[p + 3], b[p + 18], b[p + 19]]
		if f.estados.is_empty() or f.visto > 2.0:
			f.estados.clear()
			o.global_position = e[1]
		f.visto = 0.0
		f.estados.append(e)
		if f.estados.size() > 12:
			f.estados.pop_front()

var _escudo_em := 0
## A previsão bateu com o servidor? Erro pequeno se acerta aos poucos; grande, de uma vez.
func _conferir(s: int, pos: Vector3, vel: Vector3, est: Actor.State) -> void:
	var a := player
	if a.input.escudo != 0:
		_escudo_em = Time.get_ticks_msec()
	if s == 0 or seq - s >= LEMBRAR or s >= seq:
		# ainda sem comandos meus por lá (ou ficou muito para trás): vale o do servidor
		if a.global_position.distance_to(pos) > DESISTE or a.state != est:
			_ir_para(pos, vel, est)
		return
	var era: Vector3 = _lembra_pos[s % LEMBRAR]
	if era == Vector3.INF:
		return
	if _lembra_est[s % LEMBRAR] != est:
		_difere += 1
		if _difere >= 3 or a.state == Actor.State.IN_SHIP or est == Actor.State.IN_SHIP:
			_difere = 0
			_ir_para(pos, vel, est)
		return
	_difere = 0
	if a.veiculo != null or est == Actor.State.IN_SHIP:
		return
	var erro := pos - era
	var d := erro.length()
	erro_max = maxf(erro_max, d)
	if d < 0.03:
		return
	correcoes += 1
	if d > DESISTE:
		_ir_para(a.global_position + erro, vel, est)
		return
	var passo_v := erro * (0.35 if d < 0.5 else 0.7)
	a.global_position += passo_v
	for i in LEMBRAR:
		if _lembra_pos[i] != Vector3.INF:
			_lembra_pos[i] += passo_v

func _ir_para(pos: Vector3, vel: Vector3, est: Actor.State) -> void:
	var a := player
	teleportes += 1
	var antes := a.state
	a.global_position = pos
	a.velocity = vel
	a.reset_physics_interpolation()
	a._peak_y = pos.y
	a.state = est
	for i in LEMBRAR:
		_lembra_pos[i] = Vector3.INF
	if antes == Actor.State.IN_SHIP and est == Actor.State.SKYDIVE:
		a.visible = true
		a.collision_layer = Actor.LAYER_ACTORS
		rig.follow_actor(a)
		touch.in_ship = false
		efeito_queda.ao_saltar(pos, island.height_at(pos.x, pos.z))
		message.emit("Paraquedas abre sozinho a %dm" % int(movement.parachute_open_height))
	elif est == Actor.State.GROUND:
		if antes == Actor.State.IN_SHIP:
			rig.follow_actor(a)
			touch.in_ship = false
			for b in brains:
				b.mode = BotBrain.Mode.ROAM
		a.visible = true
		a.collision_layer = Actor.LAYER_ACTORS

# ---------------------------------------------------------------- itens
func _register_pickup(p: LootPickup) -> void:
	super(p)
	if _registrando:
		p.set_meta("n", _prox_item)
		_itens[_prox_item] = p
		_prox_item += 1

func _item_novo(i: Array) -> void:
	if _itens.has(i[0]):
		return
	var p: LootPickup
	if int(i[1]) == LootPickup.Kind.WEAPON:
		p = super.spawn_weapon_pickup(weapons[i[2]], i[6], i[5])
	else:
		p = super._spawn_item(i[1], i[4], i[6], i[3])
	p.global_position = i[6]
	p.set_meta("n", i[0])
	_itens[i[0]] = p
	if i[7] != Vector3.INF:
		p.voar(i[7], i[8])

## No cliente nada nasce sozinho: o item de verdade chega pelo servidor.
func spawn_weapon_pickup(d: WeaponData, pos: Vector3, pente := -1) -> LootPickup:
	return super(d, pos, pente) if _registrando else null

func _spawn_item(k: LootPickup.Kind, n: int, pos: Vector3, ammo := 1) -> LootPickup:
	return super(k, n, pos, ammo) if _registrando else null

func _item_fora(n: int, quem: int) -> void:
	var p: Variant = _itens.get(n)
	_itens.erase(n)
	if is_instance_valid(p):
		super.take_pickup(p, actors[quem] if quem < actors.size() else null)

func take_pickup(_p: LootPickup, _q: Actor) -> void:
	pass

func drop_inventory(_a: Actor) -> void:
	pass

func abrir_bau_perto(_a: Actor) -> bool:
	return false

func _bots_abrem_baus() -> void:
	pass

func _abrir_bau(b: Bau, efeito: bool) -> void:
	if b.aberto:
		return
	b.abrir()
	if efeito:
		effects.estilhacos(b.global_position + Vector3(0, 0.7, 0), Color(1.0, 0.82, 0.25), 16, 4.5, 0.07)

func _inventario(d: Dictionary) -> void:
	var a := player
	var v := a.inventory
	var antes := v.held()
	var casas: Array = d.c
	var recente := Time.get_ticks_msec() - _troca_em < 350 + Rede.ping()
	for i in 3:
		var c: Variant = casas[i]
		if c == null:
			v.slots[i] = null
			continue
		var w: WeaponInstance = v.slots[i]
		if w == null or weapons.find(w.data) != int(c[0]):
			w = WeaponInstance.new(weapons[c[0]])
			w.mag = c[1]
			v.slots[i] = w
		elif not (i == v.current and (a.input.fire or w.reloading > 0.0)):
			w.mag = c[1]             # atirando ou recarregando, o contador daqui está mais em dia
	for t in 4:
		v.ammo[t + 1] = int(d.a[t])
	v.bandages = d.i[0]
	v.medkits = d.i[1]
	v.shield_potions = d.i[2]
	v.granadas = d.i[3]
	v.granada_slot = d.i[4]
	v.drone_slot = d.i[5]
	v.materiais = d.mat
	if d.n and a.escudo == null:
		a.escudo = EscudoEnergia.new(a)
		a.add_child(a.escudo)
		hud.toast("Núcleo de Escudo!")
	elif not d.n and a.escudo != null:
		a.escudo.desligar()
		a.escudo.queue_free()
		a.escudo = null
	if d.d and a.drone == null:
		a.drone = DroneElevacao.new(a)
		a.add_child(a.drone)
	elif not d.d and a.drone != null:
		var casa := v.drone_slot
		a._perder_drone()
		v.drone_slot = casa
	if not recente and v.current != int(d.m):
		v.current = d.m
	if v.held() != antes:
		a._on_weapon_changed()
	else:
		a.inventory_changed.emit()

# ---------------------------------------------------------------- acontecimentos
func _tiro_de(b: PackedByteArray) -> void:
	if b.size() < 12 or b[1] >= actors.size() or b[2] >= weapons.size():
		return
	var a := actors[b[1]]
	if a == player or not a.visible:
		return
	var d := weapons[b[2]]
	var fim := Protocolo.ler_pos(b, 4)
	var cano := a.visual.muzzle_position()
	var dir := (fim - cano).normalized()
	a.visual.kick()
	Sfx.play_at(a._sound_for(d), cano, -3.0)
	on_tiro_inimigo(a)
	registrar_tiro(a)
	spawn_tiro(a, d, cano, dir)
	if b[3] == 3:
		spawn_projectile(a, d, cano, dir)
		return
	spawn_tracer(cano, fim, d.color, d.kind)
	for k in d.pellets - 1:
		var q := a._spread_dir(dir, d.spread_hip if "spread_hip" in d else 3.0)
		spawn_tracer(cano, cano + q * cano.distance_to(fim), d.color, d.kind)
	if b[3] == 1:
		spawn_impact(fim, -dir)
	elif b[3] == 2:
		spawn_sangue(fim, dir, false)

func _morte(d: Dictionary) -> void:
	var v := actors[d.v]
	var k: Actor = actors[d.k] if int(d.k) >= 0 else null
	if not v.alive:
		return
	alive_count = int(d.l)
	if v.global_position.distance_to(d.p) > 1.0:
		v.global_position = d.p
		v.velocity = Vector3.ZERO
	if v != player:
		v.fantoche = false           # o corpo cai e para aqui mesmo
		v.set_physics_process(true)
	if v.veiculo:
		v._sair_veiculo()
	v.alive = false
	v._rolar_t = -1.0
	v.visual.rolar = -1.0
	v.visual.drone = 0.0
	v.state = Actor.State.DEAD
	v.health = 0.0
	v.collision_layer = 0
	if v.escudo:
		v.escudo.desligar()
	if k:
		k.kills = int(d.n)
	v.died.emit(v, k, d.f, d.c)

# ---------------------------------------------------------------- assistir
## O servidor manda o que há em volta de quem a pessoa assiste, não de onde ela caiu.
func assistir() -> void:
	super()
	if espectador != null and not espectador.trocou.is_connected(_assistindo):
		espectador.trocou.connect(_assistindo)
		if espectador.alvo:
			_assistindo(espectador.alvo)

func _assistindo(a: Actor) -> void:
	pedir(Protocolo.Acao.ASSISTIR, actors.find(a))

# ---------------------------------------------------------------- 4x4
var _placar: PlacarRodadas
var _etiquetas := {}             # aliado -> nome em cima
func _rodada(d: Dictionary) -> void:
	if _placar == null:
		_placar = PlacarRodadas.new()
		hud.add_child(_placar)
		abates.medalha.abaixo = 60.0
		rig.follow_actor(player)
		touch.in_ship = false
		for a in actors:
			if a != player and a.team == player.team:
				# aliado: nome azul em cima, visível através das paredes
				var l := Label3D.new()
				l.text = a.display_name + "\n▼"
				l.font = Tema.fonte()
				l.font_size = 26
				l.outline_size = 8
				l.modulate = Color(0.45, 0.78, 1.0)
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				l.fixed_size = true
				l.pixel_size = 0.0011
				l.no_depth_test = true
				l.position.y = 2.25
				a.add_child(l)
				_etiquetas[a] = l
	var meu := player.team
	_placar.mostrar(d.p[meu], d.p[1 - meu], "RODADA %d" % d.r, d.t)
	congelado = d.f == Partida4x4.Fase.PREPARO
	match int(d.f):
		Partida4x4.Fase.PREPARO:
			alive_count = actors.size()
			for i in actors.size():
				var a := actors[i]
				if a == player:
					_reviver_eu(d.pos[i])
				else:
					a.fantoche = true
					a.renascer(d.pos[i], melee)
					a.set_physics_process(false)
					_fantoches[a].estados.clear()
					_fantoches[a].mao = -1
			_placar.avisar("PREPARE-SE!  Primeiro a %d vence" % d.meta, d.t)
			Sfx.play("contagem" if Sfx.has_method("tem") and Sfx.tem("contagem") else "ui")
		Partida4x4.Fase.LUTA:
			if not player.alive and espectador == null:
				hud.assistir_rodada()    # voltou já eliminado nesta rodada
				return
			_placar.avisar("LUTE!", 1.2)
			Sfx.play("vai", -2.0)
		Partida4x4.Fase.FIM:
			_placar.avisar("EMPATE" if d.v < 0 else ("RODADA VENCIDA!" if d.v == meu else "RODADA PERDIDA"), 3.5)

## Sem coroa de rei no 4x4 (o placar já diz quem está ganhando).
func _update_crown() -> void:
	if not equipes:
		super()

func _reviver_eu(pos: Vector3) -> void:
	player.renascer(pos, melee)
	for i in LEMBRAR:
		_lembra_pos[i] = Vector3.INF
	if espectador:
		espectador.queue_free()
		espectador = null
		rig.espectador = false
		hud.voltar_a_jogar()
		controller.process_mode = Node.PROCESS_MODE_INHERIT
		touch.visible = true
		if not OS.has_feature("mobile"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	foco = player
	rig.follow_actor(player)

func _on_actor_died(victim: Actor, killer: Actor, source: String, headshot: bool) -> void:
	if not equipes:
		super(victim, killer, source, headshot)
		return
	grade.tirar(victim)
	kill_feed.emit(("%s eliminou %s (%s)" % [killer.display_name, victim.display_name, source]) if killer else "%s foi eliminado (%s)" % [victim.display_name, source], headshot)
	abates.registrar(victim, killer, source, headshot, match_time)
	if espectador:
		espectador.ao_cair(victim, killer)
	if victim == player:
		await get_tree().create_timer(1.6).timeout
		if is_inside_tree() and not player.alive and not finished and espectador == null:
			hud.assistir_rodada()

func _nave(d: Dictionary) -> void:
	if d.espera >= 0.0:
		espera_restante = d.espera
		return
	if aquecendo:
		_fechar_sala()
		for a in actors:
			if not a.alive:
				# voltou depois de eliminado: sair da sala não devolve a vida de ninguém
				a.state = Actor.State.DEAD
				a.health = 0.0
				a.visible = false
				a.collision_layer = 0
	if not d.has("de"):
		return
	if not is_instance_valid(ship):
		ship = DropShip.new()
		ship.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(ship)
		ship.setup(d.de, d.para, d.vel)
		if player.state == Actor.State.IN_SHIP:
			rig.follow_ship(ship)
			var dir: Vector3 = ((d.para as Vector3) - d.de).normalized()
			rig.yaw = atan2(-dir.x, -dir.z) + 0.6
			rig.pitch = -0.35
			touch.in_ship = true
			message.emit("Toque em SALTAR para pular da aeronave!")
	ship.progress = d.prog

func _abrir_sala() -> void:
	sala = SalaEspera.new()
	sala.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(sala)
	sala.montar(Vector3(0, island.height_at(0, 0) + 260.0, 0))
	player.state = Actor.State.GROUND
	player.visible = true
	player.collision_layer = Actor.LAYER_ACTORS
	player.global_position = sala.ponto(int(Rede.inicio.eu) % NA_SALA)
	player.reset_physics_interpolation()
	rig.follow_actor(player)
	message.emit("Sala de espera — armas de treino, sem dano.")

func _fechar_sala() -> void:
	Diagnostico.mudar_fase("balao")
	aquecendo = false
	Sfx.play("vai", -2.0)
	hud.fade(0.35)
	for a in actors:
		a.reiniciar_para_balao(melee)
		if _fantoches.has(a):
			_fantoches[a].estados.clear()
			_fantoches[a].mao = -1
	sala.queue_free()
	sala = null
	MusicManager.transition_to_match()

func _zona(d: Dictionary) -> void:
	var z: Array = d.z
	if zone.phase == int(z[0]) and zone.phase_index == int(z[1]) and absf(zone.time_left - z[2]) < 0.4:
		return
	var mudou := zone.phase != int(z[0]) or zone.phase_index != int(z[1])
	zone.phase = z[0]
	zone.phase_index = z[1]
	zone.time_left = z[2]
	zone._phase_total = z[3]
	zone.center = z[4]
	zone.radius = z[5]
	zone.next_center = z[6]
	zone.next_radius = z[7]
	zone._from_center = z[8]
	zone._from_radius = z[9]
	if mudou and zone.phase == ZoneController.Phase.WAIT and zone.phase_index == 0:
		message.emit("A tempestade vai fechar!")

func _marca(d: Dictionary) -> void:
	var a := actors[d.id]
	if a == player:
		return
	if d.tem:
		marcacoes._ultima.erase(a)
		marcacoes.set_waypoint(a, d.xz)
	else:
		marcacoes.remove_waypoint(a)

func _build_ui() -> void:
	super()
	marcacoes.mudou.connect(func(a: Actor) -> void:
		if a == player:
			Rede.enviar(Protocolo.dic(Protocolo.Msg.MARCA, marcacoes.pacote(a))))

func conexao_caiu(motivo: String) -> void:
	set_physics_process(false)
	_estado_certo = false
	caiu.emit(motivo)
	if not finished:
		hud.conexao_caiu(motivo)

signal caiu(motivo: String)

## Volta ao mesmo lugar: conecta de novo e recomeça a cena com o estado atual do servidor.
func reconectar() -> void:
	var d := Rede.destino
	Rede.comecou.connect(func() -> void: TelaCarregando.iniciar(get_tree(), "res://scenes/partida_online.tscn"), CONNECT_ONE_SHOT)
	Rede.falhou.connect(func(m: String) -> void:
		if is_inside_tree():
			hud.conexao_caiu(m), CONNECT_ONE_SHOT)
	Rede.conectar(d)
