class_name HUD
extends Control
## HUD desenhado num único _draw (poucos nós = barato no celular).

var arena: MatchController
var font: Font
var swap_hint := ""
var _feed: Array = []          # [{text, head, t}]
var _toasts: Array = []
var _message := ""
var _message_t := 0.0
var _hit_t := 0.0
var _hit_head := false
var _hit_kill := false
var _damage_t := 0.0
var _fire_kick := 0.0
var _show_fps := false
var _fps_smooth := 60.0
var _frame_ms := 16.0
var _end_panel: Control
var _pause_panel: PanelContainer
var _pause_btn: Button
var _som_btn: Button
var minimapa: Minimapa
var _fade := 0.0
var _fade_dur := 0.3
var _golpe_t := 0.0
var _golpe_frac := 1.0
var _elim_t := -1.0
var _mat_pulso := [0.0, 0.0, 0.0]

## Pisca o contador do material ganho.
func material_ganho(tipo: int) -> void:
	_mat_pulso[tipo] = 0.35

## Contadores de material (à direita da barra) e faixa do modo construir.
func _draw_materiais(s: Vector2, k: float, p: Actor) -> void:
	var cores := [Color(0.72, 0.5, 0.27), Color(0.62, 0.62, 0.66), Color(0.55, 0.65, 0.8)]
	var sw := 76.0 * k
	var x := s.x * 0.5 + (sw * 6 + 4.0 * k * 5) * 0.5 + 14 * k
	var y := s.y - 96.0 * k
	for m in 3:
		var r := Rect2(Vector2(x, y + m * 25 * k), Vector2(84 * k, 22 * k))
		var sel: bool = p.modo_construir and Construcao.material_para(p.inventory, p.material_construir) == m
		draw_rect(r, Color(0, 0, 0, 0.35))
		var cor: Color = cores[m].lightened(_mat_pulso[m] * 1.5)
		draw_rect(Rect2(r.position + Vector2(3, 3) * k, Vector2(16, 16) * k), cor)
		_text(r.position + Vector2(25 * k, 17 * k), str(p.inventory.materiais[m]), int(16 * k), Color(1, 0.9, 0.5) if sel else Color.WHITE)
		if sel:
			draw_rect(r, Color(1, 0.8, 0.15), false, 2.0 * k)
	if p.modo_construir:
		var nome: String = Construcao.NOMES[p.peca_construir]
		var txt := "CONSTRUIR: %s  (custa %d)" % [nome, DestruicaoDados.CUSTO_PECA]
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(19 * k)).x
		draw_rect(Rect2(Vector2(s.x * 0.5 - w * 0.5 - 12 * k, y - 78 * k), Vector2(w + 24 * k, 30 * k)), Color(0.1, 0.35, 0.75, 0.8))
		_text(Vector2(s.x * 0.5 - w * 0.5, y - 56 * k), txt, int(19 * k))

func setup(p_arena: MatchController) -> void:
	arena = p_arena
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # só as âncoras deixavam o HUD com tamanho 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	_show_fps = Settings.show_fps
	arena.kill_feed.connect(func(t: String, h: bool) -> void: _feed.push_front({"text": t, "head": h, "t": 6.0}))
	arena.message.connect(_on_message)
	arena.match_ended.connect(_show_end)
	arena.vencedor_definido.connect(_on_vencedor)
	process_mode = Node.PROCESS_MODE_ALWAYS
	minimapa = Minimapa.new()
	add_child(minimapa)
	minimapa.setup(arena)
	# botões invisíveis por cima dos ícones desenhados (engrenagem e alto-falante)
	_pause_btn = _botao_invisivel(36, _toggle_pause)
	_som_btn = _botao_invisivel(88, func() -> void: AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0)))

## Engrenagem e som ficam ao lado do minimapa, onde quer que ele esteja.
func _coluna_x(s: Vector2, k: float) -> float:
	var q := Minimapa.quadro(s)
	return q.position.x - 41 * k if q.end.x > s.x - 60 * k and q.position.y < 115 * k else s.x - 36 * k

var _col_x := -1.0
func _acertar_botoes(x: float, k: float) -> void:
	if is_equal_approx(x, _col_x):
		return
	_col_x = x
	for par in [[_pause_btn, 36.0], [_som_btn, 88.0]]:
		par[0].size = Vector2(52, 52) * k
		par[0].position = Vector2(x - 26 * k, (par[1] - 26.0) * k)

