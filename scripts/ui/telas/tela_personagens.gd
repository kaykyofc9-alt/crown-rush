extends TelaBase
## Personagens: por enquanto só o Ghost está disponível. Os outros espaços ficam
## bloqueados como "em breve" (sem habilidades inventadas que mexam no equilíbrio).

func titulo_tela() -> String:
	return "PERSONAGENS"

func categorias() -> Array:
	return [["todos", "TODOS", "amigos"], ["ofensivo", "OFENSIVO", "espada"], ["suporte", "SUPORTE", "cruz"],
		["defensivo", "DEFENSIVO", "escudo"], ["tatico", "TÁTICO", "mira"]]

func _categoria(id: String) -> void:
	lobby.posicionar_personagem(0.62)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	conteudo.add_child(col)
	var grade := GridContainer.new()
	grade.columns = 3
	grade.add_theme_constant_override("h_separation", 10)
	grade.add_theme_constant_override("v_separation", 10)
	col.add_child(grade)
	if id in ["todos", "tatico"]:
		var g := cartao("Ghost", 3, "pessoa", Catalogo.cor_item(Perfil.equipado_em("skins")), Perfil.personagem == "ghost", false, Vector2(120, 140))
		grade.add_child(g)
	for i in (5 if id == "todos" else 2):
		var c := cartao("Em breve", 0, "pessoa", Color(0.4, 0.4, 0.45), false, true, Vector2(120, 140))
		c.pressed.connect(func() -> void: lobby.mostrar_toast("Novo personagem chega numa próxima temporada."))
		grade.add_child(c)
	if id in ["todos", "tatico"]:
		var info := Tema.painel(14)
		info.custom_minimum_size = Vector2(390, 0)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		info.add_child(v)
		v.add_child(Tema.rotulo("GHOST", 32))
		v.add_child(Tema.rotulo("TÁTICO • TEMPORADA 1", 15, Tema.AMARELO))
		var d := Tema.rotulo("Operador silencioso das ruas de Yamatō. Equilibrado: sem habilidade especial ativa nesta temporada, joga com as mesmas regras de todos.", 15, Tema.TEXTO_2, false)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD
		d.custom_minimum_size = Vector2(360, 0)
		v.add_child(d)
		var b := Tema.botao("SELECIONADO", "escuro", 20)
		b.disabled = true
		v.add_child(b)
		col.add_child(info)
