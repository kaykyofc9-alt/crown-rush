extends Node
## Configurações do jogador, salvas em user://crown_settings.cfg.
## Também registra as ações de entrada (teclado/mouse) em código.

signal changed

const PATH := "user://crown_settings.cfg"
const QUALITY_NAMES := ["Baixo", "Médio", "Alto", "Ultra"]
## A Ilha da Coroa (o mapa antigo, "coroa") saiu do jogo; quem a tinha escolhida passa ao Yamatō.
const MAPS := {"yamato": "Yamatō"}

var fps_limit := 90           # 60 / 90 / 120
var quality := 1              # 0 Baixo, 1 Médio, 2 Alto, 3 Ultra
var map_id := "yamato"
var versao_arvores := 2        # 2 = árvores reformuladas (V2, padrão); 1 = originais (V1, -- --veg=1)
var render_scale := 0.85      # escala 3D (0,75 a 1,0)
var sensitivity := 1.0        # multiplicador do olhar
var aim_sensitivity := 0.75   # multiplicador ao mirar
var aim_assist := 0.6         # 0 a 1 (só no toque)
var show_fps := false
var master_volume := 0.8
var force_touch := false      # mostra controles de toque também no PC
# geral
var mira_assistida := true
## Assistência de mira: 0 padrão, 1 precisão, 2 controle total (desligada). A força máxima de
## cada modo fica em resources/aim_assist, fora do alcance do arquivo de configurações.
var assist_toque := 0
var assist_mouse := 0
## Só para comparar com o sistema antigo nos testes (--mira-original).
var assist_original := false
## Curva de entrada da câmera: 0 = Linear (movimento bruto), 1 = Exponencial (suaviza o
## começo do movimento para microajustes; movimentos grandes ficam rápidos).
var curva_mira := 1
## Mira por giroscópio (celular): inclinar o aparelho gira a câmera. Desliga a mira assistida.
var giroscopio := false
var sens_giro := 1.0
## 0 = sempre, 1 = só mirando.
var giro_quando := 0
var vibracao := true
var exibir_dano := true
var efeitos_abate := true
# abates: medalha no alto da tela e narrador
var medalhas_abate := true
## Tamanho da partida: 50 (clássico) ou 100 (intenso, experimental).
const TAMANHOS := [50, 100]
var servidor_online := ""      # último endereço usado em "Jogar online"
var participantes := 50
var intensidade_medalha := 1.0
var narrador := true
var vol_narrador := 0.9
var vol_abate := 0.9
var first_blood_global := false
var notificacoes := true
# sensibilidade por mira (multiplicam a sensibilidade geral)
var sens_ponto := 0.8         # mira sem zoom / ponto vermelho
var sens_2x := 0.6
var sens_4x := 0.45
var sens_sniper := 0.3
var sens_livre := 1.0         # olho livre / câmera do avião
# gráficos
var sombras := true
var antialias := false
var dist_camera := 1.0       # multiplicador da distância da câmera (0,6 a 1,4)
var distancia := 1.0          # 0,6 a 1,0: alcance de visão
var vegetacao := -1           # -1 = segue a qualidade; 0..3
var grama := -1               # -1 = segue a qualidade; 0..3 (Baixo..Ultra)
var grama_auto := true        # reduz a grama sozinho se o FPS cair (e recupera depois)
var efeitos := true           # partículas e brilhos extras
# som
var vol_musica := 0.7          # todas as músicas
var musica_ligada := true
var vol_musica_lobby := 0.4
var vol_musica_vitoria := 0.75
var vol_efeitos := 1.0
var vol_ui := 0.8
# HUD de toque: nome do botão -> {"pos": Vector2, "esc": float, "alfa": float}
var hud_layout := {}
# mapa
var mapa_rotativo := false      # falso: norte para cima
var feixe_marcacao := true      # feixe de luz no destino marcado
var tecla_mapa: int = KEY_M

func _ready() -> void:
	_register_inputs()
	load_settings()
	aplicar_tecla_mapa()
	apply()

