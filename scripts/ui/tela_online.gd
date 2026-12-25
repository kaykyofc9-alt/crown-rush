class_name TelaOnline
extends Control
## Fora do lobby desde a 0.10.9 (JOGAR e 4x4 procuram o servidor sozinhos); guardada para uso futuro.
## Janela "Jogar online": endereço do servidor, andamento da conexão e motivo quando falha.

var _campo: LineEdit
var _aviso: Label
var _botao: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var fundo := ColorRect.new()
	fundo.color = Color(0.02, 0.02, 0.08, 0.7)
	fundo.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(fundo)
	# no alto da tela: o teclado do celular cobre a metade de baixo
	var meio := CenterContainer.new()
	meio.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	meio.offset_top = 70
	add_child(meio)
	var p := Tema.painel(24)
	meio.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(520, 0)
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(Tema.rotulo("JOGAR ONLINE", 30))
	v.add_child(Tema.rotulo("Endereço do servidor", 17, Tema.TEXTO_2, false))
	_campo = LineEdit.new()
	_campo.text = Settings.servidor_online
	_campo.placeholder_text = "endereço:porta"
	_campo.max_length = 120
	_campo.custom_minimum_size = Vector2(0, 54)
	_campo.add_theme_font_size_override("font_size", 22)
	_campo.text_submitted.connect(func(_t: String) -> void: _conectar())
	v.add_child(_campo)
	_aviso = Tema.rotulo(" ", 17, Color(1, 0.82, 0.35), false)
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_aviso)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_botao = Tema.botao("CONECTAR", "ouro", 22)
	_botao.custom_minimum_size = Vector2(250, 60)
	_botao.pressed.connect(_conectar)
	h.add_child(_botao)
	var f := Tema.botao("FECHAR", "escuro", 20)
	f.custom_minimum_size = Vector2(180, 60)
	f.pressed.connect(fechar)
	h.add_child(f)
	Rede.mudou.connect(func(t: String) -> void: _aviso.text = t)
	Rede.falhou.connect(func(t: String) -> void:
		_aviso.text = t
		_botao.disabled = false)
	Rede.comecou.connect(func() -> void: TelaCarregando.iniciar(get_tree(), "res://scenes/partida_online.tscn"))

func _conectar() -> void:
	_campo.release_focus()
	Settings.servidor_online = _campo.text.strip_edges()
	Settings.save_settings()
	_botao.disabled = true
	Rede.conectar(Settings.servidor_online)

func fechar() -> void:
	if not Rede.ativa():
		Rede.sair()
		queue_free()