func _botao_invisivel(y: float, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	var k := get_viewport_rect().size.y / 720.0
	b.size = Vector2(52, 52) * k
	b.position = Vector2(get_viewport_rect().size.x - 284 * k, (y - 26) * k)
	b.pressed.connect(cb)
	add_child(b)
	return b

func _on_message(t: String) -> void:
	if not Settings.notificacoes:
		return
	# Compatibilidade com o aviso de salto emitido pela partida.
	_message = t.replace("Paraquedas abre sozinho", "Planador abre sozinho")
	_message_t = 3.0

## O aviso do alto espera a medalha de abate sair (os dois usam o mesmo lugar).
func _com_medalha() -> bool:
	return arena != null and arena.abates != null and arena.abates.medalha.visible

func toast(t: String) -> void:
	_toasts.push_front({"text": t, "t": 1.6})
	if _toasts.size() > 4:
		_toasts.pop_back()

func hit_marker(head: bool, kill: bool) -> void:
	_hit_t = 0.28
	_hit_head = head
	_hit_kill = kill

## Efeito de abate: clarão dourado nas bordas e a palavra ABATE.
var _abate_t := 0.0
func efeito_abate() -> void:
	_abate_t = 0.9

func on_fired() -> void:
	_fire_kick = 1.0

func flash_damage(attacker: Actor, dano := 20.0, capa := false) -> void:
	_damage_t = 0.6
	Settings.vibrar(25)
	if attacker != null and attacker != arena.player:
		_marcar_tiro(attacker, dano, capa)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_fps"):
		_show_fps = not _show_fps
	if event.is_action_pressed("pause") and _end_panel == null:
		toggle_pause()
		get_viewport().set_input_as_handled()

## Tela preta rápida (troca sala de espera → balão).
func fade(dur: float) -> void:
	_fade = 1.0
	_fade_dur = dur

## Barra de vida do objeto atingido pela picareta (árvore, carro).
## Objeto destrutível na mira da picareta: {vida, total, nome} ou {} (atualizado a cada 2 quadros).
var _alvo_info := {}
var _alvo_quadro := 0

func _atualizar_alvo() -> void:
	_alvo_quadro += 1
	if _alvo_quadro % 2 != 0:
		return
	var p := arena.player
	if p == null or not p.alive or p.state != Actor.State.GROUND or p.inventory.current != -1:
		_alvo_info = {}
		return
	_alvo_info = arena.info_destrutivel(p.pickaxe_ray(p.inventory.held().data.effective_range))

func golpe_obj(frac: float) -> void:
	_golpe_t = 1.2
	_golpe_frac = frac

func _process(delta: float) -> void:
	_hit_t = maxf(_hit_t - delta, 0.0)
	_abate_t = maxf(_abate_t - delta, 0.0)
	_damage_t = maxf(_damage_t - delta, 0.0)
	if not _com_medalha():
		_message_t = maxf(_message_t - delta, 0.0)
	_fade = maxf(_fade - delta / maxf(_fade_dur, 0.05), 0.0)
	_golpe_t = maxf(_golpe_t - delta, 0.0)
	for i in range(_sons.size() - 1, -1, -1):
		_sons[i][1] = float(_sons[i][1]) - delta * 0.8
		if float(_sons[i][1]) <= 0.0:
			_sons.remove_at(i)
	for i in range(_tiros.size() - 1, -1, -1):
		_tiros[i].t += delta
		if _tiros[i].t > TIRO_DURA:
			_tiros.remove_at(i)
	for m in 3:
		_mat_pulso[m] = maxf(float(_mat_pulso[m]) - delta, 0.0)
	if arena != null and arena.player != null:
		_atualizar_alvo()
	if _elim_t >= 0.0:
		_elim_t += delta
	_contar_lobby(delta)
	_fire_kick = move_toward(_fire_kick, 0.0, delta * 6.0)
	for f in _feed:
		f.t -= delta
	_feed = _feed.filter(func(f: Dictionary) -> bool: return f.t > 0.0)
	if _feed.size() > 5:
		_feed.resize(5)
	for t in _toasts:
		t.t -= delta
	_toasts = _toasts.filter(func(t: Dictionary) -> bool: return t.t > 0.0)
	var kk := get_viewport_rect().size.y / 720.0
	var i := 0
	for b in get_children():
		if b is Button and b.flat:
			b.position = Vector2(get_viewport_rect().size.x - 284 * kk, ([36, 88][mini(i, 1)] - 26) * kk)
			b.size = Vector2(52, 52) * kk
			i += 1
	_fps_smooth = lerpf(_fps_smooth, Engine.get_frames_per_second(), 0.1)
	_frame_ms = lerpf(_frame_ms, delta * 1000.0, 0.1)
	queue_redraw()

# ---------------------------------------------------------------- desenho
func _text(pos: Vector2, t: String, size: int, color := Color.WHITE, center := false) -> void:
	var p := pos
	if center:
		p.x -= font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.55))
	draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _draw() -> void:
	if arena == null or arena.player == null:
		return
	var s := get_viewport_rect().size
	var k := s.y / 720.0
	var p := arena.foco   # o jogador ou, no modo espectador, quem está sendo assistido
	var c := s * 0.5
	var assistindo := arena.espectador != null

	# Tela de luneta (sniper mirando): vinheta preta + retícula.
	var scoped := (arena.rig.scoped and p.aiming and p.alive) or teste_luneta
	_scope_in = move_toward(_scope_in, 1.0 if scoped else 0.0, get_process_delta_time() * 6.0)
	if scoped:
		_draw_luneta(s, c, k)

	# Vinheta vermelha de dano / vida baixa.
	if _damage_t > 0.0 or (p.alive and p.health < p.max_health * 0.25):
		var a := maxf(_damage_t * 0.5, (0.25 if p.health < p.max_health * 0.25 else 0.0))
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 0, 0, a * 0.35))

	# Mira de quadril: círculo fino + ponto. O raio mostra a dispersão real.
	if p.alive and p.state == Actor.State.GROUND and not scoped and not assistindo and not p.agua.molhado():
		var fov := deg_to_rad(arena.rig.camera.fov)
		var spread := deg_to_rad(p.current_spread())
		var rad := clampf(tan(spread) / tan(fov * 0.5) * s.y * 0.5, 4.0 * k, 120.0 * k) + _fire_kick * 4.0 * k
		# picareta mirando algo destrutível ao alcance: mira amarela
		var cor_mira := Color(1.0, 0.82, 0.2) if not _alvo_info.is_empty() else Color.WHITE
		var mirando_arma := p.aiming and p.inventory.held() != null and not p.inventory.held().is_melee()
		if mirando_arma:
			_draw_mira_arma(c, k, arena.rig.zoom, rad)
		else:
			# 4 traços + ponto: a abertura mostra a dispersão real (parado/andando/correndo/
			# pulando/agachado/atirando)
			var gap := maxf(rad, 7.0 * k)
			var tl := 7.0 * k
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + d * gap, c + d * (gap + tl), Color(0, 0, 0, 0.5), 3.8 * k)
				draw_line(c + d * (gap + 0.6 * k), c + d * (gap + tl - 0.6 * k), cor_mira, 1.9 * k)
		if not _alvo_info.is_empty():
			var vida: float = maxf(float(_alvo_info.vida), 0.0)
			var tot: float = float(_alvo_info.total)
			var txt := "%s  %d/%d" % [_alvo_info.nome, ceili(vida), roundi(tot)]
			_text(c + Vector2(0, 62 * k), txt, int(17 * k), Color(1, 1, 1, 0.95), true)
			var bw := 110.0 * k
			var br := Rect2(c.x - bw * 0.5, c.y + 70 * k, bw, 6 * k)
			draw_rect(br.grow(1.5 * k), Color(0, 0, 0, 0.55))
			draw_rect(Rect2(br.position, Vector2(bw * clampf(vida / maxf(tot, 1.0), 0.0, 1.0), br.size.y)), Color(1.0, 0.82, 0.2))
		# ponto central branco (contorno escuro p/ ler em qualquer fundo)
		if not mirando_arma:
			draw_circle(c, 2.6 * k, Color(0, 0, 0, 0.55))
			draw_circle(c, 1.6 * k, cor_mira)
		if _hit_t > 0.0:
			var hc := Color(1, 0.2, 0.2) if _hit_head else Color.WHITE
			if _hit_kill:
				hc = Color(1, 0.8, 0.2)
			var l := (10.0 + (6.0 if _hit_head else 0.0)) * k
			var g := 6.0 * k
			for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d * g, c + d * (g + l), hc, 3.0 * k)

	if p.alive and not scoped and not assistindo:
		_draw_sons(c, k)
	if p.alive and not assistindo:
		_draw_tiros(c, k)
		_draw_granadas(c, k, p)

	# Efeito de abate (opção "Efeitos de abate").
	if _abate_t > 0.0:
		var a := _abate_t / 0.9
		var sv := get_viewport_rect().size
		for i in 6:
			var w := (6 - i) * 7.0 * k
			draw_rect(Rect2(Vector2.ZERO, sv).grow(-i * 7.0 * k), Color(1, 0.75, 0.15, 0.06 * a), false, w)
		if not Settings.medalhas_abate:
			_text(c + Vector2(0, -70 * k - (1.0 - a) * 20.0 * k), "ABATE", int(34 * k), Color(1, 0.82, 0.2, a), true)

	# Progresso de recarga / cura.
	var prog := p.reload_progress()
	var what := "Recarregando"
	if p.using_item() != "":
		prog = p.use_progress()
		what = {"bandage": "Bandagem", "medkit": "Kit médico", "shield": "Escudo"}.get(p.using_item(), "")
	if prog > 0.0:
		var w := 160.0 * k
		draw_rect(Rect2(c.x - w * 0.5, c.y + 60 * k, w, 8 * k), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(c.x - w * 0.5, c.y + 60 * k, w * prog, 8 * k), Color(1, 0.85, 0.3))
		_text(Vector2(c.x, c.y + 54 * k), what, int(18 * k), Color.WHITE, true)

	_draw_status(s, k, c, p)
	_draw_folego(s, k, c, p)
	_draw_armas(s, k, p)
	_draw_topo(s, k, c, p)

	# Mensagem central e itens coletados.
	if _message_t > 0.0 and not _com_medalha():
		_text(Vector2(c.x, s.y * 0.3), _message, int(26 * k), Color(1, 0.9, 0.4, minf(_message_t, 1.0)), true)
	for i in _toasts.size():
		_text(Vector2(c.x + 180 * k, s.y * 0.62 + i * 22 * k), _toasts[i].text, int(17 * k), Color(0.8, 1, 0.8, minf(_toasts[i].t, 1.0)))
	if swap_hint != "" and not Settings.is_touch():
		_text(Vector2(c.x, s.y * 0.68), "[E] " + swap_hint, int(20 * k), Color.WHITE, true)

	# Kill feed (canto superior esquerdo).
	for i in _feed.size():
		var f: Dictionary = _feed[i]
		var col := Color(1, 0.85, 0.3) if f.head else Color.WHITE
		col.a = minf(f.t, 1.0)
		_text(Vector2(18 * k, (86 + i * 24) * k), ("★ " if f.head else "") + f.text, int(16 * k), col)

	_draw_marcas(s, k)

	# Barra de vida do objeto atingido pela picareta.
	if _golpe_t > 0.0:
		var a := minf(_golpe_t * 3.0, 1.0)
		var w := 120.0 * k
		var r := Rect2(c.x - w * 0.5, c.y + 38 * k, w, 9 * k)
		draw_rect(r.grow(2 * k), Color(0, 0, 0, 0.55 * a))
		draw_rect(Rect2(r.position, Vector2(w * _golpe_frac, r.size.y)), Color(0.4, 0.95, 0.45, a) if _golpe_frac > 0.0 else Color(1, 0.8, 0.2, a))
	# Queda livre / planador: altímetro à direita.
	if p.alive and (p.state == Actor.State.SKYDIVE or p.state == Actor.State.PARACHUTE):
		_draw_altimetro(s, k, p)
	# Sala de espera: contagem regressiva.
	if arena.aquecendo:
		var seg := ceili(arena.espera_restante)
		_text(Vector2(c.x, s.y * 0.2), "A PARTIDA COMEÇA EM", int(22 * k), Color(1, 1, 1, 0.9), true)
		var pulso := 1.0 + (0.25 if fmod(arena.espera_restante, 1.0) > 0.8 else 0.0)
		_text(Vector2(c.x, s.y * 0.2 + 58 * k), str(seg), int(56 * k * pulso), Color(1, 0.8, 0.25), true)
		_text(Vector2(c.x, s.y * 0.2 + 88 * k), "Sala de espera  •  armas de treino  •  sem dano", int(16 * k), Color(1, 1, 1, 0.75), true)
	# Você foi eliminado (antes do painel de resultado).
	if _elim_t >= 0.0:
		var a := clampf(_elim_t * 3.0, 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.12, 0.0, 0.02, 0.45 * a))
		if _end_panel == null:   # a faixa dá lugar à tela de resultado
			var y := s.y * 0.3
			var sobe := (1.0 - a) * 30.0 * k
			draw_rect(Rect2(0, y - 52 * k + sobe, s.x, 118 * k), Color(0, 0, 0, 0.55 * a))
			_text(Vector2(c.x, y + sobe), "VOCÊ FOI ELIMINADO", int(46 * k), Color(1, 0.28, 0.3, a), true)
			_text(Vector2(c.x, y + 48 * k + sobe), arena.causa_morte, int(20 * k), Color(1, 1, 1, 0.9 * a), true)
	if _fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, _fade))

	if _show_fps:
		_text(Vector2(18 * k, 230 * k), "FPS %d  (%.1f ms)" % [roundi(_fps_smooth), _frame_ms], int(18 * k), Color(0.6, 1, 0.6))
		_text(Vector2(18 * k, 252 * k), "draw %d  obj %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)], int(15 * k), Color(0.6, 1, 0.6))

# ---------------------------------------------------------------- HUD tático
const PAINEL := Color(0.04, 0.05, 0.07, 0.62)
const BORDA := Color(1, 1, 1, 0.16)
const ACENTO := Color(1.0, 0.72, 0.25)

## Painel com cantos chanfrados (estilo tático).
func _painel(r: Rect2, cor := PAINEL, chanfro := 8.0) -> void:
	var c := chanfro
	var pts := PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y - c),
		Vector2(r.end.x - c, r.end.y), Vector2(r.position.x, r.end.y), r.position + Vector2(0, c)])
	draw_colored_polygon(pts, cor)
	pts.append(pts[0])
	draw_polyline(pts, BORDA, 1.0)

