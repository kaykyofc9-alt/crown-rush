class_name ServidorRede
extends Node
## Servidor dedicado: abre a porta (ENet/UDP), confere quem entra, limita o que cada conexão
## pode mandar e hospeda uma partida. Uma sala = um processo: uma falha não derruba as outras.
##   godot --headless --path game res://scenes/servidor.tscn -- --config=servidor/local.cfg

const PACOTES_POR_SEGUNDO := 90  # o jogo manda ~32; acima disto o excesso é jogado fora
const FALTAS_MAX := 400          # insistiu: desconecta
const VERSAO_JOGO := preload("res://scripts/rede/protocolo.gd").VERSAO

var cfg: ConfigServidor
var partida: PartidaServidor
var peer := ENetMultiplayerPeer.new()
var _busca := PacketPeerUDP.new()    # responde a quem procura servidor na mesma rede
var _con := {}                   # peer -> {t, n (pacotes neste segundo), faltas, ola}
var _estado_t := 0.0
var _enviados := 0
var _recebidos := 0
var _taxa := [0.0, 0.0]
var _descartados := 0
var _inicio := Time.get_ticks_msec()

func _ready() -> void:
	process_physics_priority = -100
	cfg = ConfigServidor.carregar()
	CenarioRede.sem_visual = true
	get_tree().physics_interpolation = false
	Engine.max_fps = Protocolo.HZ
	# nada disto é gravado: o servidor usa a versão mais leve do mapa
	Settings.quality = 0
	Settings.sombras = false
	Settings.efeitos = false
	AudioServer.set_bus_mute(0, true)
	if cfg.endereco != "*":
		peer.set_bind_ip(cfg.endereco)
	var e := peer.create_server(cfg.porta, mini(cfg.max_pessoas + 8, 4000), Protocolo.CANAIS)
	if e != OK:
		push_error("Porta UDP %d ocupada ou proibida (%s)" % [cfg.porta, error_string(e)])
		get_tree().quit(2)
		return
	peer.peer_connected.connect(func(id: int) -> void:
		_con[id] = {"n": 0, "faltas": 0, "ola": false, "t": Time.get_ticks_msec()}
		# carregar o mapa num celular pode parar tudo por muitos segundos
		peer.get_peer(id).set_timeout(0, 60000, 90000))
	peer.peer_disconnected.connect(func(id: int) -> void:
		_con.erase(id)
		partida.saiu(id))
	partida = Partida4x4.new() if cfg.modo == "4x4" else PartidaServidor.new()
	partida.cfg = cfg
	partida.rede = self
	add_child(partida)
	var pb := cfg.porta_busca if cfg.porta_busca > 0 else cfg.porta + BuscaRede.SOMA
	if _busca.bind(pb, cfg.endereco) != OK:
		print("AVISO: a busca na rede local ficou desligada (porta %d ocupada)" % pb)
	print("SERVIDOR pronto porta=%d modo=%s participantes=%d carga_ms=%d" % [cfg.porta, cfg.modo, cfg.participantes, Time.get_ticks_msec() - _inicio])

func _physics_process(_delta: float) -> void:
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var de := peer.get_packet_peer()
		var b := peer.get_packet()
		_recebidos += b.size() + 28
		var c: Variant = _con.get(de)
		if c == null:
			continue
		c.n += 1
		if c.n > PACOTES_POR_SEGUNDO or b.size() > Protocolo.MAX_DO_CLIENTE or b.is_empty():
			c.faltas += 1
			_descartados += 1
			if c.faltas > FALTAS_MAX:
				derrubar(de, "excesso de pacotes")
			continue
		if c.has("fila"):
			continue                     # esperando outra pessoa: nada a dizer ainda
		if not c.ola:
			_ola(de, c, b)
		else:
			partida.receber(de, b)

func _ola(de: int, c: Dictionary, b: PackedByteArray) -> void:
	if b[0] != Protocolo.Msg.OLA:
		c.faltas += 20
		return
	var d := Protocolo.ler_dic(b)
	var motivo := ""
	if d.get("versao") != Protocolo.VERSAO:
		motivo = "Versão do jogo diferente da do servidor. Atualize o jogo."
	else:
		var quer := str(d.get("modo", ""))
		if quer != "" and quer != cfg.modo:
			motivo = "Esse servidor é de outro modo de jogo."
		elif not partida.aquecendo and d.get("fila") == true:
			motivo = "Já há uma partida em andamento."
		elif d.get("fila") == true:
			c.fila = d
			c.ola = true
			if not _formar_partida():
				enviar(de, PackedByteArray([Protocolo.Msg.FILA]))
			return
		else:
			motivo = partida.entrar(de, d)
	if motivo != "":
		_recusar(de, motivo)
		return
	c.ola = true
	_formar_partida()

