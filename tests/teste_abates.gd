extends Node
## Kill Announcer numa partida de verdade: cada conquista, janela de tempo, headshot, eventos
## que não contam, fila de voz, opções desligadas, morte e custo por abate.
## Uso: godot --headless --path . res://tests/teste_abates.tscn -- --sem-espera
##      com uma pasta (e sem --headless) também tira fotos das medalhas.
var m: MatchController
var p: Actor
var k: KillAnnouncerManager
var falhas := 0
var _fila: Array[Actor] = []
var _conq: Array[String] = []
var _ev: Array[Dictionary] = []

func _ok(c: bool, t: String) -> void:
	print(("OK     " if c else "FALHA  ") + t)
	if not c:
		falhas += 1

func _ready() -> void:
	var pasta := ""
	for x in OS.get_cmdline_user_args():
		if not x.begins_with("--"):
			pasta = x
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			Settings.quality = int(a.split("=")[1])
			Settings.apply()
	for o in ["medalhas_abate", "narrador"]:
		Settings.set(o, true)
	Settings.intensidade_medalha = 1.0
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	p = m.player
	k = m.abates
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.set_physics_process(false)
	m.zone.process_mode = Node.PROCESS_MODE_DISABLED
	p.state = Actor.State.GROUND
	p.visible = true
	m.rig.follow_actor(p)
	p.global_position = m.veiculos[0].global_position + Vector3(4, 1, 0)
	for a in m.actors:
		if a != p:
			a.state = Actor.State.GROUND
			_fila.append(a)
	k.achievement_triggered.connect(func(a: Actor, id: String) -> void:
		if a == p:
			_conq.append(id))
	k.elimination_confirmed.connect(func(e: Dictionary) -> void: _ev.append(e))
	_ok(k.audio.faltando().is_empty(), "todas as falas do narrador existem (faltam: %s)" % ", ".join(k.audio.faltando()))
	_ok(AudioServer.get_bus_index("KillAnnouncer") >= 0, "canal de som do narrador existe")
	if "--gravar" in OS.get_cmdline_user_args():
		await _gravar(pasta)
	elif "--custo" in OS.get_cmdline_user_args():
		await _custo()
	elif pasta != "":
		await _fotos(pasta)
	else:
		await _regras()
	print("ABATES_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)

## Grava o som que sai do jogo em 11 abates seguidos (tudo junto, só o narrador e só os efeitos).
## Com --tiros o jogador atira sem parar e há inimigos atirando por perto, como numa troca de tiros.
func _gravar(pasta: String) -> void:
	var recs := {}
	for bus in ["Master", "KillAnnouncer", "Efeitos"]:
		var r := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), r)
		r.set_recording_active(true)
		recs[bus] = r
	if "--tiros" in OS.get_cmdline_user_args():
		var t := Timer.new()
		t.wait_time = 0.1
		t.autostart = true
		t.timeout.connect(func() -> void:
			Sfx.play("rifle", -2.0)
			if randf() < 0.4:
				Sfx.play_at("smg", p.global_position + Vector3(12, 0, 6), -3.0))
		add_child(t)
	_fila.pop_back().take_damage(9999.0, p, false, "Teste")
	await get_tree().create_timer(2.0).timeout
	for i in 10:
		_matar(false)
		await get_tree().create_timer(2.0).timeout
	for bus: String in recs:
		recs[bus].set_recording_active(false)
		recs[bus].get_recording().save_to_wav(pasta + "/jogo_%s.wav" % bus)
	print("       falou: ", ", ".join(k.audio.historico))
	_ok(k.audio.historico.size() == 11, "narrador falou nos 11 abates")

## Abate pelo caminho real: dano da arma até zerar.
func _matar(cabeca: bool) -> Actor:
	var v: Actor = _fila.pop_back()
	v.shield = 0.0
	v.take_damage(9999.0, p, cabeca, "Teste")
	return v

