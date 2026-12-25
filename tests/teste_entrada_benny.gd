extends Node
## Entrada do Benny no lobby: clica no cartão de verdade, mede os quadros e confere que o
## lobby volta igual (fim normal, pular, voltar do Android, trocar de personagem, segundo plano).
##   godot --path . res://tests/teste_entrada_benny.tscn -- --sem-perfil [--q 0..3] [--so-medir] [--fotos pasta]
var m: Node
var falhas := 0
var _ms: Array[float] = []
var _ini := {}

func ok(c: bool, o: String) -> void:
	print("ENTRADA ", "ok   " if c else "FALHA ", o)
	if not c:
		falhas += 1

func espera(s: float) -> void:
	await get_tree().create_timer(s).timeout

func clicar(p: Vector2) -> void:
	for d in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = d
		e.position = get_viewport().get_screen_transform() * p
		e.global_position = e.position
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame

func cartao(nome: String) -> Button:
	for l: Label in m._tela.find_children("*", "Label", true, false):
		if l.text.to_lower() == nome.to_lower():
			var n: Node = l
			while n and not n is Button:
				n = n.get_parent()
			if n:
				return n
	return null

func retrato_lobby() -> Dictionary:
	var r := {"cam": m._cam.position, "ui": m._ui.modulate.a, "nos": m._palco.get_child_count(), "filhos": m.get_child_count(), "pos": m.personagem.position}
	for c in m.get_children():
		if c is DirectionalLight3D:
			r["luz%d" % c.get_index()] = c.light_energy
		if c is WorldEnvironment:
			r["amb"] = c.environment.ambient_light_energy
	return r

func igual(o: String) -> void:
	await espera(1.3)
	var e := retrato_lobby()
	var dif := []
	for k in _ini:
		if (_ini[k] is Vector3 and not _ini[k].is_equal_approx(e[k])) or (not _ini[k] is Vector3 and absf(_ini[k] - e[k]) > 0.001):
			dif.append([k, _ini[k], e[k]])
	ok(dif.is_empty() and m.is_processing() and m.personagem.visible and not is_instance_valid(m.entrada), "lobby igual depois de %s %s" % [o, dif])

func media(s: float) -> float:
	_ms.clear()
	await espera(s)
	var a := _ms.duplicate()
	a.sort()
	var soma := 0.0
	for x: float in a:
		soma += x
	print("ENTRADA   media %.1f ms, pior %.1f ms, %d quadros" % [soma / a.size(), a[-1], a.size()])
	return soma / a.size()

func _process(dt: float) -> void:
	_ms.append(dt * 1000.0)

func _ready() -> void:
	var arg := OS.get_cmdline_user_args()
	if "--q" in arg:
		Settings.quality = int(arg[arg.find("--q") + 1])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Perfil.personagem = "ghost"
	m = load("res://scenes/main_menu.tscn").instantiate()
	add_child(m)
	await espera(5.0)
	ok(m.entrada == null, "não toca ao abrir o lobby")
	m.abrir("personagens")
	await espera(1.5)
	while m.get_children().any(func(c: Node) -> bool: return c is CanvasLayer and c.layer > 50):
		await espera(0.2)
	_ini = retrato_lobby()
	await media(1.5)
	var b := cartao("Benny")
	ok(b != null, "cartão do Benny")
	_ms.clear()
	await clicar(b.get_global_rect().get_center())
	ok(is_instance_valid(m.entrada) and Perfil.personagem == "benny", "clique no cartão começa a entrada")
	if not is_instance_valid(m.entrada):
		get_tree().quit(1)
		return
	await espera(0.5)
	print("ENTRADA   começo: pior quadro %.0f ms" % _ms.max())
	var fotos: String = arg[arg.find("--fotos") + 1] if "--fotos" in arg else ""
	if fotos != "":
		for q: float in [0.7, 1.6, 2.8, 3.3, 4.6, 5.8, 6.6, 7.2]:
			while is_instance_valid(m.entrada) and m.entrada.t < q:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/j%d.jpg" % [fotos, int(q * 10)])
	else:
		await espera(1.4)
		await media(2.5)
		var som: AudioStreamPlayer = m.entrada._som
		ok(som.playing and absf(som.get_playback_position() - m.entrada.t) < 0.15, "som junto com a imagem (%.2f / %.2f)" % [som.get_playback_position(), m.entrada.t])
	while is_instance_valid(m.entrada) and not m.entrada._acabou:
		await get_tree().process_frame
	if fotos != "":
		for i in 3:
			await espera(0.32)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/j9%d.jpg" % [fotos, i])
	await igual("terminar")
	if not "--so-medir" in arg and fotos == "":
		await clicar(cartao("Benny").get_global_rect().get_center())
		await espera(1.0)
		await clicar(Vector2(300, 300))
		await igual("pular com um toque")
		await clicar(cartao("Benny").get_global_rect().get_center())
		await espera(0.8)
		m.voltar()
		ok(m._tela != null, "voltar do Android pula a cena, sem fechar a aba")
		await igual("voltar")
		await clicar(cartao("Benny").get_global_rect().get_center())
		await espera(0.8)
		m.entrada.pular()
		await espera(0.3)
		await clicar(cartao("Aurora").get_global_rect().get_center())
		ok(Perfil.personagem == "aurora", "troca logo depois de pular")
		await igual("trocar para a Aurora")
		await clicar(cartao("Benny").get_global_rect().get_center())
		await espera(0.8)
		m.entrada.pular()
		await espera(0.25)
		await clicar(cartao("Benny").get_global_rect().get_center())
		ok(is_instance_valid(m.entrada), "tocar de novo enquanto as mãos saem do bolso")
		await espera(0.8)
		m.entrada.notification(NOTIFICATION_APPLICATION_PAUSED)
		await igual("ir para segundo plano")
	print("ENTRADA falhas=%d" % falhas)
	get_tree().quit(falhas)
