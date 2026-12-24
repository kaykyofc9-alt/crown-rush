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

func setup(cfg: KillAnnouncerConfig) -> void:
	_cfg = cfg
	_voz = AudioStreamPlayer.new()
	_voz.bus = BARRAMENTO
	add_child(_voz)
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
			return

func parar() -> void:
	_fila.clear()
	_falando = 99
	_voz.stop()
