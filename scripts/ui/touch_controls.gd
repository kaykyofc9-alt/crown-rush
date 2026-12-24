class_name TouchControls
extends Control
## Controles de toque com multitoque próprio (não depende de Buttons):
## joystick flutuante à esquerda, arrastar à direita para olhar, e botões.
## Arrastar o dedo em cima do botão de tiro também gira a câmera.

const REF_H := 720.0

var _scale := 1.0
var _buttons := {}          # nome -> {pos: Vector2 (relativo), r: float, label: String, anchor: Vector2, visible: bool}
var _down := {}             # nome -> índice do dedo
var _pressed_pulse := {}    # nome -> true no frame em que foi tocado
var _joy_finger := -1
var _joy_center := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _look_fingers := {}     # índice -> última posição
var _look_accum := Vector2.ZERO
var context_swap := ""      # texto do botão Trocar (vazio = escondido)
var in_ship := false
var dirigindo := false       # no veículo: mostra o botão de olhar para trás
var construindo := false     # modo construir: mostra os botões das peças
var tem_escudo := false      # pegou o Núcleo de Escudo: mostra os 3 botões de escudo
var escudo_ligado := 0       # tipo ligado (destaca o botão)
## Na água: some o que é de combate e aparecem o drone e o kit (os únicos que valem).
var na_agua := false
var nadando := false
var tem_drone := false
var tem_kit := false
const DE_COMBATE := ["fire", "aim", "weapon", "reload", "slot_m", "prone", "slide"]
var pode_mochila := false    # no chão e vivo: mostra o botão da mochila
var sprint_lock := false     # botão CORRER: corrida travada (anda para frente sozinho)
var font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	_buttons = layout_padrao()
	# ajustes do editor de HUD (Configurações > HUD): posição, tamanho e transparência
	for nome in Settings.hud_layout:
		if _buttons.has(nome):
			var o: Dictionary = Settings.hud_layout[nome]
			_buttons[nome].pos = o.get("pos", _buttons[nome].pos)
			_buttons[nome].r = float(_buttons[nome].r) * float(o.get("esc", 1.0))
			_buttons[nome].alfa = float(o.get("alfa", 1.0))

## Botões que o jogador pode mover no editor de HUD.
const EDITAVEIS := ["sprint", "fire", "aim", "weapon", "crouch", "jump", "reload", "slot_m", "prone", "slide", "olho", "tras", "mochila", "e_guard", "e_bastion", "e_dome", "a_drone", "a_kit", "folego", "medalha", "minimapa"]
## Centro da medalha de abate (a partir do meio do topo), longe da mira.
const MEDALHA_POS := Vector2(0, 122)
## Centro do minimapa (a partir do canto superior direito).
const MINIMAPA_POS := Vector2(-114.5, 114.5)

## Arte dos botões (recortada da referência de HUD do projeto). Sem arte: base vazia + ícone.
const ARTE := {"sprint": "correr", "fire": "fogo", "aim": "mira", "weapon": "trocar", "crouch": "agachar",
	"jump": "pular", "reload": "recarregar", "slot_m": "picareta", "prone": "deitar"}
static var _texturas := {}

static func textura(nome: String) -> Texture2D:
	if not _texturas.has(nome):
		var caminho := "res://assets/ui/hud/%s.png" % nome
		_texturas[nome] = load(caminho) if ResourceLoader.exists(caminho) else null
	return _texturas[nome]

## Desenha um botão no estilo da referência (usado também pelo editor de HUD).
static func desenhar_botao(ci: CanvasItem, nome: String, label: String, c: Vector2, r: float, alfa: float, ativo: bool) -> void:
	var arte: String = ARTE.get(nome, "")
	var tex := textura(arte) if arte != "" else textura("vazio")
	var mod := Color(1, 1, 1, alfa) if not ativo else Color(1.0, 0.85, 0.45, alfa)
	if tex:
		ci.draw_texture_rect(tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, mod)
		if arte == "":
			Icones.desenhar(ci, label, c, r * 0.6, Color(1, 1, 1, alfa))
	else:
		ci.draw_circle(c, r, Color(0.45, 0.46, 0.48, 0.8 * alfa))
		ci.draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.85 * alfa), 3)
		Icones.desenhar(ci, label, c, r * 0.62, Color(1, 1, 1, alfa))

