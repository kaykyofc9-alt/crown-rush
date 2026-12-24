extends Node
## Trilha sonora do começo ao fim: lobby, abas, volumes, segundo plano, loop, sala de espera,
## combate sem música, derrota, vitória (uma vez só), volta ao lobby e partidas seguidas.
## Uso: godot --headless --path . res://tests/teste_musica.tscn -- --com-musica   (tempo real)
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var _guardado := {}
var falhas := 0
var M: Node

func _ok(c: bool, t: String) -> void:
	falhas += 0 if c else 1
	print(("OK    " if c else "FALHA ") + t)

func _s(t: float) -> void:
	await get_tree().create_timer(t, true).timeout

func _cena() -> Node:
	while get_tree().current_scene == null or get_tree().current_scene == self:
		await get_tree().process_frame
	return get_tree().current_scene

func _ir(c: String) -> Node:
	get_tree().change_scene_to_file(c)
	await get_tree().process_frame
	await get_tree().process_frame
	return await _cena()

func _tocadores() -> int:
	var n := 0
	for p: AudioStreamPlayer in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		n += 1 if p.bus == "Musica" else 0
	return n

func _efeitos() -> int:
	return AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Efeitos"))

func _ready() -> void:
	M = get_node("/root/MusicManager")
	for a in ARQS:
		_guardado[a] = FileAccess.get_file_as_bytes(a) if FileAccess.file_exists(a) else null
	Settings.musica_ligada = true
	Settings.vol_musica = 0.7
	Settings.vol_musica_lobby = 0.4
	Settings.vol_musica_vitoria = 0.75
	Settings.master_volume = 0.8
	Settings.participantes = 50
	Settings.apply()
	# este nó precisa sobreviver às trocas de cena
	await get_tree().process_frame
	get_tree().current_scene = null
	await _rodar()
	for a in ARQS:
		if _guardado[a] != null:
			FileAccess.open(a, FileAccess.WRITE).store_buffer(_guardado[a])
	print("MUSICA_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas else 0)

func _rodar() -> void:
	var p: AudioStreamPlayer = M._player
	var mem := OS.get_static_memory_usage()
	var menu := await _ir("res://scenes/main_menu.tscn")
	await _s(0.7)
	_ok(M.estado == M.Estado.LOBBY and p.playing and M._fade > 0.05 and M._fade < 0.95, "lobby começa subindo (fade %.2f)" % M._fade)
	await _s(1.6)
	_ok(is_equal_approx(M._fade, 1.0) and absf(p.volume_db - linear_to_db(0.4)) < 0.01, "lobby no volume escolhido (%.1f dB)" % p.volume_db)
	for t: String in menu.TELAS:
		menu.abrir(t)
		await _s(0.1)
	menu.fechar_tela()
	_ok(M.inicios.lobby == 1 and p.playing and _tocadores() == 1, "abas do menu não reiniciam nem duplicam")
	Settings.vol_musica_lobby = 0.9
	Settings.apply()
	_ok(absf(p.volume_db - linear_to_db(0.9)) < 0.01, "volume muda na hora")
	Settings.vol_musica_lobby = 0.0
	Settings.apply()
	_ok(p.stream_paused, "volume zero = silêncio de verdade")
	Settings.vol_musica_lobby = 0.4
	Settings.apply()
	_ok(not p.stream_paused and p.playing, "volta do zero sem reiniciar")
	Settings.musica_ligada = false
	Settings.apply()
	_ok(not p.playing and p.stream == null, "música desligada")
	Settings.musica_ligada = true
	Settings.apply()
	await _s(0.3)
	_ok(p.playing and M._tocando == "lobby", "música religada no lobby")
	M.notification(NOTIFICATION_APPLICATION_PAUSED)
	await _s(0.2)
	var pos := p.get_playback_position()
	await _s(0.5)
	_ok(p.stream_paused and absf(p.get_playback_position() - pos) < 0.05, "segundo plano para a música")
	M.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _s(0.3)
	_ok(p.playing and p.get_playback_position() >= pos and p.get_playback_position() < pos + 1.0, "volta do segundo plano no mesmo ponto")
	p.seek(p.stream.get_length() - 0.6)
	await _s(1.6)
	_ok(p.playing and p.get_playback_position() > 4.7 and p.get_playback_position() < 7.0, "loop volta depois da introdução (%.1f s)" % p.get_playback_position())
	# sala de espera e cancelamento
	var n: int = M.inicios.lobby
	var m := await _ir("res://scenes/match.tscn")
	await _s(0.5)
	_ok(m.aquecendo and p.playing and M._tocando == "lobby", "sala de espera mantém a música")
	m.hud._go_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	await _cena()
	await _s(0.4)
	_ok(M.inicios.lobby == n and p.playing, "cancelar a espera não reinicia a música")
	# partida, derrota
	m = await _ir("res://scenes/match.tscn")
	m._fechar_sala()
	await _s(0.5)
	_ok(M.estado == M.Estado.MATCH and p.playing and M._fade < 0.95 and M._fade > 0.2, "partida começa: música sumindo (%.2f)" % M._fade)
	await _s(1.4)
	_ok(not p.playing and p.stream == null and M._vitoria != null, "combate sem música, vitória pronta na memória")
	m.player.state = Actor.State.GROUND
	m.player.take_damage(9999.0, null, false, "Queda", true)
	await _s(3.2)
	_ok(M.inicios.vitoria == 0 and not p.playing, "derrota não toca música")
	m.hud._go_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	await _cena()
	await _s(1.0)
	_ok(M._tocando == "lobby" and M.inicios.lobby == n + 1, "de volta ao lobby a música recomeça")
	# duas vitórias seguidas
	for v in 2:
		m = await _ir("res://scenes/match.tscn")
		m._fechar_sala()
		await _s(1.8)
		var ef := _efeitos()
		var t0 := Time.get_ticks_usec()
		m._finish(true, 1)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		await _s(0.25)
		_ok(M.estado == M.Estado.VICTORY and p.playing and absf(p.volume_db - linear_to_db(0.75)) < 0.01 and ms < 8.0, "vitória %d: música na hora, sem travar (%.1f ms)" % [v + 1, ms])
		M.play_victory_music("local_%d" % m.get_instance_id())
		_ok(M.inicios.vitoria == v + 1 and _tocadores() == 1, "aviso repetido não toca de novo")
		await _s(1.8)
		_ok(m.hud._end_panel != null and _efeitos() == ef + 1 and m.hud._lobby_t > 150.0, "tela de vitória aberta, efeitos abaixados, espera a música")
		if v == 0:
			m.hud._go_menu()
			_ok(M._tocando == "vitoria", "sair antes: a vitória some, não corta")
			await get_tree().process_frame
			await get_tree().process_frame
			await _cena()
			await _s(1.6)
			_ok(M._tocando == "lobby" and p.playing and _efeitos() <= ef, "lobby entra depois, efeitos normais")
		else:
			p.seek(p.stream.get_length() - 0.4)
			await _s(1.0)
			_ok(not p.playing and M._tocando == "" and _efeitos() == ef, "vitória termina sozinha, sem loop")
	print("MEMORIA lobby+cena: %.1f MB" % ((OS.get_static_memory_usage() - mem) / 1048576.0))
