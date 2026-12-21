class_name TelaCarregando
extends CanvasLayer
## Tela de carregamento entre o lobby e a partida. Fica na raiz da árvore (sobrevive à
## troca de cena), cobre a montagem do mapa e some sozinha quando a partida desenha o
## primeiro quadro.

var _barra: ColorRect
var _fundo_barra: ColorRect
var _dica: Label
var _alvo := 0.0
var _valor := 0.0
var _cena := ""
var _fase := 0       # 0 = enchendo antes da troca, 1 = trocou, 2 = sumindo
var _quadros := 0
var _raiz: Control

const DICAS := [
	"Baús dourados guardam armas melhores que as do chão.",
	"A picareta derruba árvores e amassa carros.",
	"A tempestade fecha devagar: veja o tempo no topo da tela.",
	"Deslize correndo com o botão próprio para escapar de tiros.",
	"Energético recarrega o escudo; kit médico cura a vida.",
]

static func iniciar(tree: SceneTree, cena: String) -> void:
	var t := TelaCarregando.new()
	t._cena = cena
	t.layer = 100
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(t)

func _ready() -> void:
	_raiz = Control.new()
	_raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_raiz)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.05, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.add_child(bg)
	var titulo := Label.new()
	titulo.text = "CROWN RUSH"
	titulo.add_theme_font_size_override("font_size", 64)
	titulo.add_theme_color_override("font_color", Color(1, 0.79, 0.24))
	titulo.add_theme_constant_override("outline_size", 10)
	titulo.add_theme_color_override("font_outline_color", Color(0.2, 0.08, 0.3))
	titulo.set_anchors_preset(Control.PRESET_CENTER)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.position = Vector2(-300, -140)
	titulo.size = Vector2(600, 90)
	_raiz.add_child(titulo)
	var sub := Label.new()
	sub.text = "Carregando a ilha..."
	sub.add_theme_font_size_override("font_size", 24)
	sub.set_anchors_preset(Control.PRESET_CENTER)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(-300, -30)
	sub.size = Vector2(600, 40)
	_raiz.add_child(sub)
	_fundo_barra = ColorRect.new()
	_fundo_barra.color = Color(1, 1, 1, 0.15)
	_fundo_barra.set_anchors_preset(Control.PRESET_CENTER)
	_fundo_barra.position = Vector2(-260, 30)
	_fundo_barra.size = Vector2(520, 14)
	_raiz.add_child(_fundo_barra)
	_barra = ColorRect.new()
	_barra.color = Color(1, 0.79, 0.24)
	_barra.size = Vector2(0, 14)
	_fundo_barra.add_child(_barra)
	_dica = Label.new()
	_dica.text = DICAS[randi() % DICAS.size()]
	_dica.add_theme_font_size_override("font_size", 18)
	_dica.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_dica.set_anchors_preset(Control.PRESET_CENTER)
	_dica.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dica.position = Vector2(-400, 70)
	_dica.size = Vector2(800, 30)
	_raiz.add_child(_dica)
	_alvo = 0.35

func _process(delta: float) -> void:
	_valor = move_toward(_valor, _alvo, delta * 2.5)
	_barra.size.x = _fundo_barra.size.x * _valor
	match _fase:
		0:
			_quadros += 1
			# espera a tela aparecer (2 quadros) antes da troca, que trava enquanto monta o mapa
			if _quadros >= 3 and _valor >= _alvo - 0.01:
				_fase = 1
				_quadros = 0
				get_tree().change_scene_to_file(_cena)
		1:
			_quadros += 1
			if _quadros >= 2 and get_tree().current_scene != null:
				_alvo = 1.0
				if _valor >= 0.99:
					_fase = 2
		2:
			_raiz.modulate.a -= delta * 5.0
			if _raiz.modulate.a <= 0.0:
				queue_free()
