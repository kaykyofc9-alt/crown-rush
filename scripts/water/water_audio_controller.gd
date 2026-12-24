class_name WaterAudioController
extends Node
## Sons da água: laços do jogador (nadando, debaixo d'água) e avisos de fôlego. Os sons de
## quem está longe são posicionais e saem de WaterInteraction.

var _sub: AudioStreamPlayer
var _nado_t := 0.0
var _bip_t := 0.0
var _ofego := false

func _ready() -> void:
	_sub = AudioStreamPlayer.new()
	_sub.bus = "Interface"       # não passa pelo filtro que abafa os efeitos
	_sub.volume_db = -60.0
	add_child(_sub)

func atualizar(delta: float, foco: Actor, submersa: bool) -> void:
	if _sub.stream == null:
		_sub.stream = Sfx.stream("agua_fundo")
	if _sub.stream:
		var efeitos := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Efeitos")) - AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Interface"))
		var alvo := (-9.0 + minf(efeitos, 0.0)) if submersa else -60.0
		_sub.volume_db = move_toward(_sub.volume_db, alvo, delta * 140.0)
		if submersa and alvo > -45.0 and not _sub.playing:
			_sub.play()
		elif _sub.playing and _sub.volume_db <= -58.0:
			_sub.stop()
	if foco == null or not foco.is_player or not foco.alive:
		return
	var a := foco.agua
	# braçadas no ritmo da velocidade
	if a.nadando:
		var hv := Vector2(foco.velocity.x, foco.velocity.z).length()
		_nado_t -= delta * clampf(hv / 4.0, 0.0, 1.5)
		if _nado_t <= 0.0 and hv > 0.6:
			_nado_t = 0.72
			Sfx.play("mergulho_braco" if a.cabeca_submersa() else "nado", -9.0)
	# fôlego baixo: pulso que acelera; ao respirar depois de muito tempo, puxa o ar
	var f := a.folego
	if f.submerso and f.fracao() < f.cfg.aviso:
		_ofego = true
		_bip_t -= delta
		if _bip_t <= 0.0:
			_bip_t = 0.42 if f.fracao() < f.cfg.critico else 0.85
			Sfx.play("folego_baixo", -5.0 if f.fracao() < f.cfg.critico else -9.0, 0.0)
	elif not f.submerso and _ofego:
		_ofego = false
		Sfx.play("respira", -3.0)
