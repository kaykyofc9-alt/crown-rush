class_name SettingsPanel
extends PanelContainer
## Configurações: FPS, gráficos, escala 3D, sensibilidades, mira assistida.

signal closed

func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	position = Vector2(560, 40)
	custom_minimum_size = Vector2(660, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.08, 0.2, 0.94)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var t := Label.new()
	t.text = "Configurações"
	t.add_theme_font_size_override("font_size", 32)
	t.add_theme_color_override("font_color", Color(1, 0.79, 0.24))
	box.add_child(t)
	_options(box, "FPS máximo", ["60", "90", "120"], [60, 90, 120].find(Settings.fps_limit), func(i: int) -> void: Settings.fps_limit = [60, 90, 120][i])
	_options(box, "Mapa", Settings.MAPS.values(), Settings.MAPS.keys().find(Settings.map_id), func(i: int) -> void: Settings.map_id = Settings.MAPS.keys()[i])
	_options(box, "Gráficos", Settings.QUALITY_NAMES, Settings.quality, func(i: int) -> void: Settings.quality = i)
	_slider(box, "Escala 3D", 0.75, 1.0, 0.05, Settings.render_scale, func(v: float) -> void: Settings.render_scale = v)
	_slider(box, "Sensibilidade", 0.3, 2.5, 0.05, Settings.sensitivity, func(v: float) -> void: Settings.sensitivity = v)
	_slider(box, "Sensibilidade na mira", 0.3, 2.0, 0.05, Settings.aim_sensitivity, func(v: float) -> void: Settings.aim_sensitivity = v)
	_slider(box, "Mira assistida (toque)", 0.0, 1.0, 0.05, Settings.aim_assist, func(v: float) -> void: Settings.aim_assist = v)
	_slider(box, "Volume", 0.0, 1.0, 0.05, Settings.master_volume, func(v: float) -> void: Settings.master_volume = v)
	_check(box, "Mostrar FPS", Settings.show_fps, func(on: bool) -> void: Settings.show_fps = on)
	_check(box, "Controles de toque no PC", Settings.force_touch, func(on: bool) -> void: Settings.force_touch = on)
	var close := Button.new()
	close.text = "Salvar e fechar"
	close.custom_minimum_size = Vector2(0, 56)
	close.add_theme_font_size_override("font_size", 24)
	close.pressed.connect(_close)
	box.add_child(close)

func _row(box: VBoxContainer, label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(280, 0)
	l.add_theme_font_size_override("font_size", 22)
	h.add_child(l)
	box.add_child(h)
	return h

func _options(box: VBoxContainer, label: String, items: Array, selected: int, cb: Callable) -> void:
	var h := _row(box, label)
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(300, 44)
	o.add_theme_font_size_override("font_size", 22)
	for it in items:
		o.add_item(str(it))
	o.selected = maxi(selected, 0)
	o.item_selected.connect(func(i: int) -> void:
		cb.call(i)
		Settings.apply())
	h.add_child(o)

func _slider(box: VBoxContainer, label: String, mn: float, mx: float, step: float, value: float, cb: Callable) -> void:
	var h := _row(box, label)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(240, 40)
	var v := Label.new()
	v.text = "%.2f" % value
	v.add_theme_font_size_override("font_size", 20)
	s.value_changed.connect(func(x: float) -> void:
		cb.call(x)
		v.text = "%.2f" % x
		Settings.apply())
	h.add_child(s)
	h.add_child(v)

func _check(box: VBoxContainer, label: String, value: bool, cb: Callable) -> void:
	var h := _row(box, label)
	var c := CheckButton.new()
	c.button_pressed = value
	c.toggled.connect(func(on: bool) -> void:
		cb.call(on)
		Settings.apply())
	h.add_child(c)

func _close() -> void:
	Settings.save_settings()
	Settings.apply()
	Sfx.play("ui")
	closed.emit()
	queue_free()
