extends TelaBase
## Eventos, Ranking (estatísticas locais) e Missões (atalho para o passe).

func titulo_tela() -> String:
	return {"eventos": "EVENTOS", "ranking": "RANKING", "missoes": "MISSÕES"}.get(nome_tela, "")

func _categoria(_id: String) -> void:
	lobby.mostrar_personagem(false)
	match nome_tela:
		"eventos": _eventos()
		"ranking": _ranking()
		"missoes":
			lobby.abrir("passe", "missoes")

func _eventos() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	conteudo.add_child(h)
	for e in [["FESTIVAL SAKURA", "Toda partida em Yamatō dá XP do passe; complete missões para subir mais rápido.", Color(0.95, 0.4, 0.7), "Ativo"],
			["DESAFIO DA COROA", "Vença uma partida para ganhar 500 de ouro extra (uma vez por dia).", Color(0.95, 0.7, 0.15), "Em breve"],
			["NOITE DE TEMPESTADE", "Partidas noturnas com zona mais rápida.", Color(0.3, 0.35, 0.8), "Em breve"]]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Tema.caixa(Color(e[2].darkened(0.55), 0.92), 10, 2, e[2], 16))
		p.custom_minimum_size = Vector2(300, 260)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		p.add_child(v)
		v.add_child(Tema.rotulo(e[3].to_upper(), 14, Tema.AMARELO))
		v.add_child(Tema.rotulo(e[0], 26))
		var d := Tema.rotulo(e[1], 16, Tema.TEXTO_2, false)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD
		d.custom_minimum_size = Vector2(268, 0)
		v.add_child(d)
		h.add_child(p)
	var nota := Tema.rotulo("O XP do passe é dado no fim de cada partida.", 15, Tema.TEXTO_2, false)
	nota.position = Vector2(0, 290)
	conteudo.add_child(nota)

func _ranking() -> void:
	var p := Tema.painel(20)
	p.custom_minimum_size = Vector2(560, 0)
	conteudo.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(Tema.rotulo("SUAS ESTATÍSTICAS", 24, Tema.AMARELO))
	var s: Dictionary = Perfil.stats
	var taxa := 0.0 if int(s.partidas) == 0 else 100.0 * int(s.vitorias) / int(s.partidas)
	for linha in [["Nível", str(Perfil.nivel)], ["Partidas", str(s.partidas)], ["Vitórias (Coroas)", str(s.vitorias)],
			["Taxa de vitória", "%.1f%%" % taxa], ["Abates", str(s.abates)],
			["Abates por partida", "%.2f" % (0.0 if int(s.partidas) == 0 else float(s.abates) / int(s.partidas))],
			["Melhor colocação", "—" if int(s.melhor) == 0 else "#%d" % int(s.melhor)]]:
		var h := HBoxContainer.new()
		var a := Tema.rotulo(linha[0], 19, Tema.TEXTO_2, false)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(Tema.rotulo(linha[1], 22))
		v.add_child(h)
	var nota := Tema.rotulo("O ranking online chega com o multiplayer.", 15, Tema.TEXTO_2, false)
	v.add_child(nota)