## Barra em segmentos (um a cada "passo" pontos), com cor que muda com o valor.
func _barra(r: Rect2, valor: float, maximo: float, passo: float, cor: Color) -> void:
	draw_rect(r, Color(0, 0, 0, 0.5))
	var frac := clampf(valor / maximo, 0.0, 1.0)
	var cheio := Rect2(r.position, Vector2(r.size.x * frac, r.size.y))
	draw_rect(cheio, cor)
	draw_rect(Rect2(cheio.position, Vector2(cheio.size.x, r.size.y * 0.35)), Color(1, 1, 1, 0.18))
	var n := int(ceil(maximo / passo))
	for i in range(1, n):
		var x := r.position.x + r.size.x * (i * passo / maximo)
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.55), 2.0)

func _redondo(c: Vector2, r: float) -> void:
	draw_circle(c, r, Color(0.5, 0.51, 0.53, 0.75))
	draw_arc(c, r, 0, TAU, 32, Color(1, 1, 1, 0.9), 2.5)

## Barra horizontal com valor numérico numa aba escura à direita.
func _barra_valor(pos: Vector2, w: float, h: float, v: float, vmax: float, cor: Color, k: float) -> void:
	var tab := 58.0 * k
	draw_rect(Rect2(pos, Vector2(w, h)), Color(0, 0, 0, 0.45))
	var f := clampf(v / vmax, 0.0, 1.0)
	var bw := w - tab
	draw_rect(Rect2(pos, Vector2(bw * f, h)), cor)
	draw_rect(Rect2(pos, Vector2(bw * f, h * 0.38)), Color(1, 1, 1, 0.22))
	draw_rect(Rect2(pos + Vector2(bw, 0), Vector2(tab, h)), Color(0.12, 0.12, 0.14, 0.85))
	_text(pos + Vector2(bw + tab * 0.5, h * 0.82), str(ceili(v)), int(h * 0.95), Color.WHITE, true)

var _scope_in := 0.0
# marcas de som (estilo "efeitos sonoros visuais"): [posição, tempo, tipo 0=passo 1=tiro]
var _sons: Array = []
var _pe_poly := PackedVector2Array()

## Marcas ao mesmo tempo por tipo (passos, tiros, veículos).
const SOM_MAX := [3, 5, 2]
func marcar_som(pos: Vector3, tipo: int, quem := 0) -> void:
	# mesma origem recente: só renova (não empilha ícones)
	var iguais := 0
	var velha := -1
	for m: Array in _sons:
		if int(m[2]) != tipo:
			continue
		iguais += 1
		if velha < 0 or float(m[1]) < float(_sons[velha][1]):
			velha = _sons.find(m)
		if (quem != 0 and int(m[3]) == quem) or (m[0] as Vector3).distance_squared_to(pos) < 4.0:
			m[0] = pos
			m[1] = 1.0
			return
	if iguais >= int(SOM_MAX[tipo]):
		_sons.remove_at(velha)
	_sons.append([pos, 1.0, tipo, quem])

# ---------------------------------------------------------------- de onde vêm os tiros
## Quem acertou o jogador vira uma seta dupla em volta da mira, apontando para o atirador e
## girando com a câmera: vermelha na vida, azul enquanto o escudo segura, dourada se foi capa.
## Mais dano = seta maior. Rajada do mesmo atirador reforça a mesma seta.
const TIRO_DURA := 1.6
const TIRO_VIDA := Color(1.0, 0.2, 0.16)
const TIRO_ESCUDO := Color(0.25, 0.7, 1.0)
const TIRO_CAPA := Color(1.0, 0.76, 0.18)
var _tiros: Array[Dictionary] = []   # {quem, pos, t, dano, cor}

func _marcar_tiro(quem: Actor, dano: float, capa: bool) -> void:
	var cor := TIRO_CAPA if capa else (TIRO_ESCUDO if arena.player.shield > 0.0 else TIRO_VIDA)
	for m in _tiros:
		if m.quem == quem.get_instance_id():
			m.dano = minf(m.dano * (1.0 - m.t / TIRO_DURA) + dano, 120.0)
			m.pos = quem.global_position
			m.t = 0.0
			m.cor = cor
			return
	_tiros.append({"quem": quem.get_instance_id(), "pos": quem.global_position, "t": 0.0, "dano": dano, "cor": cor})
	if _tiros.size() > 6:
		_tiros.pop_front()

func _draw_tiros(c: Vector2, k: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if _tiros.is_empty() or cam == null:
		return
	for m in _tiros:
		var v: Vector3 = cam.global_basis.inverse() * ((m.pos as Vector3) - cam.global_position)
		var ang := atan2(v.x, -v.z)
		var dir := Vector2(sin(ang), -cos(ang))
		var t: float = m.t
		var a := 1.0 - smoothstep(TIRO_DURA * 0.55, TIRO_DURA, t)
		var soco := 1.0 - smoothstep(0.0, 0.16, t)          # entra grande e assenta
		var forca := clampf(float(m.dano) / 70.0, 0.0, 1.0)
		var cor: Color = m.cor
		var raio := (118.0 + 16.0 * soco) * k
		# faixa curva em degradê atrás da seta: mais forte no meio, some nas pontas
		var meia := lerpf(0.26, 0.5, forca)
		var pts := PackedVector2Array()
		var cores := PackedColorArray()
		var n := 14
		for i in n + 1:
			var u := float(i) / n * 2.0 - 1.0
			pts.append(c + Vector2.from_angle(ang - PI * 0.5 + u * meia) * raio)
			cores.append(Color(cor, a * (1.0 - u * u)))
		draw_polyline_colors(pts, cores, (5.0 + 3.0 * forca) * k, true)
		var esc := lerpf(1.15, 1.6, forca) * (1.0 + 0.35 * soco) * k
		_seta(c + dir * (raio + 15.0 * k), ang, esc, cor.lerp(Color.WHITE, soco * 0.6), a)
		# segunda seta, menor, correndo para fora
		var corre := fmod(t * 1.8, 1.0)
		_seta(c + dir * (raio + (26.0 + 12.0 * corre) * k * lerpf(1.0, 1.25, forca)), ang, esc * 0.68, cor, a * (1.0 - corre) * 0.85)

## Seta em V apontando para cima (girada por "ang"): sombra, corpo e filete claro.
func _seta(pos: Vector2, ang: float, esc: float, cor: Color, a: float) -> void:
	if a <= 0.01:
		return
	var pt := PackedVector2Array([Vector2(0, -9), Vector2(13, 6), Vector2(8.5, 8), Vector2(0, -1), Vector2(-8.5, 8), Vector2(-13, 6)])
	draw_set_transform(pos, ang, Vector2(esc, esc))
	var sombra := pt.duplicate()
	sombra.append(pt[0])
	draw_polyline(sombra, Color(0, 0, 0, 0.5 * a), 3.4, true)
	draw_colored_polygon(pt, Color(cor, a))
	draw_polyline(PackedVector2Array([pt[5], pt[0], pt[1]]), Color(cor.lerp(Color.WHITE, 0.65), a), 1.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Marcas de som em volta da mira (estilo "efeitos sonoros visuais"): um arco no anel na
## direção do som e o ícone logo fora dele — pegadas brancas (passos), setinha laranja
## (tiro), roda amarela (veículo). Mais perto = arco mais largo, ícone maior e mais forte.
const SOM_COR := [Color(1, 1, 1), Color(1.0, 0.42, 0.22), Color(1.0, 0.82, 0.25)]
const SOM_ALCANCE := [32.0, 110.0, 70.0]
func _draw_sons(c: Vector2, k: float) -> void:
	if _sons.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _pe_poly.is_empty():
		for i in 12:
			var a := TAU * i / 12.0
			_pe_poly.append(Vector2(cos(a), sin(a)))
	var raio := minf(get_viewport_rect().size.y * 0.27, 210.0 * k)
	for m: Array in _sons:
		var tipo := int(m[2])
		var v: Vector3 = cam.global_basis.inverse() * ((m[0] as Vector3) - cam.global_position)
		var ang := atan2(v.x, -v.z)                     # 0 = à frente (em cima na tela)
		var dir := Vector2(sin(ang), -cos(ang))
		var perto := clampf(1.0 - Vector2(v.x, v.z).length() / float(SOM_ALCANCE[tipo]), 0.0, 1.0)
		var a: float = clampf(float(m[1]) * 1.6, 0.0, 1.0) * lerpf(0.55, 1.0, perto)
		var cor: Color = SOM_COR[tipo]
		# arco no anel (sombra + cor)
		var meia := deg_to_rad(lerpf(9.0, 22.0, perto))
		var a0 := ang - PI * 0.5 - meia
		var a1 := ang - PI * 0.5 + meia
		draw_arc(c, raio, a0, a1, 18, Color(0, 0, 0, 0.35 * a), 8.0 * k, true)
		draw_arc(c, raio, a0, a1, 18, Color(cor, 0.9 * a), 4.5 * k, true)
		# ícone de pé, fora do anel
		var centro := c + dir * (raio + 24.0 * k)
		var esc := lerpf(1.35, 2.1, perto) * k
		draw_set_transform(centro, 0.0, Vector2(esc, esc))
		match tipo:
			0:
				for lado in [-1.0, 1.0]:
					var o := Vector2(lado * 5.5, lado * 3.0)
					_elipse(o + Vector2(0, -3.5), Vector2(4.2, 7.0), Color(0, 0, 0, 0.5 * a), 1.3)
					_elipse(o + Vector2(0, -3.5), Vector2(4.2, 7.0), Color(cor, 0.95 * a), 1.0)
					_elipse(o + Vector2(0, 6.0), Vector2(3.4, 3.6), Color(0, 0, 0, 0.5 * a), 1.35)
					_elipse(o + Vector2(0, 6.0), Vector2(3.4, 3.6), Color(cor, 0.95 * a), 1.0)
			1:
				# tiro ouvido: setinha para fora, com um tranco quando o som chega
				var tranco := clampf((float(m[1]) - 0.8) * 5.0, 0.0, 1.0)
				_seta(c + dir * (raio + (13.0 + 6.0 * tranco) * k), ang, lerpf(0.75, 1.05, perto) * k, cor, a)
			_:
				draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 20, Color(0, 0, 0, 0.45 * a), 4.5)
				draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 20, Color(cor, 0.95 * a), 3.0)
				draw_circle(Vector2.ZERO, 2.6, Color(cor, 0.95 * a))
				for i in 4:
					var r := Vector2.from_angle(TAU * i / 4.0 + 0.4)
					draw_line(r * 2.6, r * 7.0, Color(cor, 0.95 * a), 1.8)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Aviso de granada (perto do jogador): ícone onde ela vai parar, com o tempo do pavio em
