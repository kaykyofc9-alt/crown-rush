extends Node
## Fluxo completo: partida -> jogador eliminado -> tela de resultado -> "Voltar ao menu" ->
## menu -> segunda partida (pela tela de carregamento) -> vitória forçada -> resultado -> menu.
## Guarda e devolve crown_perfil.cfg e crown_settings.cfg (a partida soma XP/ouro no perfil).
## Uso: godot --path . res://tests/teste_fluxo_partida.tscn
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var _guardado := {}
var _falhas := 0

func _ok(c: bool, txt: String) -> void:
	if not c:
		_falhas += 1
	print(("OK    " if c else "FALHA ") + txt)

func _guardar() -> void:
	for a in ARQS:
		if FileAccess.file_exists(a):
			_guardado[a] = FileAccess.get_file_as_bytes(a)

func _devolver() -> void:
	for a in ARQS:
		if _guardado.has(a):
			var f := FileAccess.open(a, FileAccess.WRITE)
			f.store_buffer(_guardado[a])
			f.close()

func _ready() -> void:
	_guardar()
	get_tree().create_timer(300.0).timeout.connect(func() -> void:
		print("FALHA tempo esgotado")
		_devolver()
		get_tree().quit(1))
	await get_tree().process_frame
	# este nó sai da cena atual para sobreviver às trocas de cena
	var raiz := get_tree().root
	get_parent().remove_child.call_deferred(self)
	raiz.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	await _rodar()
	print("FLUXO_FIM falhas=%d" % _falhas)
	_devolver()
	get_tree().quit()

func _esperar_cena(nome_script: String, limite: float, diferente_de: Node = null) -> Node:
	var t := 0.0
	while t < limite:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		var c := get_tree().current_scene
		if c and c != diferente_de and is_instance_valid(c) and c.get_script() and (c.get_script() as Script).resource_path.ends_with(nome_script):
			return c
	return null

func _partida(m: Node, vitoria: bool) -> void:
	await get_tree().create_timer(3.0).timeout
	if m.aquecendo:
		m._fechar_sala()
	await get_tree().create_timer(1.0).timeout
	var p: Actor = m.player
	_ok(p != null and p.alive, "partida começou com o jogador vivo")
	var hud: HUD = m.hud
	if vitoria:
		for a: Actor in m.actors:
			if a != p and a.alive:
				a.take_damage(99999.0, p, false, "Teste", true)
	else:
		p.take_damage(99999.0, null, false, "Teste", true)
	var t := 0.0
	while t < 10.0 and hud._end_panel == null:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	_ok(hud._end_panel != null, "tela de resultado aparece (%s)" % ("vitória" if vitoria else "eliminado"))
	_ok(m.finished, "partida marcada como encerrada")
	await get_tree().create_timer(1.0).timeout

func _rodar() -> void:
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	var m := await _esperar_cena("match_controller.gd", 60.0)
	_ok(m != null, "cena da partida carregou")
	if m == null:
		return
	await _partida(m, false)
	var xp0: int = Perfil.xp + Perfil.nivel * 100000
	m.hud._go_menu()
	var menu := await _esperar_cena("main_menu.gd", 30.0)
	_ok(menu != null, "voltar ao menu abre o menu")
	if menu == null:
		return
	await get_tree().create_timer(2.0).timeout
	TelaCarregando.iniciar(get_tree(), "res://scenes/match.tscn")
	var m2 := await _esperar_cena("match_controller.gd", 90.0)
	_ok(m2 != null, "segunda partida carrega pela tela de carregamento")
	if m2 == null:
		return
	await _partida(m2, true)
	_ok(Perfil.xp + Perfil.nivel * 100000 > xp0, "vitória soma XP no perfil")
	m2.hud._go_menu()
	_ok(await _esperar_cena("main_menu.gd", 30.0) != null, "volta ao menu depois da vitória")
	await get_tree().create_timer(1.0).timeout