func is_touch() -> bool:
	return force_touch or DisplayServer.is_touchscreen_available()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	fps_limit = int(cfg.get_value("video", "fps_limit", fps_limit))
	quality = int(cfg.get_value("video", "quality", quality))
	map_id = str(cfg.get_value("game", "map", map_id))
	if not MAPS.has(map_id):
		map_id = "yamato"
	render_scale = float(cfg.get_value("video", "render_scale", render_scale))
	show_fps = bool(cfg.get_value("video", "show_fps", show_fps))
	sensitivity = float(cfg.get_value("controls", "sensitivity", sensitivity))
	aim_sensitivity = float(cfg.get_value("controls", "aim_sensitivity", aim_sensitivity))
	aim_assist = float(cfg.get_value("controls", "aim_assist", aim_assist))
	force_touch = bool(cfg.get_value("controls", "force_touch", force_touch))
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	for k in _EXTRAS:
		var v = cfg.get_value("extra", k, get(k))
		# arquivo de versão antiga/editado: ignora valor de tipo diferente do esperado
		if typeof(v) == typeof(get(k)) or (typeof(v) in [TYPE_INT, TYPE_FLOAT] and typeof(get(k)) in [TYPE_INT, TYPE_FLOAT]):
			set(k, v)
	# vários sistemas indexam tabelas [Baixo, Médio, Alto, Ultra] pela qualidade
	quality = clampi(quality, 0, 3)
	vegetacao = clampi(vegetacao, -1, 3)
	if not cfg.has_section_key("extra", "assist_toque") and (not mira_assistida or aim_assist <= 0.0):
		assist_toque = 2      # quem já jogava sem assistência continua sem
	assist_toque = clampi(assist_toque, 0, 2)
	assist_mouse = clampi(assist_mouse, 0, 2)
	if not participantes in TAMANHOS:
		participantes = 50
	grama = clampi(grama, -1, 3)
	versao_arvores = clampi(versao_arvores, 1, 2)
	render_scale = clampf(render_scale, 0.5, 1.0)
	dist_camera = clampf(dist_camera, 0.6, 1.4)
	if fps_limit != 0:
		fps_limit = clampi(fps_limit, 30, 240)

const _EXTRAS := ["mira_assistida", "assist_toque", "assist_mouse", "curva_mira", "giroscopio", "sens_giro", "giro_quando", "vibracao", "exibir_dano", "efeitos_abate", "participantes", "medalhas_abate", "intensidade_medalha", "narrador", "vol_narrador", "vol_abate", "first_blood_global", "notificacoes",
	"sens_ponto", "sens_2x", "sens_4x", "sens_sniper", "sens_livre", "sombras", "antialias",
	"distancia", "dist_camera", "vegetacao", "versao_arvores", "grama", "grama_auto", "efeitos", "vol_musica", "musica_ligada", "vol_musica_lobby", "vol_musica_vitoria", "vol_efeitos", "vol_ui", "hud_layout", "mapa_rotativo", "feixe_marcacao", "tecla_mapa", "servidor_online"]

## Sensibilidade ao mirar conforme o zoom da arma.
func sens_mira(zoom: float) -> float:
	if zoom >= 6.0:
		return sens_sniper
	if zoom >= 3.0:
		return sens_4x
	if zoom >= 1.6:
		return sens_2x
	return sens_ponto

## Qualidade efetiva da grama (0..3).
func qualidade_grama() -> int:
	return quality if grama < 0 else grama

## Qualidade efetiva da vegetação (0..3).
func qualidade_vegetacao() -> int:
	return quality if vegetacao < 0 else vegetacao

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("game", "map", map_id)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("controls", "aim_sensitivity", aim_sensitivity)
	cfg.set_value("controls", "aim_assist", aim_assist)
	cfg.set_value("controls", "force_touch", force_touch)
	cfg.set_value("audio", "master_volume", master_volume)
	for k in _EXTRAS:
		cfg.set_value("extra", k, get(k))
	cfg.save(PATH)