func _regras() -> void:
	# abate de bot contra bot abre a partida: o jogador não recebe First Blood
	var b1: Actor = _fila.pop_back()
	var b2: Actor = _fila.back()
	# queda e tempestade não contam para ninguém
	b1.take_damage(9999.0, null, false, "Tempestade", true)
	_ok(_ev.is_empty(), "morte pela tempestade não é abate")
	_ok(not k.medalha.visible, "nenhuma medalha sem abate do jogador")
	_fila.back().take_damage(5.0, p, true, "Teste")
	_ok(_ev.is_empty() and not k.medalha.visible, "acertar a cabeça sem eliminar não anuncia nada")
	b2.health = 100.0
	var t0 := Time.get_ticks_usec()
	_matar(false)
	_ok(_conq == ["first_blood"] and k.medalha.atual == "normal", "1º abate: First Blood com a caveira branca")
	var esperado := {2: "double_kill", 3: "triple_kill", 4: "quadra_kill", 5: "penta_kill", 6: "unstoppable", 7: "dominating",
		8: "godlike", 9: "legendary", 10: "crown_master", 11: "crown_slayer", 12: "crown_slayer"}
	var pior := 0
	for n in range(2, 13):
		_conq.clear()
		var hs: bool = n in [2, 8]
		t0 = Time.get_ticks_usec()
		var v := _matar(hs)
		pior = maxi(pior, Time.get_ticks_usec() - t0)
		_ok(_conq == [esperado[n]] and k.medalha.atual == ("headshot" if hs else esperado[n]), "%dº abate: %s%s" % [n, esperado[n], " + headshot" if hs else ""])
		if n == 3:
			var antes := _ev.size()
			m._on_actor_died(v, p, "Teste", false)
			m.alive_count += 1
			_ok(_ev.size() == antes, "evento repetido é ignorado")
	print("       maior custo de um abate inteiro (morte, loot, feed e medalha): %.2f ms" % (pior / 1000.0))
	# janela de 10 s: relógio próprio, sem esperar de verdade
	var c := KillStreakTracker.new()
	var cfg := KillAnnouncerManager.CFG
	c.registrar(100.0, cfg)
	_ok(c.registrar(109.9, cfg) == ["double_kill"] and c.registrar(119.8, cfg) == ["triple_kill"], "cada abate reinicia os 10 s")
	_ok(c.registrar(130.0, cfg) == [] and c.multi == 1 and c.streak == 4, "passou de 10 s: zera só o multikill")
	var falou := 0
	for i in 20:
		c.registrar(1000.0 + i * 60.0, cfg)
		if c.streak >= 11 and not c.voz_repetida(cfg):
			falou += 1
	_ok(falou <= 4, "voz do Crown Slayer não repete a cada abate (%d em %d)" % [falou, c.streak - 10])
	# bots contam igual, sem medalha na tela do jogador
	await get_tree().create_timer(2.2).timeout
	_ok(not k.medalha.visible, "medalha some sozinha")
	var bot: Actor = _fila.pop_back()
	for i in 2:
		_fila.pop_back().take_damage(9999.0, bot, true, "Teste")
	_ok(k.sequencia_de(bot).multi == 2 and not k.medalha.visible, "bot faz double kill sem anunciar para o jogador")
	bot.take_damage(9999.0, bot, false, "Granada")
	_ok(k.sequencia_de(bot).streak == 0, "autoeliminação não conta e zera quem morreu")
	# vários no mesmo quadro
	_ev.clear()
	for i in 4:
		_matar(i == 3)
	_ok(_ev.size() == 4 and k.medalha.atual == "headshot", "4 abates no mesmo quadro: 4 eventos, uma medalha")
	_ok(k.audio._fila.size() <= 2, "fila de vozes curta (%d)" % k.audio._fila.size())
	# vozes: usa um som qualquer no lugar dos arquivos para testar a fila
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = PackedByteArray()
	w.data.resize(22050)
	for id in cfg.nomes:
		k.audio._vozes[id] = w
	k.audio.parar()
	k.audio.historico.clear()
	k.audio.anunciar(["double_kill", "headshot"] as Array[String])
	k.audio.anunciar(["crown_master"] as Array[String])
	k.audio.anunciar(["headshot"] as Array[String])
	_ok(k.audio.historico == PackedStringArray(["double_kill", "crown_master"]), "voz mais importante corta a menor; a menor não corta a maior")
	k.audio.parar()
	k.audio.historico.clear()
	Settings.narrador = false
	_matar(true)
	_ok(k.audio.historico.is_empty() and k.medalha.visible, "narrador desligado: só a medalha")
	Settings.narrador = true
	Settings.medalhas_abate = false
	k.medalha.esconder()
	_matar(true)
	_ok(not k.medalha.visible and not k.audio.historico.is_empty(), "medalhas desligadas: só a voz")
	Settings.medalhas_abate = true
	_matar(false)
	p.take_damage(99999.0, _fila.back(), false, "Teste")
	_ok(not k.medalha.visible and k.sequencia_de(p).streak == 0 and not k.audio._voz.playing, "morrer zera as sequências e cala o narrador")
	# os outros sons abaixam só durante a fala, sem mexer no volume escolhido
	var be := AudioServer.get_bus_index("Efeitos")
	var vol := AudioServer.get_bus_volume_db(be)
	await get_tree().create_timer(0.5).timeout
	_ok(is_zero_approx(k.audio._ganho.volume_db) and not _abaixa_ligado(be, k.audio._ganho), "sem fala, os outros sons ficam no volume normal")
	# a fala falsa de cima tem duração zero; aqui precisa de uma que dure de verdade (2 s)
	var longa := w.duplicate() as AudioStreamWAV
	var mudo := PackedByteArray()
	mudo.resize(22050 * 4)
	longa.data = mudo
	k.audio._vozes["double_kill"] = longa
	var real := Time.get_ticks_msec()
	k.audio.anunciar(["double_kill"] as Array[String])
	await get_tree().create_timer(0.15).timeout
	_ok(is_equal_approx(k.audio._ganho.volume_db, cfg.abaixar_outros_db) and _abaixa_ligado(be, k.audio._ganho), "durante a fala, os outros sons abaixam um pouco")
	_ok(is_equal_approx(vol, AudioServer.get_bus_volume_db(be)), "o volume escolhido pelo jogador não muda")
	while k.audio._voz.playing and Time.get_ticks_msec() - real < 6000:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	_ok(is_zero_approx(k.audio._ganho.volume_db) and not _abaixa_ligado(be, k.audio._ganho), "acabou a fala: os outros sons voltam sozinhos")
	k.audio.anunciar(["double_kill"] as Array[String])
	await get_tree().create_timer(0.15).timeout
	var n_fx := AudioServer.get_bus_effect_count(be)
	# partida nova começa zerada (e sair no meio de uma fala não deixa o som baixo)
	m.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(AudioServer.get_bus_effect_count(be) == n_fx - 1, "sair no meio da fala devolve o som normal")
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(0.8).timeout
	_ok(m.abates._contas.is_empty() and not m.abates._saiu_primeiro, "partida nova começa zerada")

