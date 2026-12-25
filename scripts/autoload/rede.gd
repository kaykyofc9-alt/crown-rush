extends Node
## Conexão deste aparelho com um servidor. Sobrevive à troca de cenas: o menu conecta, a
## partida usa. Fora do modo online não faz nada.

signal mudou(texto: String)              # andamento, para a tela
signal falhou(motivo: String)
signal na_fila                           # o servidor está ligado, falta outra pessoa
signal comecou                           # o servidor aceitou: já dá para carregar a partida

enum Estado { FORA, CONECTANDO, ENTRANDO, DENTRO, FILA }

const TENTAR_POR := 8000                 # ms

var estado := Estado.FORA
var inicio := {}                         # o que o servidor mandou ao aceitar
var destino := ""
var partida: Node                        # PartidaCliente
var recebidos := 0
var enviados := 0
var _peer: ENetMultiplayerPeer
var _guardados: Array = []               # chegaram antes de a partida existir
var _desde := 0
var _ficha := ""
var recusado := false                    # a última falha foi resposta do servidor
var _modo := ""
var _tentar_por := TENTAR_POR
var _dns := -1                           # endereço por nome sendo resolvido (sem travar a tela)
var _porta := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	set_process(false)

func ativa() -> bool:
	return estado == Estado.DENTRO

## destino = "endereço:porta" (sem porta: 7350).
## Com "modo", entra na fila: a partida só começa quando houver outra pessoa.
func conectar(p_destino: String, modo := "", tentar_por := TENTAR_POR) -> void:
	sair()
	recusado = false
	_modo = modo
	_tentar_por = tentar_por
	destino = p_destino.strip_edges()
	var host := destino
	var porta := 7350
	var i := destino.rfind(":")
	if i > 0:
		host = destino.left(i)
		porta = destino.substr(i + 1).to_int()
	if host == "" or porta < 1 or porta > 65535:
		falhou.emit("Endereço inválido.")
		return
	if _ficha == "":
		# segredo só desta sessão do jogo: serve para voltar ao mesmo lugar se a conexão cair
		_ficha = Crypto.new().generate_random_bytes(16).hex_encode()
	estado = Estado.CONECTANDO
	_desde = Time.get_ticks_msec()
	set_process(true)
	mudou.emit("Conectando...")
	if host.is_valid_ip_address():
		_abrir(host, porta)
	else:
		_porta = porta
		_dns = IP.resolve_hostname_queue_item(host, IP.TYPE_IPV4)
		if _dns == IP.RESOLVER_INVALID_ID:
			_caiu("Endereço não encontrado.")

func _abrir(host: String, porta: int) -> void:
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(host, porta, Protocolo.CANAIS) != OK:
		_peer = null
		_caiu("Não foi possível abrir a conexão.")

func sair() -> void:
	if _peer:
		if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_peer.get_peer(1).peer_disconnect_now()
		_peer.close()
	_peer = null
	if _dns != -1:
		IP.erase_resolve_item(_dns)
		_dns = -1
	estado = Estado.FORA
	inicio = {}
	partida = null
	_guardados.clear()
	set_process(false)

func enviar(b: PackedByteArray, canal := 0) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_peer.set_target_peer(1)
	_peer.transfer_channel = canal
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if canal == 0 else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	_peer.put_packet(b)
	enviados += b.size() + 28

## A partida terminou de carregar: entrega o que chegou e avisa o servidor.
func pronta(p: Node) -> void:
	partida = p
	enviar(PackedByteArray([Protocolo.Msg.PRONTO]))
	for b: PackedByteArray in _guardados:
		p.receber(b)
	_guardados.clear()

func ping() -> int:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return -1
	return int(_peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))

func _process(_delta: float) -> void:
	if _dns != -1:
		var st_dns := IP.get_resolve_item_status(_dns)
		if st_dns == IP.RESOLVER_STATUS_DONE:
			var ip := IP.get_resolve_item_address(_dns)
			IP.erase_resolve_item(_dns)
			_dns = -1
			_abrir(ip, _porta)
		elif st_dns != IP.RESOLVER_STATUS_WAITING or Time.get_ticks_msec() - _desde > _tentar_por:
			_caiu("Endereço não encontrado.")
		return
	if _peer == null:
		return
	_peer.poll()
	var st := _peer.get_connection_status()
	if st == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_caiu("A conexão com o servidor caiu." if estado == Estado.DENTRO else "O servidor não respondeu.")
		return
	if estado == Estado.CONECTANDO and st == MultiplayerPeer.CONNECTION_CONNECTED:
		estado = Estado.ENTRANDO
		_peer.get_peer(1).set_timeout(0, 60000, 90000)
		enviar(Protocolo.dic(Protocolo.Msg.OLA, {"versao": Protocolo.VERSAO, "nome": Perfil.nome, "personagem": Perfil.personagem, "ficha": _ficha, "modo": _modo, "fila": _modo != ""}))
		mudou.emit("Entrando na sala...")
	if estado in [Estado.CONECTANDO, Estado.ENTRANDO] and Time.get_ticks_msec() - _desde > _tentar_por:
		_caiu("O servidor não respondeu.")
		return
	while _peer != null and _peer.get_available_packet_count() > 0:
		var b := _peer.get_packet()
		recebidos += b.size() + 28
		if not b.is_empty():
			_chegou(b)

func _chegou(b: PackedByteArray) -> void:
	match b[0]:
		Protocolo.Msg.FILA:
			if estado == Estado.ENTRANDO:
				estado = Estado.FILA
				na_fila.emit()
		Protocolo.Msg.RECUSADO:
			recusado = true
			_caiu(str(Protocolo.ler_dic(b).get("motivo", "O servidor recusou a entrada.")))
		Protocolo.Msg.INICIO:
			inicio = Protocolo.ler_dic(b)
			estado = Estado.DENTRO
			comecou.emit()
		_:
			if partida != null:
				partida.receber(b)
			elif b[0] != Protocolo.Msg.FOTO and b[0] != Protocolo.Msg.TIRO and _guardados.size() < 2000:
				_guardados.append(b)

func _caiu(motivo: String) -> void:
	var p := partida
	sair()
	if is_instance_valid(p):
		p.conexao_caiu(motivo)
	falhou.emit(motivo)
