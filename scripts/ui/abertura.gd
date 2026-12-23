class_name Abertura
extends CanvasLayer
## Abertura do jogo: a logo da RK Studios Games continua a tela de boot (mesma imagem, mesmo
## lugar, sem piscar), passa para a arte do jogo com a barra de carregamento e some revelando
## o lobby. Aparece uma vez por execução; um toque pula.

const FUNDO := Color(0.004, 0.012, 0.039)
const LOGO_S := 1.4
const TROCA_S := 0.4
const ARTE_S := 1.8

static var _mostrada := false
var _raiz: Control
var _tw: Tween

static func mostrar(pai: Node) -> Abertura:
	if _mostrada:
		return null
	_mostrada = true
	var a := Abertura.new()
	a.layer = 110
	pai.add_child(a)
	return a

func _ready() -> void:
	_raiz = Control.new()
	_raiz.mouse_filter = Control.MOUSE_FILTER_STOP
	_raiz.gui_input.connect(_toque)
	add_child(_raiz)
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := TelaCarregando.montar(_raiz, 1, "Preparando o lobby...")
	var fundo_barra: Control = p[0]
	var barra: Control = p[1]
	var tela_logo := ColorRect.new()
	tela_logo.color = FUNDO
	tela_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(tela_logo)
	tela_logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo_rk.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tela_logo.add_child(logo)
	logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tw = create_tween()
	_tw.tween_interval(LOGO_S)
	_tw.tween_property(tela_logo, "modulate:a", 0.0, TROCA_S)
	_tw.tween_method(func(v: float) -> void: barra.size.x = fundo_barra.size.x * v, 0.0, 1.0, ARTE_S)
	_tw.tween_callback(_sumir)

func _toque(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		_sumir()

func _sumir() -> void:
	if _raiz.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tw.kill()
	var t := create_tween()
	t.tween_property(_raiz, "modulate:a", 0.0, 0.35)
	t.tween_callback(queue_free)
