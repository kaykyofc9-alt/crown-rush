extends TelaBase
## Loja: destaques em carrossel, itens por categoria, pacotes e troca de diamantes por ouro.
## Só moedas do jogo (sem dinheiro real). Toda compra pede confirmação, confere o saldo
## e impede comprar duas vezes o mesmo item.

var _carrossel_i := 0
var _carrossel: Control
var _timer: Timer

func titulo_tela() -> String:
	return "LOJA"

func categorias() -> Array:
	return [["destaques", "DESTAQUES", "estrela"], ["personagens", "PERSONAGENS", "pessoa"], ["skins", "SKINS", "pessoa"],
		["armas", "ARMAS", "arma"], ["emotes", "EMOTES", "emote"], ["mochilas", "MOCHILAS", "mochila"],
		["paraquedas", "PARAQUEDAS", "paraquedas"], ["pacotes", "PACOTES", "ingresso"], ["moedas", "MOEDAS", "moeda"]]

func _categoria(id: String) -> void:
	lobby.mostrar_personagem(false)
	if _timer:
		_timer.queue_free()
		_timer = null
	match id:
		"destaques": _destaques()
		"pacotes": _pacotes()
		"moedas": _moedas()
		"personagens": _personagens()
		_: _grade(Catalogo.da_categoria(id))

func _preco(it: Dictionary) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(Tema.IconeRect.new("diamante" if it.moeda == "diamante" else "moeda", Color.WHITE, 20))
	h.add_child(Tema.rotulo(lobby.milhar(it.preco), 17))
	return h

func _comprar_item(it: Dictionary) -> void:
	if Perfil.tem(it.id):
		lobby.mostrar_toast("Você já possui este item.")
		return
	if Perfil.saldo(it.moeda) < int(it.preco):
		lobby.mostrar_toast("Saldo insuficiente.")
		return
	var moeda := "diamantes" if it.moeda == "diamante" else "de ouro"
	lobby.confirmar("Comprar %s por %s %s?" % [it.nome, lobby.milhar(it.preco), moeda], func() -> void:
		var erro := Perfil.comprar(it.id)
		lobby.mostrar_toast(erro if erro != "" else "%s comprado! Equipe no Inventário." % it.nome)
		escolher(cat_atual))

func _grade(itens: Array) -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	conteudo.add_child(scroll)
	var grade := GridContainer.new()
	grade.columns = 6
	grade.add_theme_constant_override("h_separation", 12)
	grade.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grade)
	for it in itens:
		if int(it.preco) == 0:
			continue
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		var c := cartao(it.nome, it.r, icone_cat(it.cat), it.cor, false, false, Vector2(140, 150))
		var item: Dictionary = it
		c.pressed.connect(func() -> void: _comprar_item(item))
		v.add_child(c)
		if Perfil.tem(it.id):
			var l := Tema.rotulo("ADQUIRIDO", 15, Color(0.4, 1, 0.5))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
		else:
			var p := _preco(it)
			p.alignment = BoxContainer.ALIGNMENT_CENTER
			v.add_child(p)
		grade.add_child(v)

func _destaques() -> void:
	_carrossel = Control.new()
	_carrossel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_carrossel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conteudo.add_child(_carrossel)
	_mostrar_destaque()
	_timer = Timer.new()
	_timer.wait_time = 5.0
	_timer.autostart = true
	_timer.timeout.connect(func() -> void:
		_carrossel_i += 1
		_mostrar_destaque())
	add_child(_timer)

func _mostrar_destaque() -> void:
	for c in _carrossel.get_children():
		c.queue_free()
	var pac: Dictionary = Catalogo.PACOTES[_carrossel_i % Catalogo.PACOTES.size()]
	var banner := PanelContainer.new()
	banner.anchor_right = 1.0
	banner.custom_minimum_size = Vector2(0, 280)
	var g := Gradient.new()
	g.set_color(0, Color(pac.cor, 0.95))
	g.set_color(1, Color(0.1, 0.05, 0.25, 0.95))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(1, 0.6)
	var sb := StyleBoxTexture.new()
	sb.texture = gt
	sb.content_margin_left = 24
	sb.content_margin_top = 18
	banner.add_theme_stylebox_override("panel", sb)
	_carrossel.add_child(banner)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	banner.add_child(v)
	v.add_child(Tema.rotulo(pac.sub, 18, Tema.AMARELO))
	v.add_child(Tema.rotulo(pac.nome, 46))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	for iid in pac.itens:
		var it := Catalogo.item(iid)
		h.add_child(cartao(it.nome, it.r, icone_cat(it.cat), it.cor, false, Perfil.tem(iid), Vector2(110, 120)))
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 14)
	v.add_child(linha)
	var b := Tema.botao("COMPRAR", "primario", 22)
	b.custom_minimum_size = Vector2(200, 52)
	b.pressed.connect(func() -> void: _comprar_pacote(pac))
	linha.add_child(b)
	linha.add_child(_preco(pac))
	Tema.entrar(banner, Vector2(60, 0))
	# indicadores do carrossel + setas
	var pontos := HBoxContainer.new()
	pontos.position = Vector2(20, 300)
	pontos.add_theme_constant_override("separation", 8)
	_carrossel.add_child(pontos)
	var ant := Tema.botao("‹", "escuro", 22)
	ant.pressed.connect(func() -> void:
		_carrossel_i += Catalogo.PACOTES.size() - 1
		_mostrar_destaque())
	pontos.add_child(ant)
	for i in Catalogo.PACOTES.size():
		var p := ColorRect.new()
		p.custom_minimum_size = Vector2(28 if i == _carrossel_i % Catalogo.PACOTES.size() else 12, 8)
		p.color = Tema.AMARELO if i == _carrossel_i % Catalogo.PACOTES.size() else Color(1, 1, 1, 0.4)
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pontos.add_child(p)
	var prox := Tema.botao("›", "escuro", 22)
	prox.pressed.connect(func() -> void:
		_carrossel_i += 1
		_mostrar_destaque())
	pontos.add_child(prox)
	# ofertas em destaque (os itens mais raros ainda não comprados)
	var lbl := Tema.rotulo("OFERTAS", 22, Tema.AMARELO)
	lbl.position = Vector2(0, 350)
	_carrossel.add_child(lbl)
	var linha2 := HBoxContainer.new()
	linha2.position = Vector2(0, 384)
	linha2.add_theme_constant_override("separation", 12)
	_carrossel.add_child(linha2)
	var ofertas := Catalogo.ITENS.filter(func(it: Dictionary) -> bool: return int(it.preco) > 0 and not Perfil.tem(it.id))
	ofertas.sort_custom(func(a: Dictionary, b2: Dictionary) -> bool: return a.r > b2.r)
	for it in ofertas.slice(0, 6):
		var c := cartao(it.nome, it.r, icone_cat(it.cat), it.cor, false, false, Vector2(116, 120))
		var item: Dictionary = it
		c.pressed.connect(func() -> void: _comprar_item(item))
		linha2.add_child(c)

