extends Node
## Trilha sonora: um só AudioStreamPlayer, que vive fora das cenas. Quem manda são os eventos
## (entrou no lobby, a partida começou, vitória confirmada); nada é verificado a cada quadro.
## Na memória fica só a música da vez, ainda comprimida: a do lobby sai quando a partida
## começa e a de vitória é carregada durante a tela de carregamento.

signal estado_mudou(estado: Estado)

enum Estado { SILENT, LOBBY, MATCH, VICTORY }
const CFG: MusicaConfig = preload("res://resources/audio/musica.tres")
const BARRAMENTO := "Musica"

var estado := Estado.SILENT
## Servidor dedicado / sem tela: não carrega nem toca nada (--com-musica força, para teste).
var ativo := true
## Quantas vezes cada música começou (para os testes).
var inicios := {"lobby": 0, "vitoria": 0}

var _player: AudioStreamPlayer
var _tocando := ""                 # "lobby", "vitoria" ou ""
var _vitoria: AudioStream          # pronta desde o carregamento da partida
var _fade := 0.0                   # 0..1, multiplica o volume escolhido
var _tw: Tween
var _vez := 0                      # cancela inícios atrasados quando outra transição entra
var _pausas := {}                  # motivos de pausa ("app", "manual")
var _ultima_vitoria := ""
var _abafa: AudioEffectAmplify
var _tw_abafa: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ativo = not (OS.has_feature("dedicated_server") or DisplayServer.get_name() == "headless") or "--com-musica" in OS.get_cmdline_user_args()
	if not ativo:
		return
	_player = AudioStreamPlayer.new()
	_player.bus = BARRAMENTO
	add_child(_player)
	_player.finished.connect(_ao_acabar)
	Settings.changed.connect(_aplicar_volume)

# ---------------------------------------------------------------- eventos do jogo
## Entrou (ou voltou) ao lobby. Chamar de novo não reinicia a música.
func transition_to_lobby() -> void:
	play_lobby_music()

func play_lobby_music() -> void:
	if estado == Estado.LOBBY:
		return
	var vinha_da_vitoria := _tocando == "vitoria"
	_mudar(Estado.LOBBY)
	_vitoria = null
	_abafar_efeitos(false)
	if not ativo:
		return
	if _tocando == "lobby":        # ainda estava sumindo: só volta a subir
		fade_in_music(CFG.entrada_lobby)
	elif vinha_da_vitoria:
		fade_out_music(CFG.saida_vitoria, _comecar_lobby)
	else:
		_comecar_lobby()

## A cena da partida está carregando: deixa a música de vitória pronta (sem travar na hora).
func prepare_match() -> void:
	if ativo and _vitoria == null and ResourceLoader.exists(CFG.vitoria):
		_vitoria = load(CFG.vitoria)

## A partida começou de verdade (o balão saiu): a música some e é solta da memória.
func transition_to_match() -> void:
	if estado == Estado.MATCH:
		return
	_mudar(Estado.MATCH)
	_abafar_efeitos(false)
	fade_out_music(CFG.saida_partida)

## Vitória confirmada. `partida` identifica a partida: o mesmo aviso repetido (reconexão,
## evento de rede em dobro) não toca de novo.
func play_victory_music(partida: String) -> void:
	if partida == _ultima_vitoria:
		return
	_ultima_vitoria = partida
	_mudar(Estado.VICTORY)
	if not ativo:
		return
	prepare_match()
	if _vitoria == null or not Settings.musica_ligada:
		return
	_abafar_efeitos(true)
	_tocar("vitoria", _vitoria, 1.0)

## Segundos que faltam da música de vitória (0 = não está tocando).
func victory_remaining() -> float:
	if _tocando != "vitoria" or _player.stream == null:
		return 0.0
	return maxf(_player.stream.get_length() - _player.get_playback_position(), 0.0)

func is_playing() -> bool:
	return _tocando != "" and not _player.stream_paused

# ---------------------------------------------------------------- controles
func stop_music() -> void:
	_vez += 1
	if _tw:
		_tw.kill()
	_soltar()
	_abafar_efeitos(false)
	_mudar(Estado.SILENT)

func pause_music(motivo := "manual") -> void:
	_pausas[motivo] = true
	_aplicar_volume()

func resume_music(motivo := "manual") -> void:
	_pausas.erase(motivo)
	_aplicar_volume()

## Volume de todas as músicas (0..1), o mesmo da tela de configurações.
func set_music_volume(v: float) -> void:
	Settings.vol_musica = clampf(v, 0.0, 1.0)
	Settings.apply()