## volta e a distância. Cor pela distância: vermelho dentro do raio da explosão, laranja na
## borda, amarelo mais longe. Fora da tela: o ícone vai para a borda de um anel em volta da
## mira, com uma seta para onde ela está.
const GRANADA_AVISO := 3.0          # avisa até 3x o raio da explosão
func _draw_granadas(c: Vector2, k: float, p: Actor) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var vermelho := Color(1.0, 0.16, 0.12)
	var amarelo := Color(1.0, 0.86, 0.2)
	for no in get_tree().get_nodes_in_group("granadas"):
		var g := no as Granada
		if g == null or not is_instance_valid(g):
			continue
		var alvo: Vector3 = g.pouso if g.pouso != Vector3.INF else g.global_position
		var d := alvo.distance_to(p.global_position)
		if d > Granada.RAIO * GRANADA_AVISO:
			continue
		var perigo := clampf((d - Granada.RAIO * 0.6) / (Granada.RAIO * (GRANADA_AVISO - 0.6)), 0.0, 1.0)
		var cor := vermelho.lerp(amarelo, perigo)
		var pisca := 1.0
		if d < Granada.RAIO:
			pisca = 0.65 + 0.35 * absf(sin(Time.get_ticks_msec() * 0.012))
		var ponto := Vector2.ZERO
		var na_tela := not cam.is_position_behind(alvo + Vector3.UP * 0.3)
		if na_tela:
			ponto = cam.unproject_position(alvo + Vector3.UP * 0.3)
			na_tela = Rect2(Vector2(40, 40) * k, get_viewport_rect().size - Vector2(80, 80) * k).has_point(ponto)
		if not na_tela:
			var v: Vector3 = cam.global_basis.inverse() * (alvo - cam.global_position)
			var ang := atan2(v.x, -v.z)
			var dir := Vector2(sin(ang), -cos(ang))
			var raio := minf(get_viewport_rect().size.y * 0.27, 210.0 * k) + 62.0 * k
			ponto = c + dir * raio
			# seta para fora, apontando para a granada
			var ponta := ponto + dir * 26.0 * k
			var lado := Vector2(-dir.y, dir.x) * 9.0 * k
			draw_colored_polygon(PackedVector2Array([ponta, ponto + dir * 14.0 * k + lado, ponto + dir * 14.0 * k - lado]), Color(cor, 0.95 * pisca))
		var r := 15.0 * k
		draw_circle(ponto, r + 3.0 * k, Color(0, 0, 0, 0.55))
		draw_circle(ponto, r, Color(cor, 0.28 * pisca))
		# pavio: anel que vai se fechando
		var frac := g.restante() / Granada.PAVIO
		draw_arc(ponto, r, -PI * 0.5, -PI * 0.5 + TAU * frac, 28, Color(cor, 0.95 * pisca), 3.2 * k, true)
		# granada: corpo, alça e argola
		draw_circle(ponto + Vector2(0, 2.0) * k, 6.2 * k, Color(cor, pisca))
		draw_rect(Rect2(ponto + Vector2(-2.4, -7.5) * k, Vector2(4.8, 4.2) * k), Color(cor, pisca))
		draw_arc(ponto + Vector2(4.6, -6.5) * k, 2.6 * k, 0.0, TAU, 10, Color(cor, pisca), 1.4 * k)
		_text(ponto + Vector2(0, r + 15.0 * k), "%d m" % roundi(d), int(15 * k), Color(cor, pisca), true)

func _elipse(o: Vector2, r: Vector2, cor: Color, cresce: float) -> void:
	var pts := PackedVector2Array()
	for q in _pe_poly:
		pts.append(o + q * r * cresce)
	draw_colored_polygon(pts, cor)
var teste_luneta := false   # só para o teste de fotos

## Luneta de sniper: lente com borda escura e sombra interna, retícula duplex com
## mil-dots, marcas de queda da bala, ponto iluminado vermelho e reflexo na lente.
## Mira da arma por cima do ombro (sem luneta): ponto vermelho (1x) ou holográfica 2x.
## O ponto não abre com a dispersão; um anel fino e discreto mostra o cone real.
func _draw_mira_arma(c: Vector2, k: float, mag: float, rad: float) -> void:
	var verm := Color(1.0, 0.16, 0.12)
	if mag < 1.5:
		draw_circle(c, 4.2 * k, Color(1.0, 0.2, 0.15, 0.18))
		draw_circle(c, 2.4 * k, verm)
		draw_circle(c, 1.0 * k, Color(1, 0.75, 0.7))
	else:
		# holográfica: anel + chevron com ponta no centro + marcas de distância
		draw_arc(c, 17.0 * k, 0, TAU, 48, Color(1.0, 0.2, 0.15, 0.85), 1.5 * k, true)
		draw_line(c, c + Vector2(-6.5, 6.5) * k, verm, 1.8 * k, true)
		draw_line(c, c + Vector2(6.5, 6.5) * k, verm, 1.8 * k, true)
		for n in 2:
			var y := (10.0 + n * 5.0) * k
			draw_line(c + Vector2(-2.0 * k, y), c + Vector2(2.0 * k, y), verm, 1.3 * k)
		_text(c + Vector2(28.0 * k, -16.0 * k), "%dx" % roundi(mag), int(12 * k), Color(1, 1, 1, 0.45), true)
	if rad > 9.0 * k:
		draw_arc(c, rad, 0, TAU, 40, Color(1, 1, 1, 0.18), 1.0 * k, true)

func _draw_luneta(s: Vector2, c: Vector2, k: float) -> void:
	var r := s.y * lerpf(0.40, 0.47, _scope_in)
	# a respiração mexe a câmera (CameraRig), então a retícula fica no centro e o mundo balança
	var o := c
	# preto fora da lente
	draw_rect(Rect2(0, 0, o.x - r + 1.0, s.y), Color.BLACK)
	draw_rect(Rect2(o.x + r - 1.0, 0, s.x - o.x - r + 1.0, s.y), Color.BLACK)
	draw_rect(Rect2(o.x - r, 0, r * 2.0, o.y - r + 1.0), Color.BLACK)
	draw_rect(Rect2(o.x - r, o.y + r - 1.0, r * 2.0, s.y - o.y - r + 1.0), Color.BLACK)
	draw_arc(o, r + r * 0.25, 0, TAU, 96, Color.BLACK, r * 0.5)
	# sombra interna da lente (degradê para dentro) + aro metálico
	for i in 7:
		var f := float(i) / 7.0
		draw_arc(o, r - f * r * 0.16, 0, TAU, 96, Color(0, 0, 0, 0.32 * (1.0 - f)), r * 0.03)
	draw_arc(o, r, 0, TAU, 96, Color(0.16, 0.17, 0.19), 3.0 * k, true)
	# tom levemente azulado do vidro e reflexo no canto
	draw_circle(o, r, Color(0.55, 0.7, 0.9, 0.05))
	draw_arc(o + Vector2(-r, -r) * 0.08, r * 0.86, PI * 1.08, PI * 1.42, 32, Color(1, 1, 1, 0.07), r * 0.05, true)
	# retícula duplex: postes grossos nas bordas, fio fino no centro
	var preto := Color(0.02, 0.02, 0.02, 0.95)
	var fino := 1.4 * k
	var grosso := 5.0 * k
	var meio := r * 0.38
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
		draw_line(o + d * meio, o + d * r, preto, grosso)
		draw_line(o + d * 3.0 * k, o + d * meio, preto, fino, true)
		# mil-dots
		for n in range(1, 5):
			var pd: Vector2 = o + d * meio * n / 5.0
			draw_circle(pd, 2.3 * k, preto)
	# marcas de queda da bala (BDC) abaixo do centro, cada vez mais largas
	for n in range(1, 4):
		var y := o.y + meio * (0.22 + n * 0.17)
		var w := (6.0 + n * 3.0) * k
		draw_line(Vector2(o.x - w, y), Vector2(o.x + w, y), preto, fino, true)
	# ponto central iluminado (brilha um pouco)
	draw_circle(o, 3.2 * k, Color(1, 0.15, 0.1, 0.25))
	draw_circle(o, 1.7 * k, Color(1, 0.22, 0.15))
	# zoom no canto da lente
	_text(o + Vector2(r * 0.62, r * 0.78), "%dx" % roundi(arena.rig.zoom), int(16 * k), Color(1, 1, 1, 0.5), true)

