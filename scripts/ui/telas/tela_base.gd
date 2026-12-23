class_name TelaBase
extends Control
## Base das abas do lobby: coluna de categorias à esquerda (botões com ícone),
## título, área de conteúdo e botão VOLTAR. Cada aba monta o conteúdo em _categoria().

var lobby: Node
var nome_tela := ""
var _abas := {}            # id -> Button
var cat_atual := ""
var conteudo: Control      # área à direita das categorias
var titulo: Label

func setup(p_lobby: Node, p_nome: String, sub: String) -> void:
	lobby = p_lobby
	nome_tela = p_nome
	_montar()
	var cats := categorias()
	if cats.is_empty():
		_categoria("")
	else:
		var inicial: String = sub if sub != "" and _tem_cat(cats, sub) else cats[0][0]
		escolher(inicial)

## [[id, rótulo, ícone], ...]
func categorias() -> Array:
	return []

func titulo_tela() -> String:
	return ""

func _tem_cat(cats: Array, id: String) -> bool:
	for c in cats:
		if c[0] == id:
			return true
	return false

func _montar() -> void:
	var voltar := Tema.botao("‹  VOLTAR", "escuro", 16)
	voltar.position = Vector2(14, 6)
	voltar.custom_minimum_size = Vector2(130, 36)
	voltar.pressed.connect(func() -> void: lobby.fechar_tela())
	add_child(voltar)
	var col := VBoxContainer.new()
	col.position = Vector2(14, 52)
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	for c in categorias():
		var b := Tema.botao("       " + c[1], "aba", 19)
		b.custom_minimum_size = Vector2(196, 40)
		var ic := Tema.IconeRect.new(c[2], Color.WHITE, 24)
		ic.position = Vector2(8, 8)
		b.add_child(ic)
		var id: String = c[0]
		b.pressed.connect(func() -> void: escolher(id))
		col.add_child(b)
		_abas[id] = [b, ic]
	titulo = Tema.rotulo(titulo_tela(), 30)
	titulo.position = Vector2(232 if not categorias().is_empty() else 160, 4)
	add_child(titulo)
	conteudo = Control.new()
	conteudo.anchor_right = 1.0
	conteudo.anchor_bottom = 1.0
	conteudo.offset_left = 228 if not categorias().is_empty() else 14
	conteudo.offset_top = 50
	conteudo.offset_right = -14
	conteudo.offset_bottom = -12
	conteudo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(conteudo)

func escolher(id: String) -> void:
	cat_atual = id
	for k in _abas:
		Tema.selecionar(_abas[k][0], k == id)
		_abas[k][1].cor = Color(0.1, 0.06, 0.02) if k == id else Color.WHITE
		_abas[k][1].queue_redraw()
	for c in conteudo.get_children():
		c.queue_free()
	_categoria(id)

func _categoria(_id: String) -> void:
	pass

## Cartão de item com cor de raridade, nome, ícone e marcadores (equipado / bloqueado).
static func cartao(nome: String, raridade: int, icone: String, cor_icone: Color, equipado := false, bloqueado := false, tam := Vector2(118, 132)) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = tam
	var cr: Color = Catalogo.COR_RARIDADE[clampi(raridade, 0, 5)]
	var sb := Tema.caixa(Color(cr.darkened(0.45), 0.95), 8, 2, cr)
	var sh := sb.duplicate() as StyleBoxFlat
	sh.border_color = Color.WHITE
	sh.bg_color = cr.darkened(0.3)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sh)
	# "retrato:<nome>" mostra o retrato do personagem no cartão inteiro
	var foto: Texture2D = null
	if icone.begins_with("retrato:"):
		var qual := icone.trim_prefix("retrato:")
		foto = Retratos.jogador() if qual == "jogador" else Retratos.textura(qual)
		icone = "pessoa"
	if foto:
		var rt := Retratos.rect(foto, tam - Vector2(6, 6))
		rt.position = Vector2(3, 3)
		b.add_child(rt)
	else:
		var ic := Tema.IconeRect.new(icone, cor_icone, tam.x * 0.55)
		ic.position = Vector2((tam.x - tam.x * 0.55) * 0.5, 12)
		b.add_child(ic)
	var faixa := ColorRect.new()
	faixa.color = Color(0, 0, 0, 0.45)
	faixa.position = Vector2(2, tam.y - 34)
	faixa.size = Vector2(tam.x - 4, 32)
	faixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(faixa)
	var l := Tema.rotulo(nome.to_upper(), 12 if nome.length() > 11 else 13)
	l.position = Vector2(6, tam.y - 30)
	l.size = Vector2(tam.x - 12, 26)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	b.add_child(l)
	if equipado:
		var v := Tema.IconeRect.new("visto", Tema.AMARELO, 24)
		v.position = Vector2(tam.x - 28, 4)
		b.add_child(v)
		var sbe := sb.duplicate() as StyleBoxFlat
		sbe.border_color = Tema.AMARELO
		sbe.set_border_width_all(3)
		b.add_theme_stylebox_override("normal", sbe)
	if bloqueado:
		var c := Tema.IconeRect.new("cadeado", Color(1, 1, 1, 0.85), 20)
		c.position = Vector2(6, 6)
		b.add_child(c)
	b.pivot_offset = tam * 0.5
	b.mouse_entered.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2(1.05, 1.05), 0.1))
	b.mouse_exited.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.1))
	return b

## Ícone de um item: skins mostram o retrato; molduras, o retrato do jogador com a cor delas.
static func icone_item(it: Dictionary) -> String:
	if it.cat == "skins":
		return "retrato:" + str(it.id)
	return icone_cat(it.cat)

## Ícone que representa uma categoria de item.
static func icone_cat(cat: String) -> String:
	return {"skins": "pessoa", "armas": "arma", "mochilas": "mochila", "paraquedas": "paraquedas",
		"pranchas": "prancha", "emotes": "emote", "avatares": "pessoa", "bandeiras": "bandeira"}.get(cat, "estrela")

## Painel de detalhes (nome, raridade, descrição) usado no inventário e na loja.
static func painel_detalhes(it: Dictionary) -> PanelContainer:
	var p := Tema.painel(12)
	p.custom_minimum_size = Vector2(250, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	v.add_child(Tema.rotulo(it.nome, 24))
	var r: int = it.r
	v.add_child(Tema.rotulo("◆ " + Catalogo.RARIDADES[r], 15, Catalogo.COR_RARIDADE[r]))
	var d := Tema.rotulo(it.desc, 15, Tema.TEXTO_2, false)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD
	d.custom_minimum_size = Vector2(226, 0)
	v.add_child(d)
	return p