func apply() -> void:
	Engine.max_fps = fps_limit
	var vp := get_viewport()
	vp.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
	# No renderizador Mobile do Godot 4.4 o FSR não está disponível: usa bilinear.
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.msaa_3d = Viewport.MSAA_2X if (quality >= 3 or antialias) else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if antialias and quality < 3 else Viewport.SCREEN_SPACE_AA_DISABLED
	_garantir_barramentos()
	AudioServer.set_bus_volume_db(0, _db(master_volume))
	for b in [["Musica", vol_musica], ["Efeitos", vol_efeitos], ["Interface", vol_ui], ["KillAnnouncer", vol_narrador]]:
		var i := AudioServer.get_bus_index(b[0])
		AudioServer.set_bus_volume_db(i, _db(float(b[1])))
	changed.emit()

## Volume 0 é silêncio de verdade.
static func _db(v: float) -> float:
	return linear_to_db(v) if v > 0.001 else -200.0

## Barramentos de áudio separados (música, efeitos, interface), criados em código.
func _garantir_barramentos() -> void:
	for nome in ["Musica", "Efeitos", "Interface", "KillAnnouncer"]:
		if AudioServer.get_bus_index(nome) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, nome)
			AudioServer.set_bus_send(i, "Master")
	# vários sons fortes juntos (tiro, explosão, narrador) não podem estourar a saída
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.8
		AudioServer.add_bus_effect(0, lim)

## Vibra o celular. CORREÇÃO DE CRASH: no Android, vibrar sem a permissão VIBRATE lança
## SecurityException e fecha o app (acontecia ao abrir o paraquedas, quebrar objetos e levar
## dano). A permissão agora vai no APK, e ainda assim só vibra se o sistema a concedeu.
var _pode_vibrar := -1

func vibrar(ms: int) -> void:
	if not vibracao or not OS.has_feature("mobile"):
		return
	if _pode_vibrar < 0:
		_pode_vibrar = 1
		if OS.get_name() == "Android":
			_pode_vibrar = 1 if "android.permission.VIBRATE" in OS.get_granted_permissions() else 0
	if _pode_vibrar == 1:
		Input.vibrate_handheld(ms)

## Tecla do mapa escolhida nas configurações.
func aplicar_tecla_mapa() -> void:
	if InputMap.has_action("mapa"):
		InputMap.action_erase_events("mapa")
	_add_key("mapa", [tecla_mapa])

func _add_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

func _add_mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

func _register_inputs() -> void:
	_add_key("move_forward", [KEY_W, KEY_UP])
	_add_key("move_back", [KEY_S, KEY_DOWN])
	_add_key("move_left", [KEY_A, KEY_LEFT])
	_add_key("move_right", [KEY_D, KEY_RIGHT])
	_add_key("jump", [KEY_SPACE])
	_add_key("sprint", [KEY_SHIFT])
	_add_key("crouch", [KEY_CTRL])
	_add_key("prone", [KEY_Z])
	_add_key("slide", [KEY_C, KEY_X])
	_add_key("reload", [KEY_R])
	_add_key("interact", [KEY_E, KEY_F])
	_add_key("heal", [KEY_H])
	_add_key("slot_1", [KEY_1])
	_add_key("slot_2", [KEY_2])
	_add_key("slot_3", [KEY_3])
	_add_key("slot_melee", [KEY_4])
	_add_key("attack_pickaxe", [KEY_Q])   # segura: puxa a picareta e minera sem parar
	_add_key("olho_livre", [KEY_ALT])    # segura: gira a câmera sem virar o personagem
	_add_key("olhar_tras", [KEY_T])      # no veículo: segura para olhar para trás
	_add_key("debug_fps", [KEY_F3])
	_add_key("pause", [KEY_ESCAPE])
	_add_mouse("fire", MOUSE_BUTTON_LEFT)
	_add_mouse("aim", MOUSE_BUTTON_RIGHT)

## Botão voltar do Android (quit_on_go_back = false): a cena decide (pausa na partida).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var cena := get_tree().current_scene
		if cena != null and cena.has_method("voltar"):
			cena.voltar()
		else:
			get_tree().quit()