## Retrato redondo do personagem (o do jogador ou o de quem está sendo assistido).
func _draw_retrato(c: Vector2, r: float, p: Actor) -> void:
	var quem: String = p.visual.estilo
	var t := Retratos.jogador() if p.is_player else Retratos.de(quem, "skin_ghost")
	if t == null:
		draw_circle(c, r, Color(0.85, 0.85, 0.88))
		Icones.desenhar(self, "pessoa", c + Vector2(0, 2), r * 0.75, Color(0.15, 0.15, 0.17))
		return
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 28:
		var d := Vector2.from_angle(TAU * i / 28.0)
		pts.append(c + d * r)
		uvs.append(Vector2(0.5, 0.5) + d * 0.5)
	draw_colored_polygon(pts, Color.WHITE, uvs, t)

func _draw_status(s: Vector2, k: float, c: Vector2, p: Actor) -> void:
	# card do jogador (canto superior esquerdo)
	var card := Rect2(Vector2(14, 12) * k, Vector2(240, 46) * k)
	_painel(card, Color(0.1, 0.1, 0.12, 0.7), 4 * k)
	var av := card.position + Vector2(24, 23) * k
	draw_circle(av, 18 * k, Catalogo.cor_item(Perfil.equipado_em("avatares")))
	_draw_retrato(av, 16.5 * k, p)
	draw_rect(Rect2(card.position + Vector2(38, 2) * k, Vector2(14, 16) * k), ACENTO)
	_text(card.position + Vector2(45, 15) * k, "1", int(13 * k), Color(0.1, 0.1, 0.1), true)
	_text(card.position + Vector2(58, 18) * k, p.display_name, int(15 * k))
	var bx := card.position.x + 58 * k
	var bw := card.size.x - 64 * k
	draw_rect(Rect2(bx, card.position.y + 24 * k, bw * clampf(p.shield / maxf(p.max_shield, 1.0), 0.0, 1.0), 7 * k), Color(0.2, 0.6, 1.0))
	draw_rect(Rect2(bx, card.position.y + 33 * k, bw * clampf(p.health / p.max_health, 0.0, 1.0), 8 * k), Color(0.35, 0.9, 0.25))
	# vida e escudo (canto inferior esquerdo)
	var x0 := 40.0 * k
	var y0 := s.y - 72.0 * k
	Icones.desenhar(self, "escudo", Vector2(22 * k, y0 + 9 * k), 11 * k, Color.WHITE)
	_barra_valor(Vector2(x0, y0), 300 * k, 19 * k, p.shield, p.max_shield, Color(0.15, 0.62, 1.0), k)
	Icones.desenhar(self, "cruz", Vector2(22 * k, y0 + 38 * k), 10 * k, Color(0.4, 0.9, 0.3))
	var frac := p.health / p.max_health
	var cor := Color(0.35, 0.9, 0.25) if frac > 0.25 else Color(0.95, 0.3, 0.25)
	_barra_valor(Vector2(x0, y0 + 29 * k), 300 * k, 19 * k, p.health, p.max_health, cor, k)

## Fôlego: aparece quando começa a faltar ar e some depois de encher. Ciano; amarelo abaixo
## de 30%; vermelho piscando abaixo de 15%. Aviso do veículo afundando fica no alto.
var _folego_a := 0.0
var _folego_pos := {}
func _draw_folego(s: Vector2, k: float, c: Vector2, p: Actor) -> void:
	var f := p.agua.folego
	var usa := p.alive and (f.submerso or not f.cheio())
	_folego_a = move_toward(_folego_a, 1.0 if usa else 0.0, get_process_delta_time() * (6.0 if usa else 1.4))
	if _folego_a > 0.01:
		if _folego_pos.is_empty():
			_folego_pos = {"pos": Vector2(22, -11), "esc": 1.0, "alfa": 1.0}
			_folego_pos.merge(Settings.hud_layout.get("folego", {}), true)
		var fr := f.fracao()
		var cor := Color(0.25, 0.92, 1.0)
		if fr < f.cfg.critico:
			cor = Color(1.0, 0.24, 0.2)
		elif fr < f.cfg.aviso:
			cor = Color(1.0, 0.84, 0.2)
		var t := Time.get_ticks_msec() * 0.001
		var pulso := 0.0
		if fr < f.cfg.aviso and f.submerso:
			pulso = 0.5 + 0.5 * sin(t * (16.0 if fr < f.cfg.critico else 9.0))
		var kk: float = k * float(_folego_pos.esc)
		var a: float = _folego_a * float(_folego_pos.alfa)
		var o := Vector2(_folego_pos.pos.x * k, s.y + _folego_pos.pos.y * k)
		Icones.desenhar(self, "folego", o, (11.0 + 2.0 * pulso) * kk, Color(cor, a))
		var r := Rect2(o + Vector2(18, -7) * kk, Vector2(242, 14) * kk)
		draw_rect(r.grow(1.5 * kk + pulso * 1.5 * kk), Color(cor.lerp(Color.BLACK, 0.75 - 0.5 * pulso), 0.75 * a))
		# gomos: se distingue da barra de escudo mesmo de relance
		var n := 10
		var lg := r.size.x / n
		for i in n:
			var cheio := clampf(fr * n - i, 0.0, 1.0)
			if cheio > 0.0:
				draw_rect(Rect2(r.position + Vector2(i * lg + 1.0 * kk, 1.5 * kk), Vector2((lg - 2.0 * kk) * cheio, r.size.y - 3.0 * kk)), Color(cor.lerp(Color.WHITE, pulso * 0.35), a))
		if f.afogando:
			_text(Vector2(c.x, c.y - 120 * k), "SEM AR! SUBA PARA RESPIRAR", int(26 * k), Color(1.0, 0.35, 0.3, 0.6 + 0.4 * pulso), true)
	if p.alive and p.veiculo != null and p.veiculo.agua.apagado:
		var b := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		var w := 560.0 * k
		var rr := Rect2(c.x - w * 0.5, 120 * k, w, 44 * k)
		_painel(rr, Color(0.55 + 0.25 * b, 0.08, 0.06, 0.88), 8 * k)
		_text(rr.position + Vector2(w * 0.5, 30 * k), "VEÍCULO AFUNDANDO — SAIA IMEDIATAMENTE!", int(22 * k), Color.WHITE, true)

