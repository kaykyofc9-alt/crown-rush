extends Node
## Configurações do jogador, salvas em user://crown_settings.cfg.
## Também registra as ações de entrada (teclado/mouse) em código.

signal changed

const PATH := "user://crown_settings.cfg"
const QUALITY_NAMES := ["Baixo", "Médio", "Alto", "Ultra"]
const MAPS := {"yamato": "Yamatō", "coroa": "Ilha da Coroa"}

var fps_limit := 90           # 60 / 90 / 120
var quality := 1              # 0 Baixo, 1 Médio, 2 Alto, 3 Ultra
var map_id := "yamato"
var render_scale := 0.85      # escala 3D (0,75 a 1,0)
var sensitivity := 1.0        # multiplicador do olhar
var aim_sensitivity := 0.75   # multiplicador ao mirar
var aim_assist := 0.6         # 0 a 1 (só no toque)
var show_fps := false
var master_volume := 0.8
var force_touch := false      # mostra controles de toque também no PC

func _ready() -> void:
	_register_inputs()
	load_settings()
	apply()

func is_touch() -> bool:
	return force_touch or DisplayServer.is_touchscreen_available()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	fps_limit = int(cfg.get_value("video", "fps_limit", fps_limit))
	quality = int(cfg.get_value("video", "quality", quality))
	map_id = str(cfg.get_value("game", "map", map_id))
	if not MAPS.has(map_id):
		map_id = "yamato"
	render_scale = float(cfg.get_value("video", "render_scale", render_scale))
	show_fps = bool(cfg.get_value("video", "show_fps", show_fps))
	sensitivity = float(cfg.get_value("controls", "sensitivity", sensitivity))
	aim_sensitivity = float(cfg.get_value("controls", "aim_sensitivity", aim_sensitivity))
	aim_assist = float(cfg.get_value("controls", "aim_assist", aim_assist))
	force_touch = bool(cfg.get_value("controls", "force_touch", force_touch))
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("game", "map", map_id)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("controls", "aim_sensitivity", aim_sensitivity)
	cfg.set_value("controls", "aim_assist", aim_assist)
	cfg.set_value("controls", "force_touch", force_touch)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.save(PATH)

func apply() -> void:
	Engine.max_fps = fps_limit
	var vp := get_viewport()
	vp.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
	# No renderizador Mobile do Godot 4.4 o FSR não está disponível: usa bilinear.
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.msaa_3d = Viewport.MSAA_2X if quality >= 3 else Viewport.MSAA_DISABLED
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.001)))
	changed.emit()

func _add_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

func _add_mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

func _register_inputs() -> void:
	_add_key("move_forward", [KEY_W, KEY_UP])
	_add_key("move_back", [KEY_S, KEY_DOWN])
	_add_key("move_left", [KEY_A, KEY_LEFT])
	_add_key("move_right", [KEY_D, KEY_RIGHT])
	_add_key("jump", [KEY_SPACE])
	_add_key("sprint", [KEY_SHIFT])
	_add_key("crouch", [KEY_C, KEY_CTRL])
	_add_key("prone", [KEY_Z])
	_add_key("reload", [KEY_R])
	_add_key("interact", [KEY_E, KEY_F])
	_add_key("heal", [KEY_H])
	_add_key("slot_1", [KEY_1])
	_add_key("slot_2", [KEY_2])
	_add_key("slot_3", [KEY_3])
	_add_key("slot_melee", [KEY_4])
	_add_key("shoulder", [KEY_V])
	_add_key("debug_fps", [KEY_F3])
	_add_key("pause", [KEY_ESCAPE])
	_add_mouse("fire", MOUSE_BUTTON_LEFT)
	_add_mouse("aim", MOUSE_BUTTON_RIGHT)
