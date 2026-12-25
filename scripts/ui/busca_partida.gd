class_name BuscaPartida
extends Control
## JOGAR: procura o servidor e outra pessoa. Achou: partida online (bots completam). Servidor
## desligado, partida já rolando ou ninguém em TEMPO segundos: a mesma partida só com bots,
## neste aparelho (vale para o Battle Royale e para o 4x4).

const TEMPO := 20.0
const SEM_SERVIDOR := 4.0                # s até desistir quando nenhum servidor responde
const POR_ENDERECO := 4000               # ms

var modo := "battle_royale"
var _t := 0.0
var _fila: Array[String] = []            # endereços a tentar
var _tentados := {}
var _tentando := false
var _atual := ""
var _atual_t := 0.0
var _na_fila := false                    # o servidor aceitou: esperando outra pessoa
var _acabou := false
var _tempo: Label
var _aviso: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var fundo := ColorRect.new()
	fundo.color = Color(0.02, 0.02, 0.08, 0.6)
	fundo.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(fundo)
	var meio := CenterContainer.new()
	meio.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(meio)
	var p := Tema.painel(26)
	meio.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(480, 0)
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	for l: Array in [["PROCURANDO JOGADORES" + ("  •  4x4" if modo == "4x4" else ""), 28, Color.WHITE], ["0:00", 46, Tema.AMARELO], ["Procurando o servidor...", 18, Tema.TEXTO_2]]:
		var r := Tema.rotulo(l[0], l[1], l[2])
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(r)
	_tempo = v.get_child(1)
	_aviso = v.get_child(2)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	for x: Array in [["JOGAR COM BOTS", "primario", com_bots], ["CANCELAR", "escuro", cancelar]]:
		var b := Tema.botao(x[0], x[1], 20)
		b.custom_minimum_size = Vector2(230, 58)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(x[2])
		h.add_child(b)
	Rede.falhou.connect(_falhou)
	Rede.comecou.connect(_comecou)
	Rede.na_fila.connect(_esperando)
	var busca := BuscaRede.new()
	busca.achou.connect(func(e: String, m: String) -> void:
		if m == modo:
			_juntar(e, true))
	add_child(busca)
	for e: String in BuscaRede.enderecos(modo):
		_juntar(e)
	if modo == "battle_royale":
		_juntar(Settings.servidor_online)

## O mesmo servidor responde por mais de um caminho (rede local e 127.0.0.1): basta o primeiro.
func _juntar(e: String, primeiro := false) -> void:
	e = e.strip_edges()
	if e == "" or _tentados.has(e) or _fila.has(e):
		return
	if primeiro:
		_fila.push_front(e)
	else:
		_fila.append(e)

func _process(delta: float) -> void:
	if _acabou:
		return
	_t += delta
	_tempo.text = "0:%02d" % int(_t)
	if _t >= TEMPO:
		com_bots()
	elif not _tentando and not _na_fila:
		# meio segundo para a rede de casa responder antes de tentar os endereços de fora
		if not _fila.is_empty() and _t > 0.5:
			var e: String = _fila.pop_front()
			_tentados[e] = true
			_tentando = true
			_atual = e
			_atual_t = _t
			Rede.conectar(e, modo, POR_ENDERECO)
		elif _fila.is_empty() and _t > SEM_SERVIDOR:
			com_bots()

func _esperando() -> void:
	_tentando = false
	_na_fila = true
	_aviso.text = "Servidor ligado. Esperando outro jogador..."

func _falhou(motivo: String) -> void:
	if _acabou:
		return
	print("BUSCA falhou: ", motivo)
	_tentando = false
	_na_fila = false
	if Rede.recusado:
		_aviso.text = motivo
	elif _t - _atual_t > POR_ENDERECO / 1000.0 - 0.5:
		# não respondeu nada: o endereço reserva do mesmo túnel (mesma porta) também não vai
		var porta := _atual.get_slice(":", _atual.get_slice_count(":") - 1)
		_fila = _fila.filter(func(e: String) -> bool: return not e.ends_with(":" + porta))

func _comecou() -> void:
	_acabou = true
	_aviso.text = "Jogador encontrado!"
	TelaCarregando.iniciar(get_tree(), "res://scenes/partida_online.tscn")

func com_bots() -> void:
	if _acabou:
		return
	_acabou = true
	Rede.sair()
	TelaCarregando.iniciar(get_tree(), "res://scenes/partida_4x4.tscn" if modo == "4x4" else "res://scenes/match.tscn")

func cancelar() -> void:
	if _acabou:
		return
	_acabou = true
	Rede.sair()
	queue_free()
