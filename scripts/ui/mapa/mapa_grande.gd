class_name MapaGrande
extends VistaMapa
## Mapa completo da partida (a partida continua rodando). Celular: tocar no minimapa abre;
## pinça = zoom, arrastar = mover, toque curto = marcar, tocar na marca = tirar, voltar = fechar.
## PC: M ou clique no minimapa; roda = zoom, arrastar = mover, clique = marcar, direito = tirar.
## Fechado, não processa nem desenha nada.

const ZOOM_MAX := 9.0
const TOQUE := 12.0              # quanto o dedo pode andar e ainda ser um toque (px em 720p)
const TOQUE_MS := 450

var aberto := false
var zoom := 1.0                  # 1 = mapa inteiro
var _t := 0.0
var _tempo := 0.0
var _dedos := {}                 # índice -> posição (-1 = mouse)
var _ini := Vector2.ZERO
var _ini_ms := 0
var _so_toque := false           # falso depois de arrastar ou de um segundo dedo
var _mouse_antes := Input.MOUSE_MODE_VISIBLE
var _segue := false              # centralizado no jogador até alguém arrastar

func setup(m: MatchController) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	letra = 13.5
	icone = 1.25
	raio_canto = 16.0
	montar(m)
	visible = false
	set_process(false)

func pode_abrir() -> bool:
	return arena.player != null and arena.foco != null and not arena.finished and not get_tree().paused

func alternar() -> void:
	if aberto:
		fechar()
	else:
		abrir()

func abrir() -> void:
	if aberto or not pode_abrir():
		return
	if arena.mochila.aberta:
		arena.mochila.fechar()
	aberto = true
	visible = true
	set_process(true)
	_medir()
	zoom = 1.0
	_segue = false
	carta.centro = carta.limites.get_center()
	_dedos.clear()
	_so_toque = false
	_aplicar()
	Sfx.play("ui", -4.0)
	if not Settings.is_touch():
		_mouse_antes = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if arena.touch:
		arena.touch.abrir_mapa(true)
	atualizar(0.1)

func fechar() -> void:
	if not aberto:
		return
	aberto = false
	_dedos.clear()
	Sfx.play("ui", -6.0)
	if arena.touch:
		arena.touch.abrir_mapa(false)
	if not Settings.is_touch() and not get_tree().paused and not arena.finished:
		Input.mouse_mode = _mouse_antes

## O jogo pausou (menu ou aplicativo em segundo plano): some na hora, sem animação.
func _notification(que: int) -> void:
	if que == NOTIFICATION_PAUSED and visible:
		fechar()
		_t = 0.0
		visible = false
		set_process(false)

func _process(delta: float) -> void:
	if aberto and not pode_abrir():
		fechar()
	_t = move_toward(_t, 1.0 if aberto else 0.0, delta / 0.12)
	modulate.a = _t
	if _t <= 0.0 and not aberto:
		visible = false
		set_process(false)
		return
	if _segue:
		var p := arena.foco.global_position
		carta.centro = Vector2(p.x, p.z)
	_tempo += delta
	if _tempo >= 1.0 / 30.0 or _t < 1.0:
		_medir()
		_aplicar()
		atualizar(_tempo)
		_tempo = 0.0

# ---------------------------------------------------------------- medidas
func _medir() -> void:
	var s := get_viewport_rect().size
	k = s.y / 720.0
	var util := Rect2(Vector2.ZERO, s)
	if OS.has_feature("mobile"):     # recorte da câmera frontal
		var seg := Rect2(DisplayServer.get_display_safe_area())
		var jan := Vector2(DisplayServer.window_get_size())
		if seg.size.x > 0.0 and jan.x > 0.0:
			util = util.intersection(Rect2(seg.position * s / jan, seg.size * s / jan))
	carta.tela = Rect2(util.position + util.size * 0.03, util.size * 0.94)

