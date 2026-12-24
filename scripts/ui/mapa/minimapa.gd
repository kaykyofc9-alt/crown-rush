class_name Minimapa
extends VistaMapa
## Minimapa do HUD: acompanha o jogador (norte para cima ou girando com a câmera) e abre o
## mapa grande ao toque. Só redesenha quando algo andou o bastante para aparecer.

const LADO := 205.0
const VISTA_CHAO := 430.0        # metros mostrados
const VISTA_AR := 760.0
const VISTA_NAVE := 1250.0
const RITMO := 1.0 / 20.0        # zona, equipe e destino: no máximo 20×/s

var _vista := VISTA_NAVE
var _pos := Vector2.INF
var _giro := INF
var _tempo := 0.0
var _dedo := -99
var _ini := Vector2.ZERO
var _tela := Vector2.ZERO
var desenhos := 0                # para os testes

func setup(m: MatchController) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	letra = 9.5
	icone = 0.9
	montar(m)

## Quadro do minimapa na tela: posição, tamanho e transparência vêm do editor de HUD.
static func quadro(s: Vector2) -> Rect2:
	var kk := s.y / 720.0
	var o: Dictionary = Settings.hud_layout.get("minimapa", {})
	var lado := LADO * kk * float(o.get("esc", 1.0))
	var c := Vector2(s.x, 0) + (o.get("pos", TouchControls.MINIMAPA_POS) as Vector2) * kk
	var r := Rect2(c - Vector2(lado, lado) * 0.5, Vector2(lado, lado))
	r.position = r.position.clamp(Vector2(4, 4), s - r.size - Vector2(4, 4))
	return r

func mostra_nome(n: Dictionary) -> bool:
	return not n.local

func _process(delta: float) -> void:
	if arena == null or arena.foco == null or not is_visible_in_tree():
		return
	if arena.mapa != null and arena.mapa.aberto:
		_pos = Vector2.INF      # coberto pelo mapa grande: não redesenha; volta atualizado
		return
	var s := get_viewport_rect().size
	if s != _tela:
		_tela = s
		k = s.y / 720.0
		_pos = Vector2.INF
	carta.tela = quadro(s)
	modulate.a = float((Settings.hud_layout.get("minimapa", {}) as Dictionary).get("alfa", 1.0))
	var alvo := VISTA_CHAO
	if arena.foco.state == Actor.State.IN_SHIP:
		alvo = VISTA_NAVE
	elif arena.foco.state != Actor.State.GROUND:
		alvo = VISTA_AR
	_vista = lerpf(_vista, alvo, 1.0 - exp(-delta * 2.5))
	if absf(_vista - alvo) < 1.0:
		_vista = alvo
	carta.escala = carta.tela.size.x / _vista
	var p := arena.foco.global_position
	carta.centro = Vector2(p.x, p.z)
	carta.rot = arena.rig.yaw if Settings.mapa_rotativo else 0.0
	_tempo += delta
	# meio pixel de movimento ou meio grau de giro já aparece; menos que isso, só no ritmo
	var andou := _pos.distance_to(carta.centro) * carta.escala > 0.5 or _vista != alvo
	var girou := absf(angle_difference(_giro, arena.rig.yaw)) > 0.009
	if (andou or girou) and _tempo >= 1.0 / 62.0 or _tempo >= RITMO:
		_pos = carta.centro
		_giro = arena.rig.yaw
		atualizar(_tempo)
		_tempo = 0.0
		desenhos += 1

func _draw() -> void:
	_ci = self
	if arena == null or carta.tela.size.x <= 0.0:
		return
	var b := moldura().duplicate()
	b.append(b[0])
	draw_polyline(b, Color(0.04, 0.06, 0.12, 0.85), 5.0 * k, true)
	draw_polyline(b, Color(1, 1, 1, 0.9), 1.8 * k, true)
	# norte: preso à borda, acompanha o giro
	var t := carta.tela
	var d := Vector2(0, -1).rotated(carta.rot)
	var h := t.size * 0.5 - Vector2(11, 11) * k
	var n := t.get_center() + d * minf(h.x / maxf(absf(d.x), 0.001), h.y / maxf(absf(d.y), 0.001))
	draw_circle(n, 9.5 * k, Color(0.05, 0.08, 0.16, 0.9), true, -1.0, true)
	_texto(n + Vector2(0, 4.6 * k), "N", 13.0 * k, Color("ffd34d"), 0.0)

func reservado() -> Array[Rect2]:
	var t := carta.tela
	var d := Vector2(0, -1).rotated(carta.rot)
	var h := t.size * 0.5 - Vector2(11, 11) * k
	return [_quadro(t.get_center() + d * minf(h.x / maxf(absf(d.x), 0.001), h.y / maxf(absf(d.y), 0.001)), 11.0 * k)]

## Toque curto no minimapa abre o mapa. Vem antes dos controles: o toque não vira tiro nem câmera.
func _input(e: InputEvent) -> void:
	if arena == null or get_tree().paused or not is_visible_in_tree() or arena.mapa.aberto:
		return
	var dedo := -99
	if e is InputEventScreenTouch:
		dedo = e.index
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not Settings.is_touch() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		dedo = -1
	elif e is InputEventScreenDrag and e.index == _dedo:
		get_viewport().set_input_as_handled()
		return
	else:
		return
	if e.pressed:
		if _dedo == -99 and carta.tela.has_point(e.position):
			_dedo = dedo
			_ini = e.position
			get_viewport().set_input_as_handled()
	elif dedo == _dedo:
		_dedo = -99
		if not e.is_canceled() and _ini.distance_to(e.position) < 24.0 * k:
			arena.mapa.abrir()
		get_viewport().set_input_as_handled()

## Pausou, saiu do aplicativo ou sumiu da tela com o dedo em cima: esquece o toque.
func _notification(que: int) -> void:
	if que in [NOTIFICATION_PAUSED, NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_dedo = -99