func _draw_armas(s: Vector2, k: float, p: Actor) -> void:
	if DestruicaoDados.CONSTRUCAO_ATIVA:
		_draw_materiais(s, k, p)
	if p.escudo != null:
		_draw_escudo(s, k, p.escudo)
	var inv := p.inventory
	var held := inv.held()
	var raridade := [Color(0.5, 0.5, 0.52), Color(0.25, 0.6, 0.2), Color(0.15, 0.45, 0.85), Color(0.5, 0.2, 0.75), Color(0.85, 0.55, 0.1)]
	var sw := 76.0 * k
	var gap := 4.0 * k
	var x0 := s.x * 0.5 - (sw * 6 + gap * 5) * 0.5
	var y0 := s.y - 96.0 * k
	for i in 6:
		var r := Rect2(x0 + i * (sw + gap), y0, sw, sw)
		var bg := Color(0.45, 0.45, 0.47)
		var sel := inv.current == i - 1
		# na água só o drone e o kit valem: o resto fica apagado
		var apagado := p.agua.molhado() and not (i >= 1 and inv.drone_slot == i - 1) and not (i == 4 and inv.medkits > 0)
		var arma_kind := -1
		var cont := ""
		var icone := ""
		if i >= 1 and inv.granada_slot == i - 1 and inv.granadas > 0:
			bg = Color(0.4, 0.55, 0.2)
			icone = "granada"
			cont = str(inv.granadas)
		elif i >= 1 and inv.drone_slot == i - 1 and p.drone != null:
			bg = Color(0.85, 0.6, 0.1)
			icone = "drone"
			var rest := p.drone.recarga_restante()
			cont = str(ceili(rest)) + "s" if rest > 0.0 else ""
		elif i <= 3:
			var wi: WeaponInstance = inv.melee if i == 0 else inv.slots[i - 1]
			if wi != null:
				bg = raridade[clampi(wi.data.rarity, 0, 4)]
				arma_kind = wi.data.kind
				if not wi.is_melee():
					cont = str(wi.mag + int(inv.ammo.get(wi.data.ammo_type, 0)))
			else:
				bg = Color(0.25, 0.25, 0.27)
		elif i == 4:
			var n_kit := inv.bandages + inv.medkits
			if n_kit > 0:
				bg = Color(0.2, 0.55, 0.2)
				icone = "kit"
				cont = str(n_kit)
		else:
			if inv.shield_potions > 0:
				bg = Color(0.15, 0.4, 0.8)
				icone = "pocao"
				cont = str(inv.shield_potions)
		var vazio := arma_kind < 0 and icone == ""
		# fundo transparente (só um véu escuro); a raridade/tipo vira uma faixa embaixo
		draw_rect(r, Color(0, 0, 0, 0.16 if vazio else 0.3))
		if apagado:
			draw_rect(r, Color(0.02, 0.1, 0.16, 0.5))
		if not vazio:
			draw_rect(Rect2(r.position + Vector2(0, r.size.y - 5 * k), Vector2(r.size.x, 5 * k)), Color(bg, 0.95))
		if arma_kind >= 0:
			Icones.arma(self, arma_kind, Rect2(r.position + Vector2(7, 6) * k, Vector2(sw - 14 * k, sw - 26 * k)), Color.WHITE if not sel else Color(1, 0.93, 0.6))
		elif icone != "":
			Icones.desenhar(self, icone, r.get_center() - Vector2(0, 6) * k, 22 * k, Color.WHITE)
		if cont != "":
			_text(r.end - Vector2(6, 6) * k - Vector2(font.get_string_size(cont, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * k)).x, 0), cont, int(17 * k))
		if sel:
			draw_rect(r, Color(1, 0.8, 0.15), false, 3.0 * k)
		else:
			draw_rect(r, Color(1, 1, 1, 0.18), false, 1.0)
	if not Settings.is_touch() and p.pode_mexer_mochila():
		# PC: lembrete da tecla da mochila
		var cm := Vector2(x0 + 6 * sw + 5 * gap + 34 * k, y0 + sw * 0.42)
		draw_circle(cm, 25 * k, Color(0, 0, 0, 0.35))
		Icones.desenhar(self, "mochila", cm, 14 * k, Color.WHITE)
		_text(cm + Vector2(0, 42 * k), "TAB", int(14 * k), Color(1, 1, 1, 0.8), true)
	# munição (acima da barra)
	if held and not held.is_melee():
		var reserva: int = inv.ammo.get(held.data.ammo_type, 0)
		var w := 150.0 * k
		var c := Vector2(s.x * 0.5, y0 - 30 * k)
		var pts := PackedVector2Array([c + Vector2(-w * 0.5 + 8 * k, -19 * k), c + Vector2(w * 0.5 + 8 * k, -19 * k), c + Vector2(w * 0.5 - 8 * k, 19 * k), c + Vector2(-w * 0.5 - 8 * k, 19 * k)])
		draw_colored_polygon(pts, Color(0.35, 0.36, 0.38, 0.85))
		var cor_mun := Color.WHITE if held.mag > held.data.magazine * 0.25 else Color(1, 0.45, 0.35)
		_text(c + Vector2(-14 * k, 10 * k) - Vector2(font.get_string_size(str(held.mag), HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * k)).x, 0), str(held.mag), int(26 * k), cor_mun)
		draw_line(c + Vector2(-4, -12) * k, c + Vector2(-4, 12) * k, Color(1, 1, 1, 0.8), 2.0)
		_text(c + Vector2(6 * k, 10 * k), str(reserva), int(26 * k))
		Icones.desenhar(self, "balas", c + Vector2(w * 0.5 - 20 * k, 0), 11 * k, Color.WHITE)

func _draw_topo(s: Vector2, k: float, c: Vector2, p: Actor) -> void:
	# bússola: faixa com graus a cada 15° e pontos cardeais
	var w := 560.0 * k
	var r := Rect2(c.x - w * 0.5, 10 * k, w, 44 * k)
	for i in 28:
		var t := float(i) / 27.0
		var a := 0.55 * (1.0 - absf(t - 0.5) * 2.0) + 0.05
		draw_rect(Rect2(r.position.x + r.size.x * t, r.position.y, r.size.x / 27.0 + 1, r.size.y), Color(0.25, 0.26, 0.28, a))
	var rumo := fposmod(rad_to_deg(-arena.rig.yaw), 360.0)
	var nomes := {0: "N", 45: "NE", 90: "L", 135: "SE", 180: "S", 225: "SO", 270: "O", 315: "NO"}
	var px_grau := w / 110.0
	for g in range(0, 360, 15):
		var d := fposmod(g - rumo + 180.0, 360.0) - 180.0
		if absf(d) > 54.0:
			continue
		var x := c.x + d * px_grau
		var alfa := 1.0 - absf(d) / 54.0
		if nomes.has(g):
			var grande: bool = g % 90 == 0
			_text(Vector2(x, r.position.y + (36 if grande else 34) * k), nomes[g], int((30 if grande else 22) * k), Color(1, 1, 1, 0.4 + alfa * 0.6), true)
		else:
			draw_line(Vector2(x, r.position.y + 10 * k), Vector2(x, r.position.y + 18 * k), Color(1, 1, 1, alfa), 2.0)
			_text(Vector2(x, r.position.y + 37 * k), str(g), int(15 * k), Color(1, 1, 1, 0.3 + alfa * 0.7), true)
	var tri := PackedVector2Array([Vector2(c.x - 10 * k, r.position.y - 2 * k), Vector2(c.x + 10 * k, r.position.y - 2 * k), Vector2(c.x, r.position.y + 12 * k)])
	draw_colored_polygon(tri, Color(1, 1, 1, 0.9))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0, 0, 0, 0.6), 1.5)
	# zona (texto) abaixo da bússola
	var zs := "" if arena.equipes else arena.zone.status_text()     # no 4x4, aí fica o placar
	if zs != "":
		var zc := Color(0.85, 0.6, 1) if arena.zone.phase == ZoneController.Phase.SHRINK else Color(1, 1, 1, 0.9)
		_text(Vector2(c.x, r.end.y + 20 * k), zs, int(15 * k), zc, true)
	if p.alive and not arena.zone.is_inside(p.global_position) and arena.zone.phase_index >= 0:
		_text(Vector2(c.x, r.end.y + 42 * k), "VOCÊ ESTÁ NA TEMPESTADE  -%d/s" % int(arena.zone.current_damage()), int(17 * k), Color(1, 0.4, 0.9), true)
	# botões redondos ao lado do minimapa (engrenagem = menu, alto-falante = som)
	var bx := _coluna_x(s, k)
	_acertar_botoes(bx, k)
	_redondo(Vector2(bx, 36 * k), 23 * k)
	Icones.desenhar(self, "engrenagem", Vector2(bx, 36 * k), 15 * k, Color.WHITE)
	_redondo(Vector2(bx, 88 * k), 23 * k)
	Icones.desenhar(self, "mudo" if AudioServer.is_bus_mute(0) else "som", Vector2(bx + 2 * k, 88 * k), 15 * k, Color.WHITE)
	# cronômetro da zona, vivos e abates (abaixo do minimapa)
	var quadro := Minimapa.quadro(s)
	var mm := 205.0 * k
	var ox := clampf(quadro.get_center().x - mm * 0.5, 4.0, s.x - mm - 12 * k)
	var py := quadro.end.y + 18 * k
	if py + 115 * k > s.y:
		py = quadro.position.y - 100 * k   # minimapa embaixo: o placar vai para cima dele
	var pill := Rect2(ox, py - 15 * k, mm, 30 * k)
	draw_rect(pill, Color(0.2, 0.2, 0.22, 0.65))
	Icones.desenhar(self, "tempestade", Vector2(ox + 16 * k, py), 12 * k, Color.WHITE)
	var tl := int(ceil(arena.zone.time_left))
	_text(Vector2(ox + 32 * k, py + 7 * k), "%02d:%02d" % [tl / 60, tl % 60], int(19 * k))
	# placar: VIVOS e ABATES em dois quadros com rótulo e número grande
	var qy := py + 21 * k
	var qw := (mm - 8 * k) * 0.5
	var qh := 50 * k
	for i in 2:
		var q := Rect2(ox + i * (qw + 8 * k), qy, qw, qh)
		_painel(q, Color(0.08, 0.08, 0.12, 0.72), 7.0 * k)
		var cor := Color.WHITE if i == 0 else ACENTO
		Icones.desenhar(self, "pessoa" if i == 0 else "caveira", q.position + Vector2(17 * k, 31 * k), 11 * k, cor)
		_text(q.position + Vector2(qw * 0.5 + 8 * k, 15 * k), "VIVOS" if i == 0 else "ABATES", int(12 * k), Color(1, 1, 1, 0.75), true)
		_text(q.position + Vector2(qw * 0.5 + 8 * k, 42 * k), str(arena.alive_count if i == 0 else p.kills), int(26 * k), cor, true)
	_text(Vector2(ox + mm * 0.5, py + 88 * k), arena.island.region_name(arena.foco.global_position), int(14 * k), Color(1, 1, 1, 0.85), true)