func _recusar(de: int, motivo: String) -> void:
	enviar(de, Protocolo.dic(Protocolo.Msg.RECUSADO, {"motivo": motivo}))
	peer.get_peer(de).peer_disconnect_later()

## Quem procura jogadores espera aqui, fora da sala, até haver gente suficiente.
func _formar_partida() -> bool:
	var fila := _con.keys().filter(func(id: int) -> bool: return _con[id].has("fila"))
	if fila.is_empty() or fila.size() + partida.conectadas() < cfg.minimo_pessoas:
		return false
	for id: int in fila:
		var d: Dictionary = _con[id].fila
		_con[id].erase("fila")
		var motivo := partida.entrar(id, d)
		if motivo != "":
			_recusar(id, motivo)
	return true

func _responder_busca() -> void:
	for i in mini(_busca.get_available_packet_count(), 20):
		var b := _busca.get_packet()
		if b.size() != BuscaRede.TAM_PERGUNTA or not b.get_string_from_ascii().begins_with(BuscaRede.PERGUNTA):
			continue
		_busca.set_dest_address(_busca.get_packet_ip(), _busca.get_packet_port())
		_busca.put_packet(JSON.stringify({"jogo": "crownrush", "porta": cfg.porta, "modo": cfg.modo}).to_utf8_buffer())

func enviar(id: int, b: PackedByteArray, canal := 0) -> void:
	if id == 0 or not _con.has(id):
		return
	peer.set_target_peer(id)
	peer.transfer_channel = canal
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if canal == 0 else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	peer.put_packet(b)
	_enviados += b.size() + 28

func derrubar(id: int, motivo: String) -> void:
	print("DESCONECTADO %d: %s" % [id, motivo])
	if _con.has(id):
		peer.get_peer(id).peer_disconnect_later()

func _process(delta: float) -> void:
	_responder_busca()
	_estado_t += delta
	if _estado_t < 1.0:
		return
	_taxa = [_enviados / _estado_t, _recebidos / _estado_t]
	_enviados = 0
	_recebidos = 0
	_estado_t = 0.0
	for id in _con:
		var c: Dictionary = _con[id]
		c.n = 0
		c.faltas = maxi(c.faltas - 5, 0)
		if not c.ola and Time.get_ticks_msec() - c.t > 10000:
			derrubar(id, "não se apresentou")
	if cfg.estado != "":
		_gravar_estado()
		# o painel pede para fechar: quem está jogando é desligado na hora, sem esperar o tempo acabar
		if FileAccess.file_exists(cfg.estado + ".parar"):
			DirAccess.remove_absolute(cfg.estado + ".parar")
			print("SERVIDOR desligado pelo painel")
			peer.close()
			get_tree().quit(3)
			return
	if "--relatar" in OS.get_cmdline_user_args():
		var n := numeros()
		print("SRV pessoas=%d vivos=%d passo_ms=%.2f pior_ms=%.1f passos_s=%d envia_kBs=%.1f recebe_kBs=%.1f ram_mb=%d descartados=%d partes=%.1f/%.1f/%.1f" % [n.pessoas, n.vivos, n.passo_ms, n.pior_ms, n.passos_s, n.envia / 1024.0, n.recebe / 1024.0, n.ram_mb, n.descartados, partida.partes[0], partida.partes[1], partida.partes[2]])
	partida.pior_ms = 0.0
	if partida.terminou():
		print("SERVIDOR partida encerrada")
		get_tree().quit(0)

var _passo_ant := 0
func numeros() -> Dictionary:
	var passos := partida.passo - _passo_ant
	_passo_ant = partida.passo
	return {"pessoas": partida.conectadas(), "vivos": partida.alive_count, "participantes": cfg.participantes, "passos_s": passos,
		"passo_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, "rede_ms": partida.media_ms, "pior_ms": partida.pior_ms, "envia": _taxa[0], "recebe": _taxa[1],
		"ram_mb": OS.get_static_memory_usage() / 1048576.0, "descartados": _descartados,
		"fase": "sala" if partida.aquecendo else ("fim" if partida.finished else "partida"), "tempo": partida.match_time}

func _gravar_estado() -> void:
	var n := numeros()
	n["porta"] = cfg.porta
	n["modo"] = cfg.modo
	n["quando"] = Time.get_unix_time_from_system()
	var l := []
	for p in partida.pessoas:
		var q := {"nome": p.ator.display_name, "ligado": p.peer != 0, "vivo": p.ator.alive}
		if p.peer != 0 and _con.has(p.peer):
			var e := peer.get_peer(p.peer)
			q["ping"] = e.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
			q["variacao"] = e.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME_VARIANCE)
			q["perda"] = e.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / 65536.0
		l.append(q)
	n["jogadores"] = l
	var f := FileAccess.open(cfg.estado + ".tmp", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(n))
		f.close()
		DirAccess.rename_absolute(cfg.estado + ".tmp", cfg.estado)
