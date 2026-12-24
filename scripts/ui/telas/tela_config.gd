extends TelaBase
## Configurações: Geral, Controles (sensibilidade por mira), HUD (editor dos botões de toque),
## Gráficos, Som e Conta. Tudo é aplicado na hora e salvo em user://crown_settings.cfg.

var _lista: VBoxContainer

func titulo_tela() -> String:
	return "CONFIGURAÇÕES"

func categorias() -> Array:
	return [["geral", "GERAL", "engrenagem"], ["controles", "CONTROLES", "controle"], ["hud", "HUD", "hud"],
		["graficos", "GRÁFICOS", "monitor"], ["som", "SOM", "som"], ["conta", "CONTA", "pessoa"]]

func _categoria(id: String) -> void:
	lobby.mostrar_personagem(false)
	if id == "hud":
		_editor_hud()
		return
	var p := Tema.painel(18)
	p.anchor_right = 0.78
	p.anchor_bottom = 1.0
	conteudo.add_child(p)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(scroll)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 10)
	scroll.add_child(_lista)
	match id:
		"geral": _geral()
		"controles": _controles()
		"graficos": _graficos()
		"som": _som()
		"conta": _conta()

func _salvar() -> void:
	Settings.save_settings()
	Settings.apply()

func _linha(rotulo: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var l := Tema.rotulo(rotulo, 18, Color.WHITE, false)
	l.custom_minimum_size = Vector2(300, 0)
	h.add_child(l)
	_lista.add_child(h)
	return h

func _secao(t: String) -> void:
	_lista.add_child(Tema.rotulo(t, 16, Tema.AMARELO))

func _chave(rotulo: String, prop: String) -> void:
	var h := _linha(rotulo)
	var c := CheckButton.new()
	c.focus_mode = Control.FOCUS_NONE
	c.button_pressed = bool(Settings.get(prop))
	c.toggled.connect(func(v: bool) -> void:
		Settings.set(prop, v)
		Sfx.play("ui")
		_salvar())
	h.add_child(c)

func _deslizante(rotulo: String, prop: String, minimo: float, maximo: float, passo: float, formato := "%.2f", escala := 1.0) -> void:
	var h := _linha(rotulo)
	var s := HSlider.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = passo
	s.value = float(Settings.get(prop))
	s.custom_minimum_size = Vector2(300, 28)
	s.focus_mode = Control.FOCUS_NONE
	h.add_child(s)
	var v := Tema.rotulo(formato % (s.value * escala), 18, Tema.AMARELO, false)
	v.custom_minimum_size = Vector2(70, 0)
	h.add_child(v)
	s.value_changed.connect(func(x: float) -> void:
		Settings.set(prop, x)
		v.text = formato % (x * escala)
		_salvar())

## Botões segmentados (escolha única).
func _opcoes(rotulo: String, nomes: Array, atual: int, ao_mudar: Callable) -> void:
	var h := _linha(rotulo)
	var grupo := []
	for i in nomes.size():
		var b := Tema.botao(str(nomes[i]), "aba", 16)
		b.custom_minimum_size = Vector2(84, 36)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		Tema.selecionar(b, i == atual)
		grupo.append(b)
		var idx := i
		b.pressed.connect(func() -> void:
			for j in grupo.size():
				Tema.selecionar(grupo[j], j == idx)
			ao_mudar.call(idx)
			_salvar())
		h.add_child(b)

func _nota(t: String) -> void:
	var l := Tema.rotulo(t, 14, Tema.TEXTO_2, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(700, 0)
	_lista.add_child(l)

# ---------------------------------------------------------------- abas
const MODOS_ASSIST := ["Padrão", "Precisão", "Controle total"]
func _geral() -> void:
	_opcoes("Idioma", ["Português (BR)"], 0, func(_i: int) -> void: pass)
	_nota("Outros idiomas chegam em atualizações futuras.")
	_secao("COMBATE")
	_secao("ASSISTÊNCIA DE MIRA")
	_opcoes("No toque", MODOS_ASSIST, Settings.assist_toque, func(i: int) -> void: Settings.assist_toque = i)
	_opcoes("No mouse", MODOS_ASSIST, Settings.assist_mouse, func(i: int) -> void: Settings.assist_mouse = i)
	_nota("Padrão: segure o tiro e a mira gruda no peito de quem você já está mirando; puxe para cima para acertar a capa. Precisão: metade da força. Controle total: sem ajuda. Snipers e a mira 8x são sempre manuais.")
	_secao("CÂMERA E COMBATE")
	_opcoes("Curva da câmera", ["Linear", "Exponencial"], Settings.curva_mira, func(i: int) -> void: Settings.curva_mira = i)
	_nota("Linear: o dedo/mouse move a câmera do jeito que vier (bom para acompanhar de perto). Exponencial: movimentos pequenos ficam mais suaves (microajustes de longe) e os grandes, rápidos.")
	_chave("Mira por giroscópio", "giroscopio")
	_opcoes("Giroscópio ativo", ["Sempre", "Só mirando"], Settings.giro_quando, func(i: int) -> void: Settings.giro_quando = i)
	_deslizante("Sensibilidade do giroscópio", "sens_giro", 0.2, 3.0, 0.05)
	_nota("Com o giroscópio ligado, inclinar o celular gira a câmera e a mira assistida fica desligada. Dica: atirar sem mirar (escopeta e SMG) mantém a velocidade máxima; mirar deixa você mais lento e mais preciso. Mirar parado por um instante fecha a mira e o 1º tiro vai no centro.")
	_chave("Exibir números de dano", "exibir_dano")
	_chave("Efeitos de abate", "efeitos_abate")
	_chave("Medalhas de abate", "medalhas_abate")
	_deslizante("Intensidade das medalhas", "intensidade_medalha", 0.0, 1.0, 0.1)
	_secao("SISTEMA")
	_chave("Vibração", "vibracao")
	_chave("Notificações na partida", "notificacoes")
	_chave("Mostrar FPS", "show_fps")
	_chave("Controles de toque no PC", "force_touch")
	var h := _linha("Registro de diagnóstico")
	var b := Button.new()
	b.text = "COPIAR"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(Diagnostico.texto_atual())
		b.text = "COPIADO!"
		Sfx.play("ui"))
	h.add_child(b)
	_nota("Copia o registro desta sessão (FPS, fases, câmera, erros) para colar e enviar ao desenvolvedor.")

func _controles() -> void:
	_secao("SENSIBILIDADE")
	_deslizante("Geral", "sensitivity", 0.2, 3.0, 0.05)
	_deslizante("Mira (multiplicador)", "aim_sensitivity", 0.2, 1.5, 0.05)
	_deslizante("Ponto vermelho / holográfica", "sens_ponto", 0.1, 2.0, 0.05)
	_deslizante("Mira 2x", "sens_2x", 0.1, 2.0, 0.05)
	_deslizante("Mira 4x", "sens_4x", 0.1, 2.0, 0.05)
	_deslizante("Sniper (8x)", "sens_sniper", 0.1, 2.0, 0.05)
	_deslizante("Câmera livre (queda/balão)", "sens_livre", 0.2, 2.5, 0.05)
	_secao("MAPA")
	_opcoes("Minimapa", ["Norte para cima", "Gira com a câmera"], int(Settings.mapa_rotativo), func(i: int) -> void: Settings.mapa_rotativo = i == 1)
	_chave("Feixe de luz no destino marcado", "feixe_marcacao")
	_tecla_mapa()
	_nota("Tamanho, posição e transparência do minimapa: aba HUD. No celular, toque no minimapa para abrir o mapa.")
	_secao("CÂMERA")
	_deslizante("Distância da câmera", "dist_camera", 0.6, 1.4, 0.05)
	_nota("Menor = câmera mais perto do personagem. Vale na hora.")
	_nota("As sensibilidades de mira multiplicam a sensibilidade geral quando você mira com o zoom correspondente.")

const TECLAS_USADAS := [KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_G, KEY_V, KEY_B, KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ESCAPE, KEY_TAB, KEY_I]
## Escolher a tecla do mapa: clicar no botão e apertar a tecla nova.
func _tecla_mapa() -> void:
	var h := _linha("Tecla para abrir o mapa (PC)")
	var b := Tema.botao(OS.get_keycode_string(Settings.tecla_mapa), "aba", 16)
	b.custom_minimum_size = Vector2(160, 36)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_CLICK
	b.toggled.connect(func(on: bool) -> void:
		b.text = "APERTE A TECLA" if on else OS.get_keycode_string(Settings.tecla_mapa))
	b.gui_input.connect(func(e: InputEvent) -> void:
		if not b.button_pressed or not e is InputEventKey or not e.pressed or e.echo:
			return
		b.accept_event()
		var t: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		if t in TECLAS_USADAS or _tecla_ocupada(t):
			if t != KEY_ESCAPE:
				lobby.mostrar_toast("Essa tecla já tem outra função.")
		else:
			Settings.tecla_mapa = t
			Settings.aplicar_tecla_mapa()
			_salvar()
		b.button_pressed = false)
	h.add_child(b)

func _tecla_ocupada(t: int) -> bool:
	for a in InputMap.get_actions():
		if a != "mapa" and not a.begins_with("ui_"):
			for ev in InputMap.action_get_events(a):
				if ev is InputEventKey and ev.physical_keycode == t:
					return true
	return false

func _graficos() -> void:
	_opcoes("Qualidade", ["Baixa", "Média", "Alta", "Ultra"], Settings.quality, func(i: int) -> void:
		Settings.quality = i
		Settings.render_scale = [0.7, 0.85, 0.95, 1.0][i]
		Settings.sombras = i >= 1
		Settings.antialias = i >= 2
		Settings.vegetacao = -1
		Settings.grama = -1
		Settings.efeitos = i >= 1
		escolher("graficos"))
	var fps := [30, 45, 60, 90, 120]
	_opcoes("Limite de FPS", fps, maxi(fps.find(Settings.fps_limit), 0), func(i: int) -> void: Settings.fps_limit = fps[i])
	_secao("AVANÇADO")
	_chave("Sombras", "sombras")
	_chave("Antisserrilhado", "antialias")
	_chave("Efeitos (impactos e faíscas)", "efeitos")
	_deslizante("Distância de visão", "distancia", 0.6, 1.0, 0.05)
	_deslizante("Escala de renderização", "render_scale", 0.5, 1.0, 0.05)
	_opcoes("Vegetação", ["Auto", "Baixa", "Média", "Alta", "Ultra"], Settings.vegetacao + 1, func(i: int) -> void: Settings.vegetacao = i - 1)
	_opcoes("Árvores", ["Novas", "Clássicas"], 0 if Settings.versao_arvores == 2 else 1, func(i: int) -> void: Settings.versao_arvores = 2 - i)
	_opcoes("Grama", ["Auto", "Baixa", "Média", "Alta", "Ultra"], Settings.grama + 1, func(i: int) -> void: Settings.grama = i - 1)
	_chave("Grama automática (reduz se o FPS cair)", "grama_auto")
	_nota("Sombras, distância, vegetação e árvores valem a partir da próxima partida. A grama muda na hora.")

func _som() -> void:
	_deslizante("Volume geral", "master_volume", 0.0, 1.0, 0.05)
	_chave("Música", "musica_ligada")
	_deslizante("Volume das músicas", "vol_musica", 0.0, 1.0, 0.05)
	_deslizante("Música do lobby", "vol_musica_lobby", 0.0, 1.0, 0.05)
	_deslizante("Música de vitória", "vol_musica_vitoria", 0.0, 1.0, 0.05)
	_deslizante("Efeitos", "vol_efeitos", 0.0, 1.0, 0.05)
	_deslizante("Interface", "vol_ui", 0.0, 1.0, 0.05)
	_chave("Narrador de abates", "narrador")
	_deslizante("Volume do narrador", "vol_narrador", 0.0, 1.0, 0.05)
	_deslizante("Som de abate", "vol_abate", 0.0, 1.0, 0.05)
	_chave("Anunciar o First Blood dos outros", "first_blood_global")
	_nota("Chat de voz e microfone chegam com o modo online.")

func _conta() -> void:
	var h := _linha("Nome no jogo")
	var e := LineEdit.new()
	e.text = Perfil.nome
	e.max_length = 16
	e.custom_minimum_size = Vector2(300, 40)
	h.add_child(e)
	var ok := Tema.botao("SALVAR", "primario", 16)
	ok.pressed.connect(func() -> void:
		var n := e.text.strip_edges()
		if n.length() < 3:
			lobby.mostrar_toast("O nome precisa de pelo menos 3 letras.")
			return
		Perfil.nome = n
		Perfil.salvar()
		lobby.mostrar_toast("Nome salvo!"))
	h.add_child(ok)
	_secao("PROGRESSO")
	_nota("Nível %d • %d partidas • %d vitórias • %d abates" % [Perfil.nivel, Perfil.stats.partidas, Perfil.stats.vitorias, Perfil.stats.abates])
	_nota("O progresso fica salvo neste aparelho. Login e nuvem chegam com o modo online.")

# ---------------------------------------------------------------- editor de HUD
var _edit_sel := ""
var _edit_layout := {}
var _tela_hud: Control
var _sl_tam: HSlider
var _sl_alfa: HSlider

func _editor_hud() -> void:
	_edit_layout = TouchControls.layout_padrao()
	for nome in Settings.hud_layout:
		if _edit_layout.has(nome):
			var o: Dictionary = Settings.hud_layout[nome]
			_edit_layout[nome].pos = o.get("pos", _edit_layout[nome].pos)
			_edit_layout[nome].esc = float(o.get("esc", 1.0))
			_edit_layout[nome].alfa = float(o.get("alfa", 1.0))
	var v := VBoxContainer.new()
	v.anchor_right = 1.0
	v.anchor_bottom = 1.0
	v.add_theme_constant_override("separation", 8)
	conteudo.add_child(v)
	var dica := Tema.rotulo("Arraste os botões. Toque em um botão para ajustar tamanho e transparência.", 15, Tema.TEXTO_2, false)
	v.add_child(dica)
	var moldura := PanelContainer.new()
	moldura.add_theme_stylebox_override("panel", Tema.caixa(Color(0.12, 0.14, 0.2, 0.9), 6, 2, Color(1, 1, 1, 0.3)))
	moldura.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(moldura)
	_tela_hud = _PreviaHud.new()
	_tela_hud.editor = self
	_tela_hud.clip_contents = true
	moldura.add_child(_tela_hud)
	var barra := HBoxContainer.new()
	barra.add_theme_constant_override("separation", 12)
	v.add_child(barra)
	barra.add_child(Tema.rotulo("TAMANHO", 15, Tema.AMARELO))
	_sl_tam = HSlider.new()
	_sl_tam.min_value = 0.6
	_sl_tam.max_value = 1.6
	_sl_tam.step = 0.05
	_sl_tam.custom_minimum_size = Vector2(180, 28)
	_sl_tam.value_changed.connect(func(x: float) -> void:
		if _edit_sel != "":
			_edit_layout[_edit_sel].esc = x
			_tela_hud.queue_redraw())
	barra.add_child(_sl_tam)
	barra.add_child(Tema.rotulo("TRANSPARÊNCIA", 15, Tema.AMARELO))
	_sl_alfa = HSlider.new()
	_sl_alfa.min_value = 0.2
	_sl_alfa.max_value = 1.0
	_sl_alfa.step = 0.05
	_sl_alfa.custom_minimum_size = Vector2(180, 28)
	_sl_alfa.value_changed.connect(func(x: float) -> void:
		if _edit_sel != "":
			_edit_layout[_edit_sel].alfa = x
			_tela_hud.queue_redraw())
	barra.add_child(_sl_alfa)
	var restaurar := Tema.botao("RESTAURAR", "escuro", 16)
	restaurar.pressed.connect(func() -> void:
		Settings.hud_layout = {}
		_salvar()
		lobby.mostrar_toast("Layout padrão restaurado.")
		escolher("hud"))
	barra.add_child(restaurar)
	var salvar := Tema.botao("SALVAR", "primario", 16)
	salvar.pressed.connect(_salvar_hud)
	barra.add_child(salvar)
	_selecionar_botao("")

func _selecionar_botao(nome: String) -> void:
	_edit_sel = nome
	var on := nome != ""
	_sl_tam.editable = on
	_sl_alfa.editable = on
	if on:
		_sl_tam.set_value_no_signal(float(_edit_layout[nome].get("esc", 1.0)))
		_sl_alfa.set_value_no_signal(float(_edit_layout[nome].get("alfa", 1.0)))
	_tela_hud.queue_redraw()

func _salvar_hud() -> void:
	var padrao := TouchControls.layout_padrao()
	var out := {}
	for nome in TouchControls.EDITAVEIS:
		var b: Dictionary = _edit_layout[nome]
		var mudou: bool = not (b.pos as Vector2).is_equal_approx(padrao[nome].pos) or absf(float(b.get("esc", 1.0)) - 1.0) > 0.01 or absf(float(b.get("alfa", 1.0)) - 1.0) > 0.01
		if mudou:
			out[nome] = {"pos": b.pos, "esc": float(b.get("esc", 1.0)), "alfa": float(b.get("alfa", 1.0))}
	Settings.hud_layout = out
	_salvar()
	lobby.mostrar_toast("Layout do HUD salvo!")

## Prévia da tela de jogo (proporção 16:9) com os botões arrastáveis.
class _PreviaHud extends Control:
	var editor
	var _arrasta := ""
	func _escala() -> float:
		return minf(size.x / 1280.0, size.y / 720.0)
	func _area() -> Rect2:
		var k := _escala()
		var t := Vector2(1280, 720) * k
		return Rect2((size - t) * 0.5, t)
	func _centro(b: Dictionary) -> Vector2:
		var a := _area()
		var an: Vector2 = b.anchor
		return a.position + Vector2(an.x * a.size.x, an.y * a.size.y) + (b.pos as Vector2) * _escala()
	func _draw() -> void:
		var a := _area()
		draw_rect(a, Color(0.25, 0.35, 0.3, 0.6))
		var k := _escala()
		# joystick fixo (referência)
		draw_circle(a.position + Vector2(142, 720 - 171) * k, 92 * k, Color(1, 1, 1, 0.12))
		for nome in TouchControls.EDITAVEIS:
			var b: Dictionary = editor._edit_layout[nome]
			var c := _centro(b)
			var r: float = float(b.r) * float(b.get("esc", 1.0)) * k
			var al: float = float(b.get("alfa", 1.0))
			TouchControls.desenhar_botao(self, nome, b.label, c, r, al, false)
			if nome == editor._edit_sel:
				draw_arc(c, r + 2.0, 0, TAU, 40, Tema.AMARELO, 3.0)
	func _gui_input(e: InputEvent) -> void:
		var pos := Vector2.ZERO
		var press := false
		var solta := false
		var move := false
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			pos = e.position
			press = e.pressed
			solta = not e.pressed
		elif e is InputEventScreenTouch:
			pos = e.position
			press = e.pressed
			solta = not e.pressed
		elif e is InputEventMouseMotion or e is InputEventScreenDrag:
			pos = e.position
			move = true
		if press:
			_arrasta = ""
			for nome in TouchControls.EDITAVEIS:
				var b: Dictionary = editor._edit_layout[nome]
				if pos.distance_to(_centro(b)) <= float(b.r) * float(b.get("esc", 1.0)) * _escala() * 1.1:
					_arrasta = nome
			editor._selecionar_botao(_arrasta)
		elif solta:
			_arrasta = ""
		elif move and _arrasta != "":
			var b: Dictionary = editor._edit_layout[_arrasta]
			var a := _area()
			var an: Vector2 = b.anchor
			var p := pos.clamp(a.position, a.end)
			b.pos = (p - a.position - Vector2(an.x * a.size.x, an.y * a.size.y)) / _escala()
			queue_redraw()
		accept_event()
