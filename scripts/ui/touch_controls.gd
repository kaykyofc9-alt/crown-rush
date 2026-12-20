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
var _crouch_hold := -1.0
var context_swap := ""      # texto do botão Trocar (vazio = escondido)
var in_ship := false
var sprint_lock := false     # botão CORRER: corrida travada (anda para frente sozinho)
var font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	# Posições em pixels de uma tela 1280×720, a partir do canto indicado (anchor).
	_add("fire", Vector2(-170, -230), 78, "FOGO", Vector2(1, 1))
	_add("fire_left", Vector2(150, -380), 56, "FOGO", Vector2(0, 1))
	_add("aim", Vector2(-330, -360), 46, "MIRA", Vector2(1, 1))
	_add("jump", Vector2(-90, -95), 52, "PULO", Vector2(1, 1))
	_add("crouch", Vector2(-215, -80), 44, "AGACH", Vector2(1, 1))
	_add("reload", Vector2(-300, -195), 38, "REC", Vector2(1, 1))
	_add("heal", Vector2(-470, -95), 38, "CURA", Vector2(1, 1))
	_add("weapon", Vector2(-80, -360), 38, "ARMA", Vector2(1, 1))
	_add("shoulder", Vector2(-75, 190), 30, "OMBRO", Vector2(1, 0))
	_add("swap", Vector2(-470, -250), 44, "TROCAR", Vector2(1, 1))
	_add("eject", Vector2(-170, -230), 90, "SALTAR", Vector2(1, 1))
	_add("sprint", Vector2(330, -330), 42, "CORRER", Vector2(0, 1))

func _add(name: String, pos: Vector2, r: float, label: String, anchor: Vector2) -> void:
	_buttons[name] = {"pos": pos, "r": r, "label": label, "anchor": anchor}

func _btn_center(b: Dictionary) -> Vector2:
	var s := get_viewport_rect().size
	var a: Vector2 = b.anchor
	return Vector2(a.x * s.x, a.y * s.y) + b.pos * _scale

func _is_visible(name: String) -> bool:
	if in_ship:
		return name == "eject"
	if name == "eject":
		return false
	if name == "swap":
		return context_swap != ""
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
			var name := _hit_button(p)
			if name != "":
				var key: String = "fire" if name == "fire_left" else name
				key = "jump" if name == "eject" else key
				_down[key] = event.index
				_pressed_pulse[key] = true
				if key == "sprint":
					sprint_lock = not sprint_lock
				if key == "fire":
					_look_fingers[event.index] = p
				if key == "crouch":
					_crouch_hold = 0.0
			elif p.x < get_viewport_rect().size.x * 0.42 and _joy_finger == -1:
				_joy_finger = event.index
				_joy_center = p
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
			if k == "crouch" and _crouch_hold >= 0.0 and _crouch_hold < 0.4:
				_pressed_pulse["crouch_tap"] = true
			_down.erase(k)
			_crouch_hold = -1.0

func _process(delta: float) -> void:
	if _crouch_hold >= 0.0:
		_crouch_hold += delta
		if _crouch_hold >= 0.4:
			# Segurar AGACH por 0,4 s = deitar.
			_pressed_pulse["prone_hold"] = true
			_crouch_hold = -1.0
	queue_redraw()

## Consumo pelo PlayerController -------------------------------------------
func pressed(name: String) -> bool:
	var key := name
	if name == "crouch":
		key = "crouch_tap"
	elif name == "prone":
		key = "prone_hold"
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
	var r := 80.0 * _scale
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
	return (_joy_pos - _joy_center).length() > 76.0 * _scale and (_joy_pos - _joy_center).y < 0.0

func _draw() -> void:
	_scale = get_viewport_rect().size.y / REF_H
	var white := Color(1, 1, 1, 0.55)
	if _joy_finger != -1:
		draw_circle(_joy_center, 80.0 * _scale, Color(0, 0, 0, 0.18))
		draw_arc(_joy_center, 80.0 * _scale, 0, TAU, 40, white, 3.0)
		var knob := _joy_center + (_joy_pos - _joy_center).limit_length(80.0 * _scale)
		draw_circle(knob, 34.0 * _scale, Color(1, 1, 1, 0.5))
		if sprint_active():
			draw_string(font, _joy_center + Vector2(-40, -100) * _scale, "CORRER", HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * _scale), Color(1, 0.85, 0.3))
	else:
		var hint := Vector2(200, get_viewport_rect().size.y / _scale - 200) * _scale
		draw_arc(hint, 80.0 * _scale, 0, TAU, 40, Color(1, 1, 1, 0.22), 2.0)
	for name in _buttons:
		if not _is_visible(name):
			continue
		var b: Dictionary = _buttons[name]
		var c := _btn_center(b)
		var r: float = b.r * _scale
		var key: String = "fire" if name == "fire_left" else name
		var active: bool = _down.has(key) or (name == "sprint" and sprint_lock)
		var fill := Color(1, 0.55, 0.17, 0.55) if name in ["fire", "fire_left", "eject"] else Color(0.1, 0.1, 0.2, 0.35)
		if active:
			fill = fill.lightened(0.35)
		draw_circle(c, r, fill)
		draw_arc(c, r, 0, TAU, 36, white, 2.5)
		var label: String = b.label
		if name == "swap":
			label = context_swap
		var fs := int(clampf(r * 0.42, 12, 30))
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