func _abaixa_ligado(b: int, g: AudioEffect) -> bool:
	for i in AudioServer.get_bus_effect_count(b):
		if AudioServer.get_bus_effect(b, i) == g:
			return AudioServer.is_bus_effect_enabled(b, i)
	return false

func _fotos(pasta: String) -> void:
	DirAccess.make_dir_recursive_absolute(pasta)
	m.touch.visible = true
	m.touch.in_ship = false
	await get_tree().create_timer(1.5).timeout
	for n in range(1, 12):
		_matar(n == 2)
		await get_tree().create_timer(0.09 if n in [2, 10] else 0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(pasta.path_join("m%02d.jpg" % n), 0.9)
		await get_tree().create_timer(0.3).timeout
	_matar(true)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_jpg(pasta.path_join("m12.jpg"), 0.9)

## Quadro mais lento com e sem abates em sequência (na tela, sem trava de FPS).
func _custo() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().create_timer(4.0).timeout
	for modo: String in ["parado", "abates sem medalha", "abates com medalha"]:
		Settings.medalhas_abate = modo != "abates sem medalha"
		var t: Array[float] = []
		var ini := Time.get_ticks_usec()
		var ant := ini
		var prox := ini + 300000
		while ant - ini < 6000000:
			await get_tree().process_frame
			var g := Time.get_ticks_usec()
			t.append((g - ant) / 1000.0)
			ant = g
			if modo != "parado" and g > prox and _fila.size() > 5:
				prox = g + 350000
				_matar(randf() < 0.5)
		t.sort()
		print("BENCH %s fps=%.1f p99=%.1f ms pior=%.1f ms" % [modo, t.size() / 6.0, t[int(t.size() * 0.99)], t[-1]])