## Posições em pixels de uma tela 1280×720, a partir do canto indicado (anchor).
## Layout: joystick fixo à esquerda com CORRER acima; ações em arco à direita;
## barra de itens embaixo no centro (tocar = equipar/usar).
static func layout_padrao() -> Dictionary:
	var d := {}
	var add := func(name: String, pos: Vector2, r: float, label: String, anchor: Vector2) -> void:
		d[name] = {"pos": pos, "r": r, "label": label, "anchor": anchor, "alfa": 1.0}
	add.call("sprint", Vector2(115, -318), 44, "correr", Vector2(0, 1))
	add.call("fire", Vector2(-174, -186), 64, "fogo", Vector2(1, 1))
	add.call("aim", Vector2(-258, -278), 38, "mira", Vector2(1, 1))
	add.call("weapon", Vector2(-272, -362), 30, "trocar", Vector2(1, 1))
	add.call("crouch", Vector2(-60, -278), 42, "agachar", Vector2(1, 1))
	add.call("jump", Vector2(-52, -172), 40, "pular", Vector2(1, 1))
	add.call("reload", Vector2(-308, -171), 36, "recarregar", Vector2(1, 1))
	add.call("slot_m", Vector2(-258, -78), 40, "picareta", Vector2(1, 1))
	add.call("prone", Vector2(-70, -69), 40, "deitar", Vector2(1, 1))
	add.call("slide", Vector2(-164, -50), 34, "deslizar", Vector2(1, 1))
	# olho livre: segurar e arrastar gira só a câmera; ao soltar, ela volta
	add.call("olho", Vector2(-330, 190), 25, "olho", Vector2(1, 0))
	add.call("tras", Vector2(-100, -380), 30, "retrovisor", Vector2(1, 1))
	add.call("swap", Vector2(0, -175), 40, "TROCAR", Vector2(0.5, 1))
	add.call("construir", Vector2(-350, -280), 32, "construir", Vector2(1, 1))
	add.call("b_parede", Vector2(-420, -215), 30, "parede", Vector2(1, 1))
	add.call("b_rampa", Vector2(-450, -150), 30, "rampa", Vector2(1, 1))
	add.call("b_piso", Vector2(-440, -85), 30, "piso", Vector2(1, 1))
	add.call("b_mat", Vector2(-370, -120), 26, "material", Vector2(1, 1))
	add.call("eject", Vector2(-174, -186), 80, "SALTAR", Vector2(1, 1))
	# escudos (só com o Núcleo de Escudo): coluna acima do botão de correr
	add.call("e_guard", Vector2(48, -410), 28, "escudo_guard", Vector2(0, 1))
	add.call("e_bastion", Vector2(115, -440), 28, "escudo_bastion", Vector2(0, 1))
	add.call("e_dome", Vector2(182, -410), 28, "escudo_dome", Vector2(0, 1))
	add.call("mochila", Vector2(280, -58), 30, "mochila", Vector2(0.5, 1))
	# na água: drone de emergência e kit médico no lugar do tiro
	add.call("a_drone", Vector2(-174, -186), 58, "drone", Vector2(1, 1))
	add.call("a_kit", Vector2(-290, -130), 46, "kit", Vector2(1, 1))
	# barra de fôlego (só desenhada pelo HUD; aqui para o editor poder mover)
	add.call("folego", Vector2(22, -11), 14, "folego", Vector2(0, 1))
	add.call("minimapa", MINIMAPA_POS, 102.5, "mapa", Vector2(1, 0))
	add.call("medalha", MEDALHA_POS, 50, "caveira", Vector2(0.5, 0))
	# barra de itens (6 casas de 76 px, centrada)
	for i in 6:
		add.call("hot%d" % i, Vector2(-200 + i * 80, -58), 38, "", Vector2(0.5, 1))
	return d

func _btn_center(b: Dictionary) -> Vector2:
	var s := get_viewport_rect().size
	var a: Vector2 = b.anchor
	return Vector2(a.x * s.x, a.y * s.y) + b.pos * _scale

## Mochila aberta: só o joystick e o CORRER continuam valendo (o resto fica atrás do painel).
var mochila_aberta := false

## Mapa grande aberto: solta tudo; quem já estava andando ou com o CORRER travado continua.
func abrir_mapa(on: bool) -> void:
	abrir_mochila(on)

func abrir_mochila(on: bool) -> void:
	mochila_aberta = on
	_look_fingers.clear()
	_look_accum = Vector2.ZERO
	_pressed_pulse.clear()
	for k in _down.keys():
		if k != "sprint":
			_down.erase(k)

func _is_visible(name: String) -> bool:
	if mochila_aberta:
		return name == "sprint" and not in_ship
	if in_ship:
		return name == "eject"
	if name == "eject" or name == "folego" or name == "medalha" or name == "minimapa":
		return false
	if name == "swap":
		return context_swap != ""
	if name == "tras":
		return dirigindo
	if name == "mochila":
		return not dirigindo and pode_mochila
	if name.begins_with("a_"):
		return na_agua and not dirigindo and (tem_drone if name == "a_drone" else tem_kit)
	if na_agua and name in DE_COMBATE:
		return false
	if name.begins_with("e_") and na_agua:
		return false
	if name.begins_with("e_"):
		return tem_escudo and not dirigindo
	if name == "construir" or name.begins_with("b_"):
		if not DestruicaoDados.CONSTRUCAO_ATIVA:
			return false
	if name.begins_with("b_"):
		return construindo
	return true

func _hit_button(p: Vector2) -> String:
	for name in _buttons:
		if not _is_visible(name):
			continue
		var b: Dictionary = _buttons[name]
		if p.distance_to(_btn_center(b)) <= b.r * _scale * 1.15:
			return name
	return ""

