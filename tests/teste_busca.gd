extends Node
## JOGAR de verdade: abre o lobby, toca em JOGAR e diz em que partida caiu e em quanto tempo.
##   ... res://tests/teste_busca.tscn -- --sem-perfil [--nome=X] [--fotos=pasta]
var _t0 := 0
var _fila := false
var _foto := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nome="):
			Perfil.nome = a.get_slice("=", 1)
		elif a.begins_with("--fotos="):
			_foto = a.get_slice("=", 1)
	if DisplayServer.get_name() == "headless":
		Engine.max_fps = 60
	Settings.participantes = 50
	Settings.map_id = "yamato"
	Rede.na_fila.connect(func() -> void: print("BUSCA na fila aos %.1f s" % _s()); _fila = true)
	_rodar.call_deferred()

func _s() -> float:
	return (Time.get_ticks_msec() - _t0) / 1000.0

func _rodar() -> void:
	get_tree().current_scene = null       # o teste sobrevive à troca de cenas
	if "--lista-vazia" in OS.get_cmdline_user_args():
		BuscaRede.lista = {"battle_royale": [], "4x4": []}   # como o APK 0.10.7: depende da lista baixada
	var m: Node = load("res://scenes/main_menu.tscn").instantiate()
	get_tree().root.add_child(m)
	get_tree().current_scene = m
	await get_tree().create_timer(2.0).timeout
	_t0 = Time.get_ticks_msec()
	if "--quatro" in OS.get_cmdline_user_args():
		m._ui.find_child("Quatro", true, false).pressed.emit()     # o cartão 4x4 do lobby
	else:
		m._jogar()
	if "--sem-rede-local" in OS.get_cmdline_user_args():
		# como quem está no 4G: só a lista publicada
		var b: BuscaPartida = m._ui.get_children().filter(func(n: Node) -> bool: return n is BuscaPartida)[0]
		b.get_children().filter(func(n: Node) -> bool: return n is BuscaRede)[0].free()
		b._fila = b._fila.filter(func(e: String) -> bool: return e in BuscaRede.enderecos("battle_royale"))
		print("BUSCA lista ", b._fila)
	if _foto != "":
		await get_tree().create_timer(3.0).timeout
		get_viewport().get_texture().get_image().save_jpg(_foto + "/busca.jpg", 0.9)
	var decidiu := -1.0
	while _s() < 80.0:
		await get_tree().process_frame
		if decidiu < 0.0 and get_tree().root.get_children().any(func(n: Node) -> bool: return n is TelaCarregando):
			decidiu = _s()
		var c := get_tree().current_scene
		if c is MatchController:
			await get_tree().create_timer(4.0).timeout
			var pessoas: int = c.actors.filter(func(a: Actor) -> bool: return a.humano).size() if c is PartidaCliente else 1
			print("BUSCA_FIM %s decidiu=%.1f s fila=%s participantes=%d nomes=%s" % ["ONLINE" if c is PartidaCliente else "BOTS", decidiu, _fila, c.actors.size(), c.actors.slice(0, 3).map(func(a: Actor) -> String: return a.display_name)])
			break
	print("FIM_LIMPO")
	Rede.sair()
	get_tree().quit()
