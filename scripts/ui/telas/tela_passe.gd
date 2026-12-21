extends TelaBase
## Passe "Temporada 1 — YAMATŌ": barra de XP, trilha gratuita e Elite (ativada com
## diamantes do jogo), resgate de recompensas e missões diárias/semanais.

func titulo_tela() -> String:
	return "PASSE • TEMPORADA 1 — YAMATŌ"

func categorias() -> Array:
	return [["recompensas", "RECOMPENSAS", "estrela"], ["missoes", "MISSÕES", "check"]]

func _categoria(id: String) -> void:
	lobby.mostrar_personagem(false)
	if id == "missoes":
		_missoes()
		return
	var v := VBoxContainer.new()
	v.anchor_right = 1.0
	v.add_theme_constant_override("separation", 10)
	conteudo.add_child(v)
	# cabeçalho: nível e barra de XP
	var cab := HBoxContainer.new()
	cab.add_theme_constant_override("separation", 14)
	v.add_child(cab)
	cab.add_child(Tema.rotulo("NÍVEL %d / %d" % [Perfil.passe_nivel, Perfil.NIVEIS_PASSE], 24, Tema.AMARELO))
	var barra := ProgressBar.new()
	barra.show_percentage = false
	barra.custom_minimum_size = Vector2(360, 16)
	barra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	barra.max_value = Perfil.XP_POR_NIVEL_PASSE
	barra.value = Perfil.passe_xp
	barra.add_theme_stylebox_override("background", Tema.caixa(Color(0, 0, 0, 0.6), 6))
	barra.add_theme_stylebox_override("fill", Tema.caixa(Tema.AMARELO, 6))
	cab.add_child(barra)
	cab.add_child(Tema.rotulo("%d / %d XP" % [Perfil.passe_xp, Perfil.XP_POR_NIVEL_PASSE], 16, Tema.TEXTO_2, false))
	if not Perfil.passe_elite:
		var b := Tema.botao("ATIVAR ELITE  ◆ %d" % Catalogo.PRECO_ELITE, "primario", 18)
		b.pressed.connect(func() -> void:
			if Perfil.diamantes < Catalogo.PRECO_ELITE:
				lobby.mostrar_toast("Diamantes insuficientes.")
				return
			lobby.confirmar("Ativar o Passe Elite por %d diamantes?" % Catalogo.PRECO_ELITE, func() -> void:
				var erro := Perfil.ativar_elite()
				lobby.mostrar_toast(erro if erro != "" else "Passe Elite ativado!")
				escolher(cat_atual)))
		cab.add_child(b)
	else:
		cab.add_child(Tema.rotulo("ELITE ATIVO", 20, Tema.ROXO))
	# trilhas em rolagem horizontal
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 330)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var colunas := HBoxContainer.new()
	colunas.add_theme_constant_override("separation", 8)
	scroll.add_child(colunas)
	var rotulos := VBoxContainer.new()
	rotulos.add_theme_constant_override("separation", 8)
	rotulos.add_child(Tema.rotulo(" ", 16))
	var lg := Tema.rotulo("GRÁTIS", 16, Tema.TEXTO_2)
	lg.custom_minimum_size = Vector2(80, 130)
	lg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rotulos.add_child(lg)
	var le := Tema.rotulo("ELITE", 16, Tema.AMARELO)
	le.custom_minimum_size = Vector2(80, 130)
	le.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rotulos.add_child(le)
	colunas.add_child(rotulos)
	for n in range(1, Perfil.NIVEIS_PASSE + 1):
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 8)
		var ln := Tema.rotulo(str(n), 16, Tema.AMARELO if n <= Perfil.passe_nivel else Tema.TEXTO_2)
		ln.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(ln)
		c.add_child(_recompensa("g", n))
		c.add_child(_recompensa("e", n))
		colunas.add_child(c)
	# rola até o nível atual
	scroll.ready.connect(func() -> void: scroll.scroll_horizontal = maxi(0, (Perfil.passe_nivel - 3) * 118), CONNECT_ONE_SHOT)

func _recompensa(trilha: String, n: int) -> Control:
	var r := Catalogo.recompensa_passe(trilha, n)
	var tam := Vector2(110, 130)
	if r.is_empty():
		var vazio := Control.new()
		vazio.custom_minimum_size = tam
		return vazio
	var raridade := 0
	var icone := "moeda"
	var cor := Color.WHITE
	match r.tipo:
		"diamante":
			icone = "diamante"
			raridade = 2
		"ouro":
			raridade = 1
		"item":
			var it := Catalogo.item(r.id)
			raridade = it.r
			icone = icone_cat(it.cat)
			cor = it.cor
	var chave := "%s%d" % [trilha, n]
	var pego := Perfil.passe_resgatado.has(chave)
	var bloqueado := n > Perfil.passe_nivel or (trilha == "e" and not Perfil.passe_elite)
	var c := cartao(r.nome, raridade, icone, cor, pego, bloqueado, tam)
	if not pego and not bloqueado:
		# disponível: brilho amarelo pulsando
		var sb := Tema.caixa(Color(Catalogo.COR_RARIDADE[raridade].darkened(0.3), 0.95), 8, 3, Tema.AMARELO)
		c.add_theme_stylebox_override("normal", sb)
		var tw := c.create_tween().set_loops()
		tw.tween_property(c, "modulate", Color(1.25, 1.25, 1.1), 0.6)
		tw.tween_property(c, "modulate", Color.WHITE, 0.6)
	c.pressed.connect(func() -> void:
		if pego:
			lobby.mostrar_toast("Já resgatado.")
		elif trilha == "e" and not Perfil.passe_elite:
			lobby.mostrar_toast("Recompensa do Passe Elite.")
		elif n > Perfil.passe_nivel:
			lobby.mostrar_toast("Alcance o nível %d do passe para resgatar." % n)
		elif Perfil.resgatar_passe(trilha, n):
			lobby.mostrar_toast("Resgatado: %s" % r.nome)
			escolher(cat_atual))
	return c

func _missoes() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	conteudo.add_child(v)
	for m in Catalogo.MISSOES:
		var p := Tema.painel(12)
		p.custom_minimum_size = Vector2(760, 0)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		p.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(Tema.rotulo(m.freq.to_upper(), 13, Tema.AMARELO))
		info.add_child(Tema.rotulo(m.nome, 20))
		var prog := int(Perfil.missoes.get(m.id, 0))
		var barra := ProgressBar.new()
		barra.show_percentage = false
		barra.custom_minimum_size = Vector2(400, 10)
		barra.max_value = m.meta
		barra.value = prog
		barra.add_theme_stylebox_override("background", Tema.caixa(Color(0, 0, 0, 0.6), 4))
		barra.add_theme_stylebox_override("fill", Tema.caixa(Tema.AZUL, 4))
		info.add_child(barra)
		h.add_child(Tema.rotulo("%d / %d" % [prog, m.meta], 18))
		h.add_child(Tema.rotulo("+%d XP" % m.xp, 18, Tema.AMARELO))
		var feito := Perfil.missoes.has(m.id + "_ok")
		var b := Tema.botao("RESGATADO" if feito else "RESGATAR", "primario" if prog >= m.meta and not feito else "escuro", 16)
		b.custom_minimum_size = Vector2(140, 44)
		b.disabled = feito or prog < m.meta
		var mid: String = m.id
		b.pressed.connect(func() -> void:
			if Perfil.resgatar_missao(mid):
				lobby.mostrar_toast("+%d XP do passe!" % m.xp)
				escolher(cat_atual))
		h.add_child(b)
		v.add_child(p)
