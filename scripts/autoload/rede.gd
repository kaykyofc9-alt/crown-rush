extends Node
## Conexão deste aparelho com um servidor. Sobrevive à troca de cenas: o menu conecta, a
## partida usa. Fora do modo online não faz nada.

signal mudou(texto: String)              # andamento, para a tela
signal falhou(motivo: String)
signal comecou                           # o servidor aceitou: já dá para carregar a partida

enum Estado { FORA, CONECTANDO, ENTRANDO, DENTRO }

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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	set_process(false)

func ativa() -> bool:
	return estado == Estado.DENTRO

## destino = "endereço:porta" (sem porta: 7350).
func conectar(p_destino: String) -> void:
	sair()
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
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(host, porta, Protocolo.CANAIS) != OK:
		_peer = null
		falhou.emit("Não foi possível abrir a conexão.")
		return
	estado = Estado.CONECTANDO
	_desde = Time.get_ticks_msec()
	set_process(true)
	mudou.emit("Conectando...")

func sair() -> void:
	if _peer:
		if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_peer.get_peer(1).peer_disconnect_now()
		_peer.close()
	_peer = null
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
		enviar(Protocolo.dic(Protocolo.Msg.OLA, {"versao": Protocolo.VERSAO, "nome": Perfil.nome, "personagem": Perfil.personagem, "ficha": _ficha}))
		mudou.emit("Entrando na sala...")
	if estado in [Estado.CONECTANDO, Estado.ENTRANDO] and Time.get_ticks_msec() - _desde > TENTAR_POR:
		_caiu("O servidor não respondeu.")
		return
	while _peer != null and _peer.get_available_packet_count() > 0:
		var b := _peer.get_packet()
		recebidos += b.size() + 28
		if not b.is_empty():
			_chegou(b)

func _chegou(b: PackedByteArray) -> void:
	match b[0]:
		Protocolo.Msg.RECUSADO:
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
