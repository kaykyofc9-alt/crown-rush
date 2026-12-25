class_name BuscaRede
extends Node
## Acha servidores: (1) na mesma rede Wi-Fi, perguntando a todos por UDP; (2) na lista
## config/servidores.json, que o jogo atualiza da página do projeto (trocar o endereço do
## servidor não exige APK novo).

const PORTAS := [7360, 7361]             # portas de jogo + SOMA
const SOMA := 10
const PERGUNTA := "CROWNRUSH?"
const TAM_PERGUNTA := 160                # a resposta nunca é maior que a pergunta
const LISTA := "res://config/servidores.json"
const LISTA_ATUAL := "https://raw.githubusercontent.com/kaykyofc9-alt/crown-rush/main/config/servidores.json"

static var lista := {}                   # modo -> [endereço:porta]

signal achou(endereco: String, modo: String)

var _udp := PacketPeerUDP.new()
var _repetir := 0.0

static func enderecos(modo: String) -> Array:
	if lista.is_empty():
		lista = _limpar((load(LISTA) as JSON).data)
	return lista.get(modo, [])

static func _limpar(d: Variant) -> Dictionary:
	var out := {"battle_royale": [], "4x4": []}
	if d is Dictionary:
		for m: String in out:
			if d.get(m) is Array:
				for e: Variant in (d[m] as Array).slice(0, 4):
					if e is String and e.length() > 3 and e.length() < 120:
						out[m].append(e)
	return out

## Chamado pelo lobby: busca a lista nova sem segurar nada. Sem internet fica a que veio no jogo.
static func atualizar_lista(pai: Node) -> void:
	var h := HTTPRequest.new()
	h.timeout = 8.0
	h.body_size_limit = 8192
	pai.add_child(h)
	h.request_completed.connect(func(r: int, cod: int, _c: PackedStringArray, b: PackedByteArray) -> void:
		if r == HTTPRequest.RESULT_SUCCESS and cod == 200:
			var j := JSON.new()
			if j.parse(b.get_string_from_utf8()) == OK:
				lista = _limpar(j.data)
		h.queue_free())
	if h.request(LISTA_ATUAL) != OK:
		h.queue_free()

func _ready() -> void:
	_udp.set_broadcast_enabled(true)
	if _udp.bind(0, "0.0.0.0") != OK:
		set_process(false)

func _perguntar() -> void:
	var b := PERGUNTA.to_utf8_buffer()
	b.resize(TAM_PERGUNTA)
	var alvos := ["255.255.255.255", "127.0.0.1"]
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			alvos.append(ip.left(ip.rfind(".")) + ".255")
	for a: String in alvos:
		for p: int in PORTAS:
			_udp.set_dest_address(a, p)
			_udp.put_packet(b)

func _process(delta: float) -> void:
	_repetir -= delta
	if _repetir <= 0.0:
		_repetir = 0.6
		_perguntar()
	while _udp.get_available_packet_count() > 0:
		var b := _udp.get_packet()
		var j := JSON.new()
		if b.size() > TAM_PERGUNTA or j.parse(b.get_string_from_utf8()) != OK or not j.data is Dictionary:
			continue
		var d: Dictionary = j.data
		if d.get("jogo") == "crownrush" and d.get("porta") is float and d.get("modo") is String:
			achou.emit("%s:%d" % [_udp.get_packet_ip(), int(d.porta)], d.modo)

func _exit_tree() -> void:
	_udp.close()
