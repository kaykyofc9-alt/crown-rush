class_name PlacarRodadas
extends HBoxContainer
## Placar do 4x4 no alto da tela: meu time (azul) x outro (vermelho), rodada e tempo.

var _eu: Label
var _outro: Label
var _meio: Label
var _t := 0.0
var _texto := ""
var _aviso: Label
var _aviso_t := 0.0
var _etiquetas := {}             # aliado -> nome em cima

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 10)
	set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	offset_top = 62
	_eu = _caixa(Color(0.15, 0.42, 0.95), 30)
	_meio = _caixa(Color(0.05, 0.05, 0.1, 0.75), 17)
	_outro = _caixa(Color(0.85, 0.2, 0.22), 30)
	_aviso = Tema.rotulo("", 34, Tema.AMARELO)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.top_level = true
	_aviso.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_aviso)

func _caixa(cor: Color, tam: int) -> Label:
	var p := PanelContainer.new()
	p.mouse_filter = MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", Tema.caixa(cor, 8, 0, Color.TRANSPARENT, 8))
	p.custom_minimum_size = Vector2(52, 46)
	add_child(p)
	var l := Tema.rotulo("0", tam)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return l

func mostrar(meus: int, deles: int, texto: String, tempo: float) -> void:
	_eu.text = str(meus)
	_outro.text = str(deles)
	_texto = texto
	_t = tempo

func avisar(t: String, por := 2.2) -> void:
	_aviso.text = t
	_aviso_t = por

func _process(delta: float) -> void:
	_t = maxf(_t - delta, 0.0)
	_meio.text = "%s\n%d:%02d" % [_texto, int(_t) / 60, int(_t) % 60]
	_aviso_t -= delta
	for a: Actor in _etiquetas:
		_etiquetas[a].visible = a.alive
	_aviso.visible = _aviso_t > 0.0
	if _aviso.visible:
		_aviso.size = Vector2(get_viewport_rect().size.x, 50)
		_aviso.position = Vector2(0, get_viewport_rect().size.y * 0.27)

## Nome azul em cima de cada aliado, visível através das paredes.
func etiquetar(a: Actor) -> void:
	var l := Label3D.new()
	l.text = a.display_name + "\n▼"
	l.font = Tema.fonte()
	l.font_size = 26
	l.outline_size = 8
	l.modulate = Color(0.45, 0.78, 1.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.no_depth_test = true
	l.position.y = 2.25
	a.add_child(l)
	_etiquetas[a] = l
