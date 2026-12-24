class_name KillMedalController
extends Control
## Medalha no alto da tela. Um conjunto só de nós, reaproveitado em todos os abates; parado,
## fica invisível e não gasta nada (a animação é um Tween, sem _process).

@onready var _medalha: TextureRect = $Medalha
@onready var _brilho: TextureRect = $Brilho
@onready var _nome: Label = $Nome
@onready var _linha: Label = $Linha
var _cfg: KillAnnouncerConfig
var _tex := {}
var _tw: Tween
var _k := 1.0
var _lascas: PackedVector3Array = []   # ângulo, velocidade, tamanho
var _t := 0.0
var _cor := Color.WHITE
var _forca := 0.0
var atual := ""

func setup(cfg: KillAnnouncerConfig) -> void:
	_cfg = cfg
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	if cfg.atlas:
		var l := cfg.atlas.get_width() / cfg.colunas_atlas
		for i in cfg.ordem_atlas.size():
			var a := AtlasTexture.new()
			a.atlas = cfg.atlas
			a.region = Rect2((i % cfg.colunas_atlas) * l, (i / cfg.colunas_atlas) * l, l, l)
			_tex[cfg.ordem_atlas[i]] = a
	_nome.add_theme_font_override("font", Tema.fonte())
	_linha.add_theme_font_override("font", Tema.fonte_texto())

## Desenha tudo uma vez, quase transparente, no começo da partida: letras e textura já ficam
## prontas na placa de vídeo e o primeiro abate não engasga.
func aquecer() -> void:
	if not Settings.medalhas_abate:
		return
	_posicionar()
	_medalha.texture = _tex.get("normal")
	_nome.text = "".join(_cfg.nomes.values())
	_linha.text = "HEADSHOT • abates 0123456789 abcdefghijklmnopqrstuvwxyz ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	modulate.a = 0.005
	_t = 0.1
	_lascas = [Vector3(0, 1, 3)]
	visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	if atual == "":
		visible = false

## medalha: qual caveira; nome: conquista escrita; linha: contador e adversário.
func mostrar(medalha: String, nome: String, linha: String, duracao: float) -> void:
	if not Settings.medalhas_abate:
		return
	atual = medalha
	_cor = _cfg.cores.get(nome, _cfg.cores[medalha])
	_forca = Settings.intensidade_medalha
	var nivel := 6 - _cfg.prio(nome)            # 0 = abate comum .. 5 = coroa
	_posicionar()
	_medalha.texture = _tex.get(medalha, _tex.get("normal"))
	_nome.text = _cfg.nomes[nome]
	_nome.add_theme_color_override("font_color", _cor.lerp(Color.WHITE, 0.35))
	_linha.text = linha
	_brilho.modulate = Color(_cor, 0.0)
	_lascas.clear()
	for i in int((6 + nivel * 3) * _forca):
		_lascas.append(Vector3(randf() * TAU, randf_range(0.6, 1.5), randf_range(2.0, 5.0)))
	visible = true
	if _tw:
		_tw.kill()
	var alfa: float = _ajuste().alfa
	modulate.a = alfa
	_medalha.scale = Vector2.ONE * 0.35
	_medalha.rotation = -0.12
	_nome.modulate.a = 0.0
	_linha.modulate.a = 0.0
	_t = 0.0
	var pico := 1.0 + (0.14 + 0.03 * nivel) * _forca
	_tw = create_tween()
	_tw.tween_property(_medalha, "scale", Vector2.ONE * pico, 0.10).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_tw.parallel().tween_property(_medalha, "rotation", 0.0, 0.12)
	_tw.parallel().tween_property(_brilho, "modulate:a", 0.75 * _forca, 0.08)
	_tw.parallel().tween_method(_andar, 0.0, 0.55, 0.55)
	_tw.parallel().tween_property(_medalha, "scale", Vector2.ONE, 0.16).set_delay(0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_nome, "modulate:a", 1.0, 0.10).set_delay(0.07)
	_tw.parallel().tween_property(_linha, "modulate:a", 1.0, 0.12).set_delay(0.14)
	# pulso de brilho e sossego
	_tw.parallel().tween_property(_brilho, "modulate:a", 0.22 * _forca, 0.35).set_delay(0.16)
	_tw.tween_interval(maxf(duracao - 0.55 - 0.28, 0.05))
	_tw.tween_property(self, "modulate:a", 0.0, 0.28)
	_tw.parallel().tween_property(_medalha, "scale", Vector2.ONE * 0.9, 0.28)
	_tw.tween_callback(esconder)

func esconder() -> void:
	if _tw:
		_tw.kill()
	visible = false
	atual = ""

func _andar(t: float) -> void:
	_t = t
	queue_redraw()

## Estilhaços de energia: poucos traços num desenho só.
func _draw() -> void:
	if _t <= 0.0 or _t >= 0.55:
		return
	var u := _t / 0.55
	var c := _medalha.position + _medalha.pivot_offset
	var raio := _cfg.lado * _k
	for l in _lascas:
		var d := Vector2.from_angle(l.x)
		var r := raio * (0.32 + 0.62 * l.y * (1.0 - pow(1.0 - u, 3.0)))
		draw_line(c + d * r, c + d * (r + l.z * 4.0 * _k * (1.0 - u)), Color(_cor, (1.0 - u) * 0.9), l.z * 0.7 * _k)

## Quanto descer (o placar do 4x4 ocupa o alto da tela).
var abaixo := 0.0

func _ajuste() -> Dictionary:
	var a := {"pos": TouchControls.MEDALHA_POS, "esc": 1.0, "alfa": 1.0}
	a.merge(Settings.hud_layout.get("medalha", {}), true)
	return a

func _posicionar() -> void:
	var tela := get_viewport_rect().size
	var a := _ajuste()
	var ku := tela.y / 720.0
	_k = ku * float(a.esc)
	# área segura (furo da câmera): empurra para baixo se o topo está coberto
	var topo := 0.0
	var seg := DisplayServer.get_display_safe_area()
	var jan := DisplayServer.window_get_size()
	if OS.has_feature("mobile") and jan.y > 0:
		topo = maxf(seg.position.y, 0) * tela.y / jan.y
	var c := Vector2(tela.x * 0.5, topo) + (a.pos as Vector2) * ku
	c.y += abaixo
	var l := _cfg.lado * _k
	_medalha.size = Vector2(l, l)
	_medalha.pivot_offset = _medalha.size * 0.5
	_medalha.position = c - _medalha.size * 0.5
	_brilho.size = Vector2(l, l) * 1.9
	_brilho.position = c - _brilho.size * 0.5
	_nome.add_theme_font_size_override("font_size", int(25 * _k))
	_nome.size = Vector2(tela.x, 32 * _k)
	_nome.position = Vector2(c.x - tela.x * 0.5, c.y + l * 0.46)
	_linha.add_theme_font_size_override("font_size", int(16 * _k))
	_linha.size = Vector2(tela.x, 24 * _k)
	_linha.position = _nome.position + Vector2(0, 30 * _k)