func _aplicar() -> void:
	var t := carta.tela
	carta.escala = t.size.y / carta.limites.size.y * zoom
	# a janela não sai do mapa; no eixo em que o mapa cabe inteiro, fica centralizado
	var meio := t.size * 0.5 / carta.escala
	var lim := carta.limites
	for i in 2:
		if meio[i] * 2.0 >= lim.size[i]:
			carta.centro[i] = lim.get_center()[i]
		else:
			carta.centro[i] = clampf(carta.centro[i], lim.position[i] + meio[i], lim.end[i] - meio[i])

func rect_fechar() -> Rect2:
	return Rect2(Vector2(carta.tela.end.x - 64 * k, carta.tela.position.y + 12 * k), Vector2(52, 52) * k)

func rect_centro() -> Rect2:
	return Rect2(carta.tela.end - Vector2(64, 64) * k, Vector2(52, 52) * k)

func rect_tirar() -> Rect2:
	return Rect2(carta.tela.end - Vector2(64, 124) * k, Vector2(52, 52) * k)

func reservado() -> Array[Rect2]:
	var r: Array[Rect2] = [rect_fechar(), rect_centro(), _faixa()]
	if arena.marcacoes.marcas.has(arena.player):
		r.append(rect_tirar())
	return r

func _faixa() -> Rect2:
	var w := 330.0 * k
	return Rect2(carta.tela.get_center().x - w * 0.5, carta.tela.position.y + 10 * k, w, 30 * k)

func mostra_nome(n: Dictionary) -> bool:
	return not n.local or zoom >= 3.0

## Zoom mantendo parado o ponto do mapa que está sob `foco`.
func dar_zoom(fator: float, foco: Vector2) -> void:
	var antes := carta.mundo(foco)
	zoom = clampf(zoom * fator, 1.0, ZOOM_MAX)
	carta.escala = carta.tela.size.y / carta.limites.size.y * zoom
	carta.centro += antes - carta.mundo(foco)
	_segue = false
	_aplicar()

func center_on_player() -> void:
	zoom = maxf(zoom, 3.0)
	_segue = true

# ---------------------------------------------------------------- toque e mouse
func _input(e: InputEvent) -> void:
	if arena == null or get_tree().paused:
		return
	if e is InputEventKey:
		if e.pressed and not e.echo:
			if e.is_action("mapa"):
				alternar()
				get_viewport().set_input_as_handled()
			elif aberto and e.is_action("pause"):
				fechar()
				get_viewport().set_input_as_handled()
			elif aberto and e.physical_keycode in [KEY_TAB, KEY_I]:
				get_viewport().set_input_as_handled()
		return   # andar e correr continuam valendo
	if not aberto:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_apertou(e.index, e.position)
		elif _dedos.has(e.index):
			_soltou(e.index, e.position)
		else:
			return   # dedo que já estava no joystick: os controles precisam saber que soltou
	elif e is InputEventScreenDrag:
		if not _dedos.has(e.index):
			return
		_moveu(e.index, e.position)
	elif e is InputEventMouse:
		if not Settings.is_touch():   # no celular o mouse é imitação do toque
			_mouse(e)
	else:
		return
	get_viewport().set_input_as_handled()