func _input(event: InputEvent) -> void:
	if not visible:
		return
	_scale = get_viewport_rect().size.y / REF_H
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if Minimapa.quadro(get_viewport_rect().size).has_point(p):
				return   # é do minimapa: não gira a câmera nem atira
			var name := _hit_button(p)
			if name != "":
				var key: String = "fire" if name == "fire_left" else name
				key = "jump" if name == "eject" else key
				_down[key] = event.index
				_pressed_pulse[key] = true
				if key == "sprint":
					sprint_lock = not sprint_lock
				# arrastar a partir de qualquer botão de ação também gira a câmera
				if key != "sprint" and not key.begins_with("hot"):
					_look_fingers[event.index] = p
			elif p.x < get_viewport_rect().size.x * 0.42 and _joy_finger == -1:
				_joy_finger = event.index
				# joystick fixo: o centro é a base desenhada (o dedo pode começar fora dela)
				_joy_center = _joy_base()
				_joy_pos = p
			else:
				_look_fingers[event.index] = p
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _joy_finger:
			_joy_pos = event.position
		elif _look_fingers.has(event.index):
			_look_accum += event.position - _look_fingers[event.index]
			_look_fingers[event.index] = event.position

func _release(index: int) -> void:
	if index == _joy_finger:
		_joy_finger = -1
	_look_fingers.erase(index)
	for k in _down.keys():
		if _down[k] == index:
			_down.erase(k)

func _process(_delta: float) -> void:
	queue_redraw()

func _joy_base() -> Vector2:
	return Vector2(142, get_viewport_rect().size.y / _scale - 171) * _scale

## Consumo pelo PlayerController -------------------------------------------
func pressed(name: String) -> bool:
	var key := name
	if _pressed_pulse.get(key, false):
		_pressed_pulse.erase(key)
		return true
	return false

func is_down(name: String) -> bool:
	return _down.has(name)

func take_look() -> Vector2:
	var v := _look_accum / _scale
	_look_accum = Vector2.ZERO
	return v

func move_vector() -> Vector2:
	if _joy_finger == -1:
		return Vector2(0, 1) if sprint_lock else Vector2.ZERO
	var r := 70.0 * _scale
	var d := (_joy_pos - _joy_center) / r
	if d.length() > 1.0:
		d = d.normalized()
	if d.length() < 0.12:   # zona morta
		return Vector2(0, 1) if sprint_lock else Vector2.ZERO
	if sprint_lock and d.y > 0.35:
		sprint_lock = false   # puxar o joystick para trás cancela a corrida travada
	return Vector2(d.x, -d.y)

func sprint_active() -> bool:
	if sprint_lock:
		return true
	if _joy_finger == -1:
		return false
	return (_joy_pos - _joy_center).length() > 120.0 * _scale and (_joy_pos - _joy_center).y < 0.0

func _draw() -> void:
	_scale = get_viewport_rect().size.y / REF_H
	var k := _scale
	if not in_ship:
		# joystick fixo (arte da referência)
		var base := _joy_base()
		var tb := textura("joy_base")
		var knob := base
		if _joy_finger != -1:
			knob = base + (_joy_pos - _joy_center).limit_length(70.0 * k)
		if tb:
			draw_texture_rect(tb, Rect2(base - Vector2(92, 92) * k, Vector2(184, 184) * k), false, Color(1, 1, 1, 0.92))
			# o centro da arte já tem a bola; ao mexer, desenha a bola solta por cima
			var tk := textura("joy_bola")
			if tk:
				draw_texture_rect(tk, Rect2(knob - Vector2(40, 40) * k, Vector2(80, 80) * k), false)
		else:
			draw_circle(base, 92 * k, Color(1, 1, 1, 0.16))
			draw_circle(knob, 38 * k, Color(1, 1, 1, 0.75))
	for name in _buttons:
		if not _is_visible(name) or name.begins_with("hot"):
			continue
		var b: Dictionary = _buttons[name]
		var c := _btn_center(b)
		var r: float = b.r * k
		var active: bool = _down.has(name) or (name == "sprint" and sprint_lock) \
			or (escudo_ligado > 0 and name == ["", "e_guard", "e_bastion", "e_dome"][escudo_ligado])
		var alfa: float = b.get("alfa", 1.0)
		if name == "swap" or name == "eject":
			var fill := Color(1, 0.55, 0.17, 0.8) if name == "eject" else Color(0.45, 0.46, 0.48, 0.8)
			if active:
				fill = Color(1, 0.75, 0.3, 0.8)
			draw_circle(c, r, fill)
			draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.9), 3 * k)
			var label: String = context_swap if name == "swap" else b.label
			var fs := int(clampf(r * 0.38, 12, 30))
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, c + Vector2(-w * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		else:
			# nadando, AGACHAR mergulha e PULAR sobe: o desenho do botão acompanha
			if nadando and name in ["crouch", "jump"]:
				desenhar_botao(self, "nado", "descer" if name == "crouch" else "subir", c, r, alfa, active)
			else:
				desenhar_botao(self, name, b.label, c, r, alfa, active)