func fade_in_music(tempo: float) -> void:
	_vez += 1
	_novo_tween().tween_method(_por_fade, _fade, 1.0, tempo)

## Abaixa a música sem parar (cena com som próprio); fade_in_music devolve.
func duck_music(quanto: float, tempo: float) -> void:
	if _tocando != "":
		_vez += 1
		_novo_tween().tween_method(_por_fade, _fade, quanto, tempo)

## Some com a música e a tira da memória; depois chama `fim`, se houver.
func fade_out_music(tempo: float, fim := Callable()) -> void:
	_vez += 1
	if _tocando == "":
		if fim.is_valid():
			fim.call()
		return
	var t := _novo_tween()
	t.tween_method(_por_fade, _fade, 0.0, tempo)
	t.tween_callback(_soltar)
	if fim.is_valid():
		t.tween_callback(fim)

# ---------------------------------------------------------------- interno
func _mudar(e: Estado) -> void:
	if e != estado:
		estado = e
		estado_mudou.emit(e)

func _novo_tween() -> Tween:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	return _tw

func _comecar_lobby() -> void:
	if not Settings.musica_ligada or not ResourceLoader.exists(CFG.lobby):
		return
	_tocar("lobby", load(CFG.lobby), 0.0)
	# a montagem do lobby segura um quadro longo, que comeria a subida do volume: espera passar
	var vez := _vez
	await get_tree().process_frame
	await get_tree().process_frame
	if vez == _vez and _tocando == "lobby":
		fade_in_music(CFG.entrada_lobby)

func _tocar(nome: String, som: AudioStream, fade: float) -> void:
	_vez += 1
	if _tw:
		_tw.kill()
	_player.stop()
	_player.stream = som
	_tocando = nome
	_fade = fade
	inicios[nome] += 1
	_player.stream_paused = false
	_player.play()
	_aplicar_volume()

func _soltar() -> void:
	_tocando = ""
	_fade = 0.0
	if _player:
		_player.stop()
		_player.stream = null

func _ao_acabar() -> void:
	if _tocando == "vitoria":      # tocou até o fim; o lobby começa quando o jogador voltar
		_soltar()
		_abafar_efeitos(false)

func _por_fade(v: float) -> void:
	_fade = v
	_aplicar_volume()

func _aplicar_volume() -> void:
	if _player == null:
		return
	if not Settings.musica_ligada:
		if _tocando != "":
			_vez += 1
			if _tw:
				_tw.kill()
			_soltar()
			_abafar_efeitos(false)
		return
	if _tocando == "":
		# música religada (nas configurações) com o lobby aberto
		if estado == Estado.LOBBY and (_tw == null or not _tw.is_running()):
			_comecar_lobby()
		return
	var v: float = Settings.vol_musica_lobby if _tocando == "lobby" else Settings.vol_musica_vitoria
	# volume zero é silêncio de verdade: para de tocar (e de gastar CPU), sem perder o ponto
	_player.stream_paused = not _pausas.is_empty() or minf(v, minf(Settings.vol_musica, Settings.master_volume)) <= 0.001
	_player.volume_db = linear_to_db(maxf(v * _fade, 0.0001))

## Efeitos (combate e ambiente) mais baixos durante a música de vitória. É um efeito à parte
## no barramento: o volume escolhido pelo jogador não muda e, fora da vitória, ele não existe.
func _abafar_efeitos(sim: bool) -> void:
	if sim == (_abafa != null):
		return
	if _tw_abafa:
		_tw_abafa.kill()
	var b := AudioServer.get_bus_index("Efeitos")
	if sim:
		_abafa = AudioEffectAmplify.new()
		_abafa.volume_db = 0.0
		AudioServer.add_bus_effect(b, _abafa)
		_tw_abafa = create_tween()
		_tw_abafa.tween_property(_abafa, "volume_db", CFG.efeitos_na_vitoria_db, CFG.abaixar_efeitos)
		return
	for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
		if AudioServer.get_bus_effect(b, i) == _abafa:
			AudioServer.remove_bus_effect(b, i)
	_abafa = null

## Celular: em segundo plano (outro app, ligação, tela apagada) a música para e volta do
## mesmo ponto. No PC, trocar de janela não interrompe.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			pause_music("app")
		NOTIFICATION_APPLICATION_RESUMED:
			resume_music("app")
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if OS.has_feature("mobile"):
				pause_music("app")
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if OS.has_feature("mobile"):
				resume_music("app")