# ---------------------------------------------------------------- destino marcado, no mundo
## Símbolo e distância no lugar do destino; fora da tela, preso à borda com uma seta.
func _draw_marcas(s: Vector2, k: float) -> void:
	if arena.mapa.aberto or arena.marcacoes.marcas.is_empty():
		return
	var cam := arena.rig.camera
	var area := Rect2(Vector2(70, 110) * k, s - Vector2(140, 250) * k)
	for d: Actor in arena.marcacoes.visiveis(arena.player):
		var m: Dictionary = arena.marcacoes.marcas[d]
		var alvo: Vector3 = m.pos + Vector3.UP * 3.0
		var cor := arena.marcacoes.cor(d)
		var atras := cam.is_position_behind(alvo)
		var p := cam.unproject_position(alvo)
		if atras or not area.has_point(p):
			var c := area.get_center()
			var v := (p - c) * (-1.0 if atras else 1.0)
			if atras and v.y < 0.0:
				v.y = -v.y            # atrás do jogador: a seta fica embaixo
			var h := area.size * 0.5
			var dir := v.normalized() if v.length() > 1.0 else Vector2.DOWN
			p = c + dir * minf(h.x / maxf(absf(dir.x), 0.001), h.y / maxf(absf(dir.y), 0.001))
			var q := p + dir * 21 * k
			draw_colored_polygon(PackedVector2Array([q + dir * 9 * k, q + dir.orthogonal() * 7 * k, q - dir.orthogonal() * 7 * k]), cor)
		var e: float = 1.0 + 0.8 * pow(1.0 - minf(m.t / 0.3, 1.0), 2.0)
		VistaMapa.desenhar_marca(self, p, 10.0 * k * e, cor)
		_text(p + Vector2(0, 30 * k), "%d m" % roundi(m.dist), int(15 * k), Color.WHITE, true)

# ---------------------------------------------------------------- telas
func _panel(title: String) -> Array:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.08, 0.2, 0.92)
	sb.corner_radius_top_left = 18
	sb.corner_radius_top_right = 18
	sb.corner_radius_bottom_left = 18
	sb.corner_radius_bottom_right = 18
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", Color(1, 0.79, 0.24))
	box.add_child(l)
	add_child(panel)
	return [panel, box]

func _button(box: VBoxContainer, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 64)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(cb)
	box.add_child(b)

func toggle_pause() -> void:
	_toggle_pause()

## Celular: o app foi para segundo plano (ligação, notificação, botão início) com a partida
## rolando: abre a pausa, para o jogador não voltar já morto. Só no celular: no PC, perder
## o foco da janela não pausa.
func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_PAUSED and what != NOTIFICATION_APPLICATION_FOCUS_OUT:
		return
	if not OS.has_feature("mobile") or arena == null or arena.finished:
		return
	if _pause_panel == null and _end_panel == null:
		_toggle_pause()

## Online: a conexão caiu. Oferece voltar ao mesmo lugar (o servidor guarda por um tempo).
func conexao_caiu(motivo: String) -> void:
	if _end_panel != null:
		return
	if _pause_panel != null:
		_pause_panel.queue_free()
	var pb := _panel(motivo)
	_pause_panel = pb[0]
	_pause_panel.set_meta("queda", true)
	_button(pb[1], "Voltar à partida", func() -> void: arena.reconectar())
	_button(pb[1], "Ir para o lobby", _go_menu)
	_pause_panel.position = get_viewport_rect().size * 0.5 - Vector2(200, 130)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _toggle_pause() -> void:
	if _pause_panel != null and _pause_panel.has_meta("queda"):
		return
	Sfx.play("ui")
	if _pause_panel != null:
		_pause_panel.queue_free()
		_pause_panel = null
		get_tree().paused = false
		if not Settings.is_touch():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	# partida encerrada (inclusive durante a faixa "eliminado", antes do resultado):
	# não abre a pausa por cima da tela de resultado
	if _end_panel != null or arena.finished:
		return
	var pb := _panel("Menu" if arena.cliente else "Pausado")
	_pause_panel = pb[0]
	_pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = not arena.cliente      # online a partida não para
	_button(pb[1], "Continuar a partida", _toggle_pause)
	_button(pb[1], "Voltar para o lobby", _go_menu)
	_pause_panel.position = get_viewport_rect().size * 0.5 - Vector2(200, 130)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _show_end(victory: bool, place: int) -> void:
	if _pause_panel:
		_pause_panel.queue_free()
		_pause_panel = null
		get_tree().paused = false
	if not victory and not arena.equipes:
		# 1º a faixa "VOCÊ FOI ELIMINADO", depois o resultado
		_elim_t = 0.0
		Sfx.play("eliminado", -2.0)
		await get_tree().create_timer(1.8).timeout
	# no 4x4 só há 1º e 2º: perder não conta como 2º lugar de um battle royale
	_ganho = Perfil.fim_de_partida(50 if arena.equipes and not victory else place, arena.player.kills, arena.player.survived_time, victory, arena.actors.size())
	_lugar = place
	_abrir_resultado("A COROA É SUA!" if victory else ("DERROTA" if arena.equipes else "VOCÊ FOI ELIMINADO"), victory)
	if victory:
		Sfx.play("kill")

# ---------------------------------------------------------------- resultado e espectador
## Segundos até voltar sozinho para o lobby (tela de resultado aberta).
const VOLTA_LOBBY_S := 45.0
var _lobby_t := -1.0
var _btn_lobby: Button
var _btn_assistir: Button
var _lbl_sub: Label
var _ganho := {}
var _lugar := 0
var _barra_esp: Control
var _lbl_esp: Label

func _abrir_resultado(titulo: String, vitoria: bool) -> void:
	var p := arena.player
	if _end_panel:
		_end_panel.queue_free()
	# centralizado por contêiner: serve para qualquer tamanho de tela
	var meio := CenterContainer.new()
	meio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(meio)
	meio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # depois do add_child
	_end_panel = meio
	var painel := Tema.painel(26)
	meio.add_child(painel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	painel.add_child(box)
	var rot := func(t: String, tam: int, cor: Color) -> Label:
		var l := Tema.rotulo(t, tam, cor)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		return l
	rot.call(titulo, 40, Tema.AMARELO if vitoria or arena.vencedor != null else Tema.VERMELHO)
	_lbl_sub = rot.call("", 18, Tema.TEXTO_2)
	rot.call("#%d de %d" % [_lugar, 2 if arena.equipes else arena.actors.size()], 58, Tema.AMARELO if _lugar <= 3 else Tema.TEXTO)
	var linha := HBoxContainer.new()
	linha.alignment = BoxContainer.ALIGNMENT_CENTER
	linha.add_theme_constant_override("separation", 12)
	box.add_child(linha)
	var seg := int(p.survived_time)
	for par: Array in [["ABATES", str(p.kills)], ["DANO CAUSADO", str(roundi(p.damage_dealt))], ["TEMPO VIVO", "%d:%02d" % [seg / 60, seg % 60]]]:
		var carta := PanelContainer.new()
		carta.add_theme_stylebox_override("panel", Tema.caixa(Tema.FUNDO_2, 10, 0, Color.TRANSPARENT, 12))
		carta.custom_minimum_size = Vector2(170, 0)
		var v := VBoxContainer.new()
		carta.add_child(v)
		for t: Array in [[par[1], 34, Tema.TEXTO], [par[0], 15, Tema.TEXTO_2]]:
			var l := Tema.rotulo(t[0], t[1], t[2])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
		linha.add_child(carta)
	rot.call("+%d XP     +%d ouro" % [_ganho.get("xp", 0), _ganho.get("ouro", 0)], 20, Tema.AMARELO)
	var botoes := HBoxContainer.new()
	botoes.alignment = BoxContainer.ALIGNMENT_CENTER
	botoes.add_theme_constant_override("separation", 14)
	box.add_child(botoes)
	_btn_assistir = null
	if not vitoria and not arena.equipes:
		_btn_assistir = _botao_resultado(botoes, "ASSISTIR", "primario", _assistir)
	_btn_lobby = _botao_resultado(botoes, "", "escuro", _go_menu)
	# na vitória a volta automática espera a música acabar; o botão funciona o tempo todo
	_lobby_t = maxf(VOLTA_LOBBY_S, MusicManager.victory_remaining() + 3.0 if vitoria else 0.0)
	_contar_lobby(0.0)
	_atualizar_sub()

func _botao_resultado(pai: Control, t: String, tipo: String, cb: Callable) -> Button:
	var b := Tema.botao(t, tipo, 22)
	b.custom_minimum_size = Vector2(290, 60)
	b.focus_mode = Control.FOCUS_NONE   # Espaço/Enter apertados na hora da morte não escolhem
	b.pressed.connect(cb)
	pai.add_child(b)
	return b

## Causa da morte e, se já acabou, quem venceu (aí não há mais o que assistir).
func _atualizar_sub() -> void:
	if _lbl_sub == null or not is_instance_valid(_lbl_sub):
		return
	var t := "" if arena.player.alive else arena.causa_morte
	if arena.vencedor != null:
		t += "\nVencedor: %s" % arena.vencedor.display_name
		if _btn_assistir:
			_btn_assistir.visible = false
	_lbl_sub.text = t
	_lbl_sub.visible = t != ""

func _contar_lobby(delta: float) -> void:
	if _lobby_t < 0.0 or _btn_lobby == null:
		return
	_lobby_t -= delta
	_btn_lobby.text = "VOLTAR PARA O LOBBY" + (" (%d)" % maxi(ceili(_lobby_t), 0) if _lobby_t <= VOLTA_LOBBY_S else "")
	if _lobby_t <= 0.0:
		_lobby_t = -1.0
		_go_menu()

func _assistir() -> void:
	Sfx.play("ui")
	_lobby_t = -1.0
	_elim_t = -1.0
	_damage_t = 0.0
	_tiros.clear()
	_btn_lobby = null
	_end_panel.queue_free()
	_end_panel = null
	arena.assistir()
	_montar_barra_espectador()

## 4x4: eliminado na rodada, assiste ao time até a próxima.
func assistir_rodada() -> void:
	_damage_t = 0.0
	_tiros.clear()
	arena.assistir()
	_montar_barra_espectador()

func voltar_a_jogar() -> void:
	if _barra_esp:
		_barra_esp.queue_free()
		_barra_esp = null

func _montar_barra_espectador() -> void:
	_barra_esp = CenterContainer.new()
	_barra_esp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_barra_esp)
	_barra_esp.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var y := 134.0 if arena.equipes else 70.0      # no 4x4, embaixo do placar
	_barra_esp.offset_top = y
	_barra_esp.offset_bottom = y + 56.0
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_barra_esp.add_child(h)
	_botao_resultado(h, "<", "escuro", arena.espectador.trocar.bind(-1)).custom_minimum_size = Vector2(56, 48)
	var pn := Tema.painel(8)
	_lbl_esp = Tema.rotulo("", 19)
	_lbl_esp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_esp.custom_minimum_size = Vector2(290, 0)
	pn.add_child(_lbl_esp)
	h.add_child(pn)
	_botao_resultado(h, ">", "escuro", arena.espectador.trocar.bind(1)).custom_minimum_size = Vector2(56, 48)
	_botao_resultado(h, "LOBBY", "perigo", _go_menu).custom_minimum_size = Vector2(120, 48)
	arena.espectador.trocou.connect(func(a: Actor) -> void: _lbl_esp.text = "Assistindo: " + a.display_name)
	_lbl_esp.text = "Assistindo: " + (arena.foco.display_name if arena.foco != arena.player else "ninguém")