func _mouse(e: InputEventMouse) -> void:
	if e is InputEventMouseMotion:
		if _dedos.has(-1):
			_moveu(-1, e.position)
		return
	match e.button_index:
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				_apertou(-1, e.position)
			elif _dedos.has(-1):
				_soltou(-1, e.position)
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				_tirar()
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed:
				dar_zoom(1.2, e.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed:
				dar_zoom(1.0 / 1.2, e.position)

func _apertou(i: int, p: Vector2) -> void:
	_dedos[i] = p
	_so_toque = _dedos.size() == 1
	_ini = p
	_ini_ms = Time.get_ticks_msec()

func _moveu(i: int, p: Vector2) -> void:
	var antes: Vector2 = _dedos[i]
	if _dedos.size() == 2:
		var o: Vector2 = _dedos[_dedos.keys()[1 - _dedos.keys().find(i)]]
		var d0 := maxf(antes.distance_to(o), 20.0 * k)
		var meio0 := (antes + o) * 0.5
		_dedos[i] = p
		carta.centro -= ((p + o) * 0.5 - meio0) / carta.escala
		dar_zoom(maxf(p.distance_to(o), 20.0 * k) / d0, (p + o) * 0.5)
		return
	_dedos[i] = p
	if _dedos.size() > 2:
		return
	if _so_toque and p.distance_to(_ini) < TOQUE * k:
		return
	if _so_toque:
		antes = _ini   # começou a arrastar: conta desde o início
		_so_toque = false
	if carta.tela.has_point(_ini):
		_segue = false
		carta.centro -= (p - antes) / carta.escala
		_aplicar()

func _soltou(i: int, p: Vector2) -> void:
	var toque := _so_toque and _dedos.size() == 1 and p.distance_to(_ini) < TOQUE * k
	_dedos.erase(i)
	if not toque:
		return
	if rect_fechar().grow(6 * k).has_point(p) or not carta.tela.has_point(p):
		fechar()
	elif rect_centro().grow(4 * k).has_point(p):
		center_on_player()
	elif rect_tirar().has_point(p) and arena.marcacoes.marcas.has(arena.player):
		_tirar()
	elif Time.get_ticks_msec() - _ini_ms <= TOQUE_MS:
		var m: Dictionary = arena.marcacoes.marcas.get(arena.player, {})
		if not m.is_empty() and _prender(carta.world_to_minimap(m.pos), 13.0 * icone * k).distance_to(p) < 20.0 * k:
			_tirar()
		elif arena.player.alive and arena.marcacoes.set_waypoint(arena.player, carta.mundo(p)):
			Sfx.play("ui", -2.0)
			Settings.vibrar(12)

func _tirar() -> void:
	if arena.marcacoes.marcas.has(arena.player):
		arena.marcacoes.remove_waypoint(arena.player)
		Sfx.play("ui", -6.0)

# ---------------------------------------------------------------- desenho
func _draw() -> void:
	_ci = self
	if arena == null or carta.tela.size.x <= 0.0:
		return
	var b := moldura().duplicate()
	b.append(b[0])
	draw_polyline(b, Color(0.04, 0.06, 0.12, 0.9), 6.0 * k, true)
	draw_polyline(b, Color(1, 1, 1, 0.85), 2.0 * k, true)
	var z := arena.zone.status_text()
	if z != "":
		var f := _faixa()
		draw_style_box(Tema.caixa(Color(0.05, 0.07, 0.15, 0.82), int(15 * k)), f)
		_texto(f.position + Vector2(f.size.x * 0.5, 21 * k), z, 16.0 * k, BRANCO, 0.0)
	_botao(rect_fechar(), "x")
	_botao(rect_centro(), "mira")
	if arena.marcacoes.marcas.has(arena.player):
		_botao(rect_tirar(), "tirar")
	if not Settings.is_touch() and zoom < 1.05:
		_texto(Vector2(carta.tela.get_center().x, carta.tela.end.y - 12 * k), "Clique: marcar destino   •   Direito: tirar   •   Roda: zoom   •   Arrastar: mover   •   %s: fechar" % OS.get_keycode_string(Settings.tecla_mapa), 13.0 * k, Color(1, 1, 1, 0.9))

func _botao(r: Rect2, qual: String) -> void:
	draw_style_box(Tema.caixa(Color(0.05, 0.07, 0.15, 0.85), int(12 * k), int(maxf(1.5 * k, 1.0)), Color(1, 1, 1, 0.55)), r)
	var c := r.get_center()
	var e := r.size.x * 0.2
	match qual:
		"x":
			draw_line(c - Vector2(e, e), c + Vector2(e, e), BRANCO, 4.0 * k, true)
			draw_line(c + Vector2(e, -e), c + Vector2(-e, e), BRANCO, 4.0 * k, true)
		"mira":
			draw_arc(c, e * 0.95, 0, TAU, 28, BRANCO, 2.5 * k, true)
			draw_circle(c, e * 0.35, Color("ffd34d"))
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + d * e * 0.95, c + d * e * 1.6, BRANCO, 2.5 * k)
		"tirar":
			desenhar_marca(self, c, e, Color(0.55, 0.58, 0.66))
			draw_line(c - Vector2(e, e) * 1.2, c + Vector2(e, e) * 1.2, Color("ff5a5a"), 3.5 * k, true)
