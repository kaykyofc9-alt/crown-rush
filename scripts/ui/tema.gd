class_name Tema
extends RefCounted
## Identidade visual dos menus: azul-marinho, roxo neon, azul elétrico, amarelo dourado.
## Componentes reutilizáveis (painéis, botões, rótulos, chips) feitos com StyleBoxFlat.

const FUNDO := Color(0.05, 0.05, 0.13, 0.86)
const FUNDO_2 := Color(0.09, 0.08, 0.2, 0.9)
const ROXO := Color(0.62, 0.25, 1.0)
const AZUL := Color(0.2, 0.55, 1.0)
const AMARELO := Color(1.0, 0.82, 0.12)
const VERMELHO := Color(0.95, 0.18, 0.25)
const TEXTO := Color(1, 1, 1)
const TEXTO_2 := Color(0.75, 0.75, 0.85)

static var _fonte: FontVariation
static var _fonte_normal: FontVariation

## Fonte "gamer": a padrão do Godot em negrito e inclinada (sem arquivo de fonte externo).
static func fonte() -> Font:
	if _fonte == null:
		_fonte = FontVariation.new()
		_fonte.base_font = ThemeDB.fallback_font
		_fonte.variation_embolden = 1.1
		_fonte.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.16, 1), Vector2.ZERO)
	return _fonte

static func fonte_texto() -> Font:
	if _fonte_normal == null:
		_fonte_normal = FontVariation.new()
		_fonte_normal.base_font = ThemeDB.fallback_font
		_fonte_normal.variation_embolden = 0.45
	return _fonte_normal

static func caixa(cor: Color, raio := 10, borda := 0, cor_borda := Color.TRANSPARENT, margem := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = cor
	sb.set_corner_radius_all(raio)
	if borda > 0:
		sb.set_border_width_all(borda)
		sb.border_color = cor_borda
	sb.content_margin_left = margem
	sb.content_margin_right = margem
	sb.content_margin_top = margem
	sb.content_margin_bottom = margem
	sb.anti_aliasing = true
	return sb

## Painel escuro com borda roxa (padrão de todas as telas).
static func painel(margem := 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", caixa(FUNDO, 12, 2, Color(ROXO, 0.55), margem))
	return p

static func rotulo(t: String, tam := 20, cor := TEXTO, gamer := true) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", fonte() if gamer else fonte_texto())
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 4 if gamer else 0)
	return l

## tipo: "primario" (amarelo), "escuro", "menu" (item do menu lateral), "aba", "perigo".
static func botao(t: String, tipo := "escuro", tam := 20) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", fonte())
	b.add_theme_font_size_override("font_size", tam)
	var base: Color
	var txt := TEXTO
	match tipo:
		"primario":
			base = AMARELO
			txt = Color(0.1, 0.06, 0.02)
		"perigo":
			base = VERMELHO
		"menu", "aba":
			base = Color(1, 1, 1, 0.0)
		_:
			base = Color(0.16, 0.15, 0.3, 0.95)
	var n := caixa(base, 8, 0 if tipo in ["menu", "aba", "primario"] else 1, Color(ROXO, 0.6), 8)
	if tipo == "primario":
		n.border_width_bottom = 5
		n.border_color = Color(0.75, 0.45, 0.0)
		n.shadow_color = Color(1, 0.8, 0.1, 0.35)
		n.shadow_size = 8
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = base.lightened(0.12) if tipo not in ["menu", "aba"] else Color(1, 1, 1, 0.08)
	var pr := n.duplicate() as StyleBoxFlat
	pr.bg_color = base.darkened(0.12) if tipo not in ["menu", "aba"] else Color(1, 1, 1, 0.14)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("disabled", n)
	b.add_theme_color_override("font_color", txt)
	b.add_theme_color_override("font_hover_color", txt)
	b.add_theme_color_override("font_pressed_color", txt)
	b.add_theme_color_override("font_disabled_color", Color(txt, 0.4))
	if tipo in ["menu", "aba"]:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pivot_offset = Vector2(60, 20)
	b.button_down.connect(func() -> void:
		Sfx.play("ui")
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(0.95, 0.95), 0.05)
		tw.tween_property(b, "scale", Vector2.ONE, 0.08))
	return b

## Marca o botão de aba/menu como selecionado (fundo amarelo, texto escuro).
static func selecionar(b: Button, on: bool) -> void:
	if on:
		var sb := caixa(AMARELO, 6, 0, Color.TRANSPARENT, 8)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Color(0.1, 0.06, 0.02))
	else:
		b.add_theme_stylebox_override("normal", caixa(Color(1, 1, 1, 0), 6, 0, Color.TRANSPARENT, 8))
		b.add_theme_stylebox_override("hover", caixa(Color(1, 1, 1, 0.08), 6, 0, Color.TRANSPARENT, 8))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, TEXTO)

## Entrada suave de um painel (desliza e aparece).
static func entrar(c: Control, de := Vector2(40, 0)) -> void:
	c.modulate.a = 0.0
	var alvo := c.position
	c.position += de
	var tw := c.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, 0.22)
	tw.tween_property(c, "position", alvo, 0.28)

## Ícone vetorial dentro de um Control (para botões e cartões).
class IconeRect extends Control:
	var nome := ""
	var cor := Color.WHITE
	func _init(p_nome := "", p_cor := Color.WHITE, tam := 22.0) -> void:
		nome = p_nome
		cor = p_cor
		custom_minimum_size = Vector2(tam, tam)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		Icones.desenhar(self, nome, size * 0.5, minf(size.x, size.y) * 0.45, cor)