## Sobrou um só: quem já assistia vê o resultado final; quem ainda está na tela de
## eliminado só vê o nome do vencedor aparecer.
func _on_vencedor(_v: Actor) -> void:
	if arena.espectador == null:
		_atualizar_sub()
		return
	await get_tree().create_timer(2.5).timeout
	if _barra_esp:
		_barra_esp.queue_free()
		_barra_esp = null
	_abrir_resultado("FIM DA PARTIDA", false)

func _go_menu() -> void:
	MusicManager.transition_to_lobby()
	Rede.sair()
	get_tree().paused = false
	Sfx.play("ui")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

## Altímetro: régua vertical com a altura, marca do planador e velocidade em km/h.
func _draw_altimetro(s: Vector2, k: float, p: Actor) -> void:
	var alt := maxf(p.global_position.y - p.ground_height_below(), 0.0)
	var topo := arena.rules.ship_height
	var toque := Settings.is_touch()
	var x := s.x - (365.0 if toque else 130.0) * k
	var y0 := s.y * (0.3 if toque else 0.40)
	var h := s.y * (0.42 if toque else 0.35)
	var r := Rect2(x - 6 * k, y0, 12 * k, h)
	draw_rect(r.grow(3 * k), Color(0, 0, 0, 0.45))
	var f := clampf(alt / topo, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, r.end.y - h * f, r.size.x, h * f), Color(0.55, 0.85, 1.0, 0.85))
	# marca onde o planador abre
	var ap := arena.movement.parachute_open_height / topo
	var ym := r.end.y - h * ap
	draw_line(Vector2(x - 14 * k, ym), Vector2(x + 14 * k, ym), Color(1, 0.8, 0.25), 2.0 * k)
	var yp := r.end.y - h * f
	var seta := PackedVector2Array([Vector2(x - 12 * k, yp), Vector2(x - 26 * k, yp - 8 * k), Vector2(x - 26 * k, yp + 8 * k)])
	draw_colored_polygon(seta, Color.WHITE)
	_text(Vector2(x - 34 * k, yp + 7 * k) - Vector2(font.get_string_size("%d m" % int(alt), HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * k)).x, 0), "%d m" % int(alt), int(20 * k))
	var kmh := int(-p.velocity.y * 3.6)
	var cor := Color(1, 0.55, 0.35) if p.mergulho > 0.5 else Color.WHITE
	_text(Vector2(x, r.end.y + 30 * k), "%d km/h" % kmh, int(18 * k), cor, true)
	var limite := arena.movement.glider_min_height
	var minimo := r.end.y - h * limite / topo
	draw_line(Vector2(x - 10 * k, minimo), Vector2(x + 10 * k, minimo), Color("ff7754"), 2.0 * k)
	var aberto := p.state == Actor.State.PARACHUTE
	var dica := "Pular: abrir/fechar planador"
	if alt <= limite:
		dica = "Planador até o pouso" if aberto else "Muito baixo para abrir"
	var acao := "Correr" if Settings.is_touch() else "Shift"
	var direcao := "Analógico" if Settings.is_touch() else "WASD"
	var guia := "%s: %s · %s: mergulhar" % [direcao, "pilotar" if aberto else "planar", acao]
	var centro := Vector2(s.x * 0.5, s.y * 0.81)
	draw_rect(Rect2(centro - Vector2(160, 21) * k, Vector2(320, 53) * k), Color(0.04, 0.05, 0.12, 0.68))
	_text(centro, dica, int(18 * k), Color("ffe09a"), true)
	_text(centro + Vector2(0, 22 * k), guia, int(15 * k), Color.WHITE, true)

## Núcleo de Escudo: barras de energia e integridade acima das barras de vida,
## escudo ligado em destaque, recarga após quebrar e atalhos (PC).
func _draw_escudo(s: Vector2, k: float, e: EscudoEnergia) -> void:
	var largura := 150.0 * k
	# canto esquerdo, logo acima das barras de escudo/vida
	var x := 22.0 * k
	var y := s.y - 160.0 * k
	draw_rect(Rect2(x - 6 * k, y - 6 * k, largura + 12 * k, 70 * k), Color(0, 0, 0, 0.3))
	var nome: String = EscudoDados.NOMES[e.tipo] if e.ligado() else "Escudo"
	var cor_nome := Color(0.5, 0.9, 1.0) if e.ligado() else Color(1, 1, 1, 0.85)
	var espera := e.bloqueado_ate - EscudoEnergia.agora()
	if espera > 0.0:
		nome = "Quebrado %.0fs" % ceilf(espera)
		cor_nome = Color(1, 0.5, 0.4)
	_text(Vector2(x, y + 12 * k), nome, int(14 * k), cor_nome)
	# energia
	var fe := e.energia / EscudoDados.ENERGIA_MAX
	draw_rect(Rect2(x, y + 20 * k, largura, 10 * k), Color(0.1, 0.12, 0.16, 0.85))
	draw_rect(Rect2(x, y + 20 * k, largura * fe, 10 * k), Color(0.3, 0.8, 1.0) if e.energia >= EscudoDados.ENERGIA_MIN_ATIVAR else Color(0.4, 0.5, 0.6))
	draw_line(Vector2(x + largura * EscudoDados.ENERGIA_MIN_ATIVAR / EscudoDados.ENERGIA_MAX, y + 20 * k), Vector2(x + largura * EscudoDados.ENERGIA_MIN_ATIVAR / EscudoDados.ENERGIA_MAX, y + 30 * k), Color(1, 1, 1, 0.6), 1.0)
	# integridade
	var fi := e.integridade / 100.0
	draw_rect(Rect2(x, y + 34 * k, largura, 7 * k), Color(0.1, 0.12, 0.16, 0.85))
	draw_rect(Rect2(x, y + 34 * k, largura * fi, 7 * k), Color(1.0, 0.4, 0.3).lerp(Color(0.92, 0.97, 1.0), fi))
	# três escudos (ícones; atalhos no PC)
	var nomes := ["escudo_guard", "escudo_bastion", "escudo_dome"]
	for i in 3:
		var c := Vector2(x + largura * (i + 0.5) / 3.0, y + 54 * k)
		var sel := e.tipo == i + 1
		Icones.desenhar(self, nomes[i], c, 9 * k, Color(1, 0.85, 0.4) if sel else Color(1, 1, 1, 0.75))
		if not Settings.is_touch():
			_text(c + Vector2(11 * k, 5 * k), str(7 + i), int(11 * k), Color(1, 1, 1, 0.6))
