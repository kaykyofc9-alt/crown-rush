extends TelaBase
## Inventário: itens por categoria com cor de raridade. EQUIPAR salva no perfil
## e a skin aparece na hora no personagem do lobby.

var _sel := ""
var _detalhe: Control

func titulo_tela() -> String:
	return "INVENTÁRIO"

func categorias() -> Array:
	var out := []
	for c in Catalogo.CATEGORIAS:
		out.append([c, Catalogo.NOME_CAT[c], icone_cat(c)])
	return out

func _categoria(id: String) -> void:
	lobby.posicionar_personagem(0.8)
	var scroll := ScrollContainer.new()
	scroll.anchor_right = 0.62
	scroll.anchor_bottom = 1.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	conteudo.add_child(scroll)
	var grade := GridContainer.new()
	grade.columns = 5
	grade.add_theme_constant_override("h_separation", 10)
	grade.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grade)
	var itens := Catalogo.da_categoria(id)
	# primeiro os que o jogador possui
	itens.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(Perfil.tem(a.id)) * 10 + a.r > int(Perfil.tem(b.id)) * 10 + b.r)
	_sel = Perfil.equipado_em(id)
	for it in itens:
		var c := cartao(it.nome, it.r, icone_item(it), it.cor, Perfil.equipado_em(id) == it.id, not Perfil.tem(it.id))
		var iid: String = it.id
		c.pressed.connect(func() -> void: _selecionar(iid))
		grade.add_child(c)
	_selecionar(_sel)

func _selecionar(id: String) -> void:
	_sel = id
	if _detalhe:
		_detalhe.queue_free()
	var it := Catalogo.item(id)
	if it.is_empty():
		return
	_detalhe = Control.new()
	_detalhe.anchor_left = 1.0
	_detalhe.anchor_right = 1.0
	_detalhe.anchor_top = 1.0
	_detalhe.anchor_bottom = 1.0
	_detalhe.offset_left = -270
	_detalhe.offset_top = -190
	_detalhe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conteudo.add_child(_detalhe)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_detalhe.add_child(v)
	v.add_child(painel_detalhes(it))
	var b: Button
	if not Perfil.tem(id):
		b = Tema.botao("VER NA LOJA", "escuro", 20)
		b.pressed.connect(func() -> void: lobby.abrir("loja", it.cat))
	elif Perfil.equipado_em(it.cat) == id:
		b = Tema.botao("EQUIPADO", "escuro", 20)
		b.disabled = true
	else:
		b = Tema.botao("EQUIPAR", "primario", 22)
		b.pressed.connect(func() -> void:
			Perfil.equipar(id)
			if it.cat == "skins":
				lobby.aplicar_cosmeticos()
			lobby.mostrar_toast("%s equipado!" % it.nome)
			escolher(cat_atual))
	b.custom_minimum_size = Vector2(250, 54)
	v.add_child(b)
