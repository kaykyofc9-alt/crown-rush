extends Node
## Carga: N jogadores simulados num processo só (sem mapa): entram, andam, giram, pulam e
## atiram. Mede o que cada um recebe. Não prova N celulares de verdade.
##   ... res://tests/carga_rede.tscn -- --n=20 --tempo=40 [--conectar=ip:porta]
class C:
	var p := ENetMultiplayerPeer.new()
	var fase := 0
	var seq := 0
	var visto := 0
	var hist: Array = []
	var fotos := 0
	var bytes := 0
	var yaw := randf() * TAU
	var vivo := true
	var maior := 0
	var buraco := 0
	var ult := 0
var cs: Array[C] = []
var host := "127.0.0.1"
var porta := 7350
var tempo := 40.0
var _t := 0.0
var _s := 0.0
var n := 10
var recusas := {}

func _ready() -> void:
	Engine.max_fps = 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = a.get_slice("=", 1).to_int()
		elif a.begins_with("--tempo="):
			tempo = a.get_slice("=", 1).to_float()
		elif a.begins_with("--conectar="):
			host = a.get_slice("=", 1).get_slice(":", 0)
			porta = a.get_slice(":", 1).to_int()

func _physics_process(delta: float) -> void:
	_t += delta
	_s += delta
	if cs.size() < n:
		var c := C.new()
		c.p.create_client(host, porta, Protocolo.CANAIS)
		cs.append(c)
	for i in cs.size():
		_um(cs[i], i)
	if _s >= 5.0:
		var dentro := cs.filter(func(c: C) -> bool: return c.fase == 2)
		var f := 0
		var b := 0
		var rtt := 0.0
		var var_ := 0.0
		var maior := 0
		var bur := 0
		for c: C in dentro:
			f += c.fotos
			b += c.bytes
			maior = maxi(maior, c.maior)
			bur = maxi(bur, c.buraco)
			c.fotos = 0
			c.bytes = 0
			c.buraco = 0
			var e := c.p.get_peer(1)
			rtt += e.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
			var_ += e.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME_VARIANCE)
		var k := maxi(dentro.size(), 1)
		print("CARGA t=%d dentro=%d vivos=%d fotos_s=%.1f recebe_kBs=%.1f ping=%.0f variacao=%.0f maior_pacote=%d pior_buraco_ms=%d %s" % [_t, dentro.size(), dentro.filter(func(c: C) -> bool: return c.vivo).size(), f / _s / k, b / _s / k / 1024.0, rtt / k, var_ / k, maior, bur, recusas if not recusas.is_empty() else ""])
		_s = 0.0
	if _t > tempo:
		print("FIM_LIMPO")
		get_tree().quit()

func _env(c: C, b: PackedByteArray, canal: int) -> void:
	c.p.set_target_peer(1)
	c.p.transfer_channel = canal
	c.p.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if canal == 0 else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	c.p.put_packet(b)

func _um(c: C, i: int) -> void:
	c.p.poll()
	if c.p.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		if c.fase > 0:
			c.fase = -1
		return
	if c.fase == 0:
		c.fase = 1
		_env(c, Protocolo.dic(Protocolo.Msg.OLA, {"versao": Protocolo.VERSAO, "nome": "Carga%d" % i, "personagem": "ghost", "ficha": "carga-%016d" % i}), 0)
	while c.p.get_available_packet_count() > 0:
		var b := c.p.get_packet()
		c.bytes += b.size() + 28
		c.maior = maxi(c.maior, b.size())
		if b[0] == Protocolo.Msg.INICIO:
			_env(c, PackedByteArray([Protocolo.Msg.PRONTO]), 0)
			c.fase = 2
		elif b[0] == Protocolo.Msg.RECUSADO:
			var m := str(Protocolo.ler_dic(b).get("motivo"))
			recusas[m] = int(recusas.get(m, 0)) + 1
		elif b[0] == Protocolo.Msg.FOTO:
			c.fotos += 1
			c.visto = b.decode_u32(1)
			c.vivo = b[9] & 0x80
			var ms := Time.get_ticks_msec()
			if c.ult > 0:
				c.buraco = maxi(c.buraco, ms - c.ult)
			c.ult = ms
			if b[9] & 7 == Actor.State.IN_SHIP and randf() < 0.01:
				_env(c, PackedByteArray([Protocolo.Msg.ACAO, Protocolo.Acao.SALTAR, 0, 0]), 0)
	if c.fase != 2 or not c.vivo:
		return
	c.seq += 1
	c.yaw += sin(c.seq * 0.01 + i) * 0.03
	var e := PackedByteArray()
	e.resize(Protocolo.TAM_ENTRADA)
	e.encode_s8(1, 100)
	var k := Protocolo.B.CORRER
	if (c.seq + i * 7) % 240 < 30:
		k = Protocolo.B.FOGO | Protocolo.B.MIRAR
	if (c.seq + i * 13) % 180 == 0:
		k |= Protocolo.B.PULAR
	e.encode_u16(2, k)
	e.encode_s8(4, 0 if c.seq % 300 == 0 else -2)
	e.encode_u16(6, Protocolo.ang(c.yaw))
	e.encode_u16(10, Protocolo.ang(c.yaw + PI))
	e.encode_s16(16, 1500)
	c.hist.append(e)
	if c.hist.size() > Protocolo.REDUNDANCIA:
		c.hist.pop_front()
	if c.seq % 2 == 0:
		var b := PackedByteArray()
		b.resize(10)
		b[0] = Protocolo.Msg.ENTRADA
		b.encode_u32(1, c.seq)
		b.encode_u32(5, maxi(c.visto - 6, 0))
		b[9] = c.hist.size()
		for h: PackedByteArray in c.hist:
			b.append_array(h)
		_env(c, b, 1)
