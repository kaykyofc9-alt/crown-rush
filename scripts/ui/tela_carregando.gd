class_name TelaCarregando
extends CanvasLayer
## Tela de carregamento entre o lobby e a partida. Fica na raiz da árvore (sobrevive à
## troca de cena), cobre a montagem do mapa e some sozinha quando a partida desenha o
## primeiro quadro.

var _barra: ColorRect
var _fundo_barra: ColorRect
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
	"Cápsula de escudo recarrega o escudo; kit médico cura a vida.",
]

const PASTA_BANNERS := "res://assets/ui/carregamento/banner_%d.jpg"

## Arte da tela de carregamento (1 = abertura do jogo, 2 = entrada na partida). Sem o
## arquivo pedido usa o outro; sem nenhum, o fundo do lobby.
static func banner(n: int) -> Texture2D:
	for i: int in [n, 3 - n]:
		if ResourceLoader.exists(PASTA_BANNERS % i):
			return load(PASTA_BANNERS % i)
	return load("res://assets/ui/lobby_fundo.jpg")

static func tem_banner() -> bool:
	return ResourceLoader.exists(PASTA_BANNERS % 1) or ResourceLoader.exists(PASTA_BANNERS % 2)

## Monta a arte em tela cheia com texto, barra e dica no rodapé. Devolve [fundo da barra, barra].
static func montar(raiz: Control, n: int, texto: String) -> Array:
	var arte := TextureRect.new()
	arte.texture = banner(n)
	arte.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arte.stretch_mode = TextureRect.STRETCH_SCALE
	arte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(arte)
	raiz.clip_contents = true
	# cobre a tela toda; em celular largo o corte sai só de baixo (o logo fica no topo da arte)
	var ajustar := func() -> void:
		var t := arte.texture.get_size()
		var e := maxf(raiz.size.x / t.x, raiz.size.y / t.y)
		arte.size = t * e
		arte.position = Vector2((raiz.size.x - t.x * e) * 0.5, 0.0)
	raiz.resized.connect(ajustar)
	ajustar.call()
	# rodapé escurecido para o texto ler bem em cima de qualquer arte
	var gr := Gradient.new()
	gr.set_color(0, Color(0.03, 0.01, 0.08, 0.0))
	gr.set_color(1, Color(0.03, 0.01, 0.08, 0.92))
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.width = 4
	gt.height = 64
	gt.fill_to = Vector2(0, 1)
	var sombra := TextureRect.new()
	sombra.texture = gt
	sombra.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(sombra)
	sombra.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sombra.offset_top = -210
	if not tem_banner():
		var titulo := Tema.rotulo("CROWN RUSH", 64, Color(1, 0.79, 0.24))
		titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		raiz.add_child(titulo)
		titulo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		titulo.offset_left = -400
		titulo.offset_right = 400
		titulo.offset_top = 90
	var linhas := [[texto, 22, Color.WHITE, -112], [DICAS[randi() % DICAS.size()], 17, Color(1, 1, 1, 0.8), -52]]
	for d: Array in linhas:
		var l := Tema.rotulo(d[0], d[1], d[2], d[1] == 22)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		raiz.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		l.offset_top = d[3]
		l.offset_bottom = float(d[3]) + 30.0
	var fundo := ColorRect.new()
	fundo.color = Color(1, 1, 1, 0.2)
	raiz.add_child(fundo)
	fundo.anchor_left = 0.2
	fundo.anchor_right = 0.8
	fundo.anchor_top = 1.0
	fundo.anchor_bottom = 1.0
	fundo.offset_top = -74
	fundo.offset_bottom = -62
	var barra := ColorRect.new()
	barra.color = Color(1, 0.79, 0.24)
	barra.size = Vector2(0, 12)
	fundo.add_child(barra)
	return [fundo, barra]

static func iniciar(tree: SceneTree, cena: String) -> void:
	var t := TelaCarregando.new()
	t._cena = cena
	t.layer = 100
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(t)

func _ready() -> void:
	_raiz = Control.new()
	_raiz.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_raiz)
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := montar(_raiz, 2, "Carregando a ilha...")
	_fundo_barra = p[0]
	_barra = p[1]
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
