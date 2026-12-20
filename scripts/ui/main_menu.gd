extends Node3D
## Menu inicial: Ghost girando num palco, botões Jogar e Configurações.

var _kora: CharacterVisual
var _settings_panel: PanelContainer
var _ui: Control

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_scene()
	_build_ui()

func _build_scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.75, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.85, 1.0)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var stage := CylinderMesh.new()
	stage.top_radius = 1.6
	stage.bottom_radius = 1.8
	stage.height = 0.3
	Toon.mesh_instance(stage, Toon.mat(Color(0.64, 0.3, 1.0)), self, Vector3(0, -0.15, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 1.55
	ring.outer_radius = 1.75
	Toon.mesh_instance(ring, Toon.mat(Color(1, 0.79, 0.24), 0.4), self, Vector3(0, 0.02, 0))
	_kora = CharacterVisual.new()
	add_child(_kora)
	_kora.build(Color(0.25, 0.12, 0.36), Color(0.33, 0.2, 0.46), "ghost")
	_kora.set_weapon(load("res://resources/weapons/faisca_ar.tres"))
	_kora.set_crown(true)
	var cam := Camera3D.new()
	# Ghost fica no terço direito da tela; o título e os botões à esquerda.
	cam.position = Vector3(-1.3, 1.45, 4.6)
	cam.fov = 40.0
	add_child(cam)
	cam.look_at(Vector3(-1.45, 0.95, 0), Vector3.UP)

func _process(delta: float) -> void:
	if _kora:
		_kora.rotation.y += delta * 0.6
		_kora.update_pose(delta, 0.0, true, Actor.State.GROUND, Actor.Stance.STAND, 0.0, false, true, true)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_ui)
	var left := VBoxContainer.new()
	left.position = Vector2(70, 90)
	left.add_theme_constant_override("separation", 18)
	_ui.add_child(left)
	var title := Label.new()
	title.text = "CROWN RUSH"
	title.add_theme_font_size_override("font_size", 78)
	title.add_theme_color_override("font_color", Color(1, 0.79, 0.24))
	title.add_theme_color_override("font_outline_color", Color(0.45, 0.2, 0.7))
	title.add_theme_constant_override("outline_size", 18)
	left.add_child(title)
	var sub := Label.new()
	sub.text = "O último de pé leva a coroa."
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	sub.add_theme_constant_override("outline_size", 8)
	left.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 30)
	left.add_child(spacer)
	left.add_child(_big_button("JOGAR", _play, Color(1, 0.54, 0.17)))
	left.add_child(_big_button("CONFIGURAÇÕES", _open_settings, Color(0.4, 0.45, 0.95)))
	var ver := Label.new()
	ver.text = "v0.3 • Mapa %s • 50 jogadores (você + 49 bots)" % Settings.MAPS[Settings.map_id]
	ver.add_theme_font_size_override("font_size", 16)
	ver.position = Vector2(70, 660)
	_ui.add_child(ver)

func _big_button(text: String, cb: Callable, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(380, 84)
	b.add_theme_font_size_override("font_size", 32)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = 20
	sb.corner_radius_top_right = 20
	sb.corner_radius_bottom_left = 20
	sb.corner_radius_bottom_right = 20
	sb.border_width_bottom = 8
	sb.border_color = color.darkened(0.35)
	b.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate()
	hv.bg_color = color.lightened(0.15)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.pressed.connect(cb)
	return b

func _play() -> void:
	Sfx.play("ui")
	get_tree().change_scene_to_file("res://scenes/match.tscn")

func _open_settings() -> void:
	Sfx.play("ui")
	if _settings_panel:
		_settings_panel.queue_free()
		_settings_panel = null
		return
	_settings_panel = SettingsPanel.new()
	_ui.add_child(_settings_panel)
	_settings_panel.closed.connect(func() -> void:
		_settings_panel = null)
