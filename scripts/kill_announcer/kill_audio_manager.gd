class_name KillAudioManager
extends Node
## Voz do narrador e sons de abate, só para o jogador (sem posição no mundo). As vozes são
## carregadas uma vez, no começo da partida; nunca há duas falando ao mesmo tempo.

const BARRAMENTO := "KillAnnouncer"
var _cfg: KillAnnouncerConfig
var _voz: AudioStreamPlayer
var _sfx: Array[AudioStreamPlayer] = []
var _i := 0
var _vozes := {}
var _fila: Array = []                 # [id, prioridade, vale até]
var _falando := 99                    # prioridade da voz que está tocando
## Últimas vozes pedidas (para teste): ids na ordem em que começaram a tocar.
var historico: PackedStringArray = []
## Canais que abaixam um pouco durante a fala. É um efeito à parte: os volumes escolhidos
## pelo jogador não mudam, e fora da fala o efeito fica desligado.
const ABAIXAM := ["Efeitos", "Musica"]
var _ganho: AudioEffectAmplify
var _tw: Tween

func setup(cfg: KillAnnouncerConfig) -> void:
	_cfg = cfg
	_voz = AudioStreamPlayer.new()
	_voz.bus = BARRAMENTO
	add_child(_voz)
	_preparar_canais()
	_voz.finished.connect(_proxima)
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.bus = "Efeitos"
		add_child(p)
		_sfx.append(p)
	for id: String in cfg.nomes:
		var arq := cfg.pasta_vozes.path_join(id + ".ogg")
		if ResourceLoader.exists(arq):
			_vozes[id] = load(arq)

func _preparar_canais() -> void:
	var b := AudioServer.get_bus_index(BARRAMENTO)
	var lim: AudioEffectHardLimiter
	var alto: AudioEffectAmplify
	for i in AudioServer.get_bus_effect_count(b):
		if AudioServer.get_bus_effect(b, i) is AudioEffectHardLimiter:
			lim = AudioServer.get_bus_effect(b, i)
		elif AudioServer.get_bus_effect(b, i) is AudioEffectAmplify:
			alto = AudioServer.get_bus_effect(b, i)
	if lim == null:
		lim = AudioEffectHardLimiter.new()
		AudioServer.add_bus_effect(b, lim)
		alto = AudioEffectAmplify.new()
		AudioServer.add_bus_effect(b, alto)
	lim.pre_gain_db = _cfg.reforco_voz_db
	lim.ceiling_db = -0.8
	alto.volume_db = _cfg.ganho_voz_db
	_ganho = AudioEffectAmplify.new()
	for nome: String in ABAIXAM:
		AudioServer.add_bus_effect(AudioServer.get_bus_index(nome), _ganho)
	_ligar_ganho(false)

func _ligar_ganho(sim: bool) -> void:
	for nome: String in ABAIXAM:
		var b := AudioServer.get_bus_index(nome)
		for i in AudioServer.get_bus_effect_count(b):
			if AudioServer.get_bus_effect(b, i) == _ganho:
				AudioServer.set_bus_effect_enabled(b, i, sim)

func _abaixar_outros(sim: bool) -> void:
	if _tw:
		_tw.kill()
	if sim and Settings.vol_narrador <= 0.001:
		sim = false                       # narrador no zero: nada a destacar
	if sim:
		_ligar_ganho(true)
	_tw = create_tween()
	_tw.tween_property(_ganho, "volume_db", _cfg.abaixar_outros_db if sim else 0.0, _cfg.tempo_abaixar if sim else _cfg.tempo_voltar)
	if not sim:
		_tw.tween_callback(_ligar_ganho.bind(false))

## Fim da partida no meio de uma fala: os canais voltam ao normal.
func _exit_tree() -> void:
	if _ganho == null:
		return
	for nome: String in ABAIXAM:
		var b := AudioServer.get_bus_index(nome)
		for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
			if AudioServer.get_bus_effect(b, i) == _ganho:
				AudioServer.remove_bus_effect(b, i)
	_ganho = null

func faltando() -> PackedStringArray:
	var f: PackedStringArray = []
	for id: String in _cfg.nomes:
		if id != "normal" and not _vozes.has(id):
			f.append(id)
	return f

## Sons curtos: abate, headshot e conquista usam vozes separadas do narrador.
func som(nome: String, db := 0.0) -> void:
	if Settings.vol_abate <= 0.001:
		return
	var p := _sfx[_i]
	_i = (_i + 1) % _sfx.size()
	p.stream = Sfx.stream(nome)
	p.volume_db = db + linear_to_db(Settings.vol_abate)
	p.play()

## ids em ordem de importância. Um anúncio novo joga fora o que estava esperando.
func anunciar(ids: Array[String]) -> void:
	if not Settings.narrador or ids.is_empty():
		return
	_fila.clear()
	var ate := Time.get_ticks_msec() * 0.001 + _cfg.validade_na_fila
	for id in ids:
		if _vozes.has(id):
			_fila.append([id, _cfg.prio(id), ate])
	_fila = _fila.slice(0, 1 + _cfg.espera_maxima)
	if _fila.is_empty():
		return
	# corta a voz atual só se a nova é tão importante quanto ela
	if not _voz.playing or int(_fila[0][1]) <= _falando:
		_proxima()

func _proxima() -> void:
	_falando = 99
	var agora := Time.get_ticks_msec() * 0.001
	while not _fila.is_empty():
		var v: Array = _fila.pop_front()
		if agora <= float(v[2]) and Settings.narrador:
			_falando = v[1]
			_voz.stream = _vozes[v[0]]
			_voz.play()
			historico.append(v[0])
			_abaixar_outros(true)
			return
	_abaixar_outros(false)

func parar() -> void:
	_fila.clear()
	_falando = 99
	_voz.stop()
	_abaixar_outros(false)