func _comprar_pacote(pac: Dictionary) -> void:
	var faltam: Array = pac.itens.filter(func(i: String) -> bool: return not Perfil.tem(i))
	if faltam.is_empty():
		lobby.mostrar_toast("Você já possui todos os itens deste pacote.")
		return
	if Perfil.saldo(pac.moeda) < int(pac.preco):
		lobby.mostrar_toast("Saldo insuficiente.")
		return
	var moeda := "diamantes" if pac.moeda == "diamante" else "de ouro"
	lobby.confirmar("Comprar %s por %s %s?" % [pac.nome, lobby.milhar(pac.preco), moeda], func() -> void:
		if Perfil.saldo(pac.moeda) < int(pac.preco):
			lobby.mostrar_toast("Saldo insuficiente.")
			return
		if pac.moeda == "diamante":
			Perfil.diamantes -= int(pac.preco)
		else:
			Perfil.ouro -= int(pac.preco)
		for i in faltam:
			Perfil.possui[i] = true
		Perfil.salvar()
		lobby.mostrar_toast("%s comprado!" % pac.nome)
		escolher(cat_atual))

func _pacotes() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	conteudo.add_child(h)
	for pac in Catalogo.PACOTES:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Tema.caixa(Color(pac.cor.darkened(0.5), 0.92), 10, 2, pac.cor, 14))
		p.custom_minimum_size = Vector2(300, 0)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		p.add_child(v)
		v.add_child(Tema.rotulo(pac.nome, 24))
		v.add_child(Tema.rotulo(pac.sub, 14, Tema.AMARELO))
		for iid in pac.itens:
			var it := Catalogo.item(iid)
			var l := Tema.rotulo(("✓ " if Perfil.tem(iid) else "• ") + it.nome, 16, Catalogo.COR_RARIDADE[it.r], false)
			v.add_child(l)
		v.add_child(_preco(pac))
		var b := Tema.botao("COMPRAR", "primario", 20)
		var pp: Dictionary = pac
		b.pressed.connect(func() -> void: _comprar_pacote(pp))
		v.add_child(b)
		h.add_child(p)

func _moedas() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	conteudo.add_child(v)
	var aviso := Tema.rotulo("Troque diamantes por ouro. Diamantes são ganhos subindo de nível, no passe e nas missões — não há compras com dinheiro real.", 16, Tema.TEXTO_2, false)
	aviso.autowrap_mode = TextServer.AUTOWRAP_WORD
	aviso.custom_minimum_size = Vector2(700, 0)
	v.add_child(aviso)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	for t in Catalogo.TROCAS:
		var p := Tema.painel(16)
		p.custom_minimum_size = Vector2(220, 0)
		var c := VBoxContainer.new()
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_theme_constant_override("separation", 8)
		p.add_child(c)
		var ic := Tema.IconeRect.new("moeda", Color.WHITE, 64)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(ic)
		var l := Tema.rotulo(lobby.milhar(t.ouro) + " OURO", 24, Tema.AMARELO)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(l)
		var b := Tema.botao("◆ %d" % t.diamantes, "primario", 20)
		var tt: Dictionary = t
		b.pressed.connect(func() -> void:
			if Perfil.diamantes < int(tt.diamantes):
				lobby.mostrar_toast("Diamantes insuficientes.")
				return
			lobby.confirmar("Trocar %d diamantes por %s de ouro?" % [tt.diamantes, lobby.milhar(tt.ouro)], func() -> void:
				if Perfil.diamantes < int(tt.diamantes):
					return
				Perfil.diamantes -= int(tt.diamantes)
				Perfil.ouro += int(tt.ouro)
				Perfil.salvar()
				lobby.mostrar_toast("Troca feita!")))
		c.add_child(b)
		h.add_child(p)

func _personagens() -> void:
	var l := Tema.rotulo("Novos personagens chegam nas próximas temporadas. Por enquanto, o Ghost tem várias skins na aba SKINS.", 18, Tema.TEXTO_2, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(700, 0)
	conteudo.add_child(l)
	var b := Tema.botao("VER SKINS DO GHOST", "primario", 20)
	b.position = Vector2(0, 70)
	b.custom_minimum_size = Vector2(300, 52)
	b.pressed.connect(func() -> void: escolher("skins"))
	conteudo.add_child(b)
