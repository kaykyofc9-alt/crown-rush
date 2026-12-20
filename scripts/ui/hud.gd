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
var _damage_dir := 0.0
var _fire_kick := 0.0
var _show_fps := false
var _fps_smooth := 60.0
var _frame_ms := 16.0
var _end_panel: PanelContainer
var _pause_panel: PanelContainer
var _pause_btn: Button

func setup(p_arena: MatchController) -> void:
	arena = p_arena
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	_show_fps = Settings.show_fps
	arena.kill_feed.connect(func(t: String, h: bool) -> void: _feed.push_front({"text": t, "head": h, "t": 6.0}))
	arena.message.connect(_on_message)
	arena.match_ended.connect(_show_end)
	_pause_btn = Button.new()
	_pause_btn.text = "II"
	_pause_btn.position = Vector2(14, 14)
	_pause_btn.custom_minimum_size = Vector2(56, 48)
	_pause_btn.pressed.connect(_toggle_pause)
	add_child(_pause_btn)

func _on_message(t: String) -> void:
	_message = t
	_message_t = 3.0

func toast(t: String) -> void:
	_toasts.push_front({"text": t, "t": 1.6})
	if _toasts.size() > 4:
		_toasts.pop_back()

func hit_marker(head: bool, kill: bool) -> void:
	_hit_t = 0.28
	_hit_head = head
	_hit_kill = kill

func on_fired() -> void:
	_fire_kick = 1.0

func flash_damage(attacker: Actor) -> void:
	_damage_t = 0.6
	if attacker != null and is_instance_valid(arena.rig):
		var to := attacker.global_position - arena.player.global_position
		_damage_dir = atan2(-to.x, -to.z) - arena.rig.yaw

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_fps"):
		_show_fps = not _show_fps

func _process(delta: float) -> void:
	_hit_t = maxf(_hit_t - delta, 0.0)
	_damage_t = maxf(_damage_t - delta, 0.0)
	_message_t = maxf(_message_t - delta, 0.0)
	_fire_kick = move_toward(_fire_kick, 0.0, delta * 6.0)
	for f in _feed:
		f.t -= delta
	_feed = _feed.filter(func(f: Dictionary) -> bool: return f.t > 0.0)
	if _feed.size() > 5:
		_feed.resize(5)
	for t in _toasts:
		t.t -= delta
	_toasts = _toasts.filter(func(t: Dictionary) -> bool: return t.t > 0.0)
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
	var p := arena.player
	var c := s * 0.5

	# Tela de luneta (sniper mirando): vinheta preta + retícula.
	var scoped := arena.rig.scoped and p.aiming and p.alive
	if scoped:
		var r := s.y * 0.46
		draw_rect(Rect2(0, 0, c.x - r, s.y), Color.BLACK)
		draw_rect(Rect2(c.x + r, 0, s.x - c.x - r, s.y), Color.BLACK)
		draw_arc(c, r, 0, TAU, 96, Color.BLACK, s.y * 0.12)
		draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(0, 0, 0, 0.8), 2.0)
		draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(0, 0, 0, 0.8), 2.0)
		draw_circle(c, 2.5, Color(1, 0.2, 0.2))

	# Vinheta vermelha de dano / vida baixa.
	if _damage_t > 0.0 or (p.alive and p.health < p.max_health * 0.25):
		var a := maxf(_damage_t * 0.5, (0.25 if p.health < p.max_health * 0.25 else 0.0))
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 0, 0, a * 0.35))
		if _damage_t > 0.0:
			var dirv := Vector2(sin(-_damage_dir), -cos(-_damage_dir))
			draw_circle(c + dirv * 130.0 * k, 14.0 * k, Color(1, 0.2, 0.2, _damage_t))

	# Mira de quadril: círculo fino + ponto. O raio mostra a dispersão real.
	if p.alive and p.state == Actor.State.GROUND and not scoped:
		var fov := deg_to_rad(arena.rig.camera.fov)
		var spread := deg_to_rad(p.current_spread())
		var rad := clampf(tan(spread) / tan(fov * 0.5) * s.y * 0.5, 4.0 * k, 120.0 * k) + _fire_kick * 4.0 * k
		draw_arc(c, rad, 0, TAU, 48, Color(1, 1, 1, 0.85), 1.5 * k)
		draw_circle(c, 2.2 * k, Color.WHITE)
		if _hit_t > 0.0:
			var hc := Color(1, 0.2, 0.2) if _hit_head else Color.WHITE
			if _hit_kill:
				hc = Color(1, 0.8, 0.2)
			var l := (10.0 + (6.0 if _hit_head else 0.0)) * k
			var g := 6.0 * k
			for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d * g, c + d * (g + l), hc, 3.0 * k)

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
	_draw_armas(s, k, p)
	_draw_topo(s, k, c, p)

	# Mensagem central e itens coletados.
	if _message_t > 0.0:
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
		_text(Vector2(84 * k, (34 + i * 24) * k), ("★ " if f.head else "") + f.text, int(16 * k), col)

	_draw_minimap(s, k)

	if _show_fps:
		_text(Vector2(84 * k, s.y - 150 * k), "FPS %d  (%.1f ms)" % [roundi(_fps_smooth), _frame_ms], int(18 * k), Color(0.6, 1, 0.6))
		_text(Vector2(84 * k, s.y - 128 * k), "draw %d  obj %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)], int(15 * k), Color(0.6, 1, 0.6))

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

func _draw_status(s: Vector2, k: float, c: Vector2, p: Actor) -> void:
	var w := 340.0 * k
	var r := Rect2(c.x - w * 0.5, s.y - 74 * k, w, 60 * k)
	_painel(r, PAINEL, 10 * k)
	var frac := p.health / p.max_health
	var cor_vida := Color(0.35, 0.9, 0.45) if frac > 0.5 else (Color(0.95, 0.8, 0.25) if frac > 0.25 else Color(0.95, 0.3, 0.25))
	var bx := r.position.x + 44 * k
	var bw := w - 56 * k
	if p.max_shield > 0.0:
		_barra(Rect2(bx, r.position.y + 10 * k, bw, 9 * k), p.shield, p.max_shield, 25.0, Color(0.3, 0.65, 1.0))
	_barra(Rect2(bx, r.position.y + 25 * k, bw, 16 * k), p.health, p.max_health, 50.0, cor_vida)
	# ícones: escudo e cruz
	var ic := Vector2(r.position.x + 22 * k, r.position.y + 15 * k)
	draw_colored_polygon(PackedVector2Array([ic + Vector2(-7, -6) * k, ic + Vector2(7, -6) * k, ic + Vector2(6, 2) * k, ic + Vector2(0, 7) * k, ic + Vector2(-6, 2) * k]), Color(0.45, 0.75, 1, 0.9))
	var cr := Vector2(r.position.x + 22 * k, r.position.y + 33 * k)
	draw_rect(Rect2(cr - Vector2(7, 2.5) * k, Vector2(14, 5) * k), cor_vida)
	draw_rect(Rect2(cr - Vector2(2.5, 7) * k, Vector2(5, 14) * k), cor_vida)
	_text(Vector2(bx, r.end.y - 6 * k), "%d / %d" % [ceili(p.health), int(p.max_health)], int(14 * k), Color(1, 1, 1, 0.9))
	if p.shield > 0.0:
		_text(Vector2(bx + bw - 64 * k, r.end.y - 6 * k), "ESC %d" % ceili(p.shield), int(13 * k), Color(0.7, 0.88, 1))
	var inv := p.inventory
	_text(Vector2(bx + bw * 0.42, r.end.y - 6 * k), "CURA %d   POÇÃO %d" % [inv.bandages + inv.medkits, inv.shield_potions], int(12 * k), Color(1, 1, 1, 0.6))

func _draw_armas(s: Vector2, k: float, p: Actor) -> void:
	var inv := p.inventory
	var held := inv.held()
	# arma atual em destaque (canto inferior direito, acima dos botões de toque no PC)
	var w := 250.0 * k
	var r := Rect2(s.x - w - 18 * k, s.y - 150 * k, w, 62 * k) if not Settings.is_touch() else Rect2(s.x * 0.5 + 190 * k, s.y - 74 * k, w * 0.8, 60 * k)
	_painel(r, PAINEL, 10 * k)
	var rc: Color = [Color(0.75, 0.75, 0.78), Color(0.35, 0.85, 0.4), Color(0.3, 0.6, 1), Color(0.72, 0.4, 1), Color(1, 0.72, 0.2)][clampi(held.data.rarity, 0, 4)]
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 3 * k), Vector2(r.size.x, 3 * k)), rc)
	_text(r.position + Vector2(12, 22) * k, held.data.display_name.to_upper(), int(14 * k), Color(1, 1, 1, 0.85))
	if not held.is_melee():
		var reserva: int = inv.ammo.get(held.data.ammo_type, 0)
		var cor_mun := Color.WHITE if held.mag > held.data.magazine * 0.25 else Color(1, 0.45, 0.35)
		_text(r.position + Vector2(12, 52) * k, "%d" % held.mag, int(28 * k), cor_mun)
		_text(r.position + Vector2(12 + 18 * str(held.mag).length() + 10, 52) * k, "/ %d" % reserva, int(16 * k), Color(1, 1, 1, 0.6))
	else:
		_text(r.position + Vector2(12, 50) * k, "CORPO A CORPO", int(14 * k), Color(1, 1, 1, 0.55))
	# fileira de slots (pequenos) acima
	var sw := 50.0 * k
	var sy := r.position.y - 40 * k
	for i in range(-1, Inventory.SLOTS):
		var sr := Rect2(r.position.x + (i + 1) * (sw + 4 * k), sy, sw, 34 * k)
		var sel := inv.current == i
		_painel(sr, Color(0.04, 0.05, 0.07, 0.75 if sel else 0.5), 5 * k)
		if sel:
			draw_rect(Rect2(sr.position, Vector2(sr.size.x, 2 * k)), ACENTO)
		var wi: WeaponInstance = inv.melee if i == -1 else inv.slots[i]
		_text(sr.position + Vector2(4, 12) * k, str(i + 2) if i >= 0 else "1", int(10 * k), Color(1, 1, 1, 0.45))
		if wi != null:
			var nome := wi.data.display_name.split(" ")[0]
			_text(sr.position + Vector2(4, 28) * k, nome.substr(0, 7), int(11 * k), wi.data.color.lightened(0.35))

func _draw_topo(s: Vector2, k: float, c: Vector2, p: Actor) -> void:
	# bússola
	var w := 360.0 * k
	var r := Rect2(c.x - w * 0.5, 10 * k, w, 30 * k)
	_painel(r, Color(0.04, 0.05, 0.07, 0.45), 6 * k)
	var rumo := fposmod(rad_to_deg(-arena.rig.yaw), 360.0)
	var nomes := {0: "N", 45: "NE", 90: "L", 135: "SE", 180: "S", 225: "SO", 270: "O", 315: "NO"}
	var px_por_grau := w / 120.0
	for g in range(0, 360, 15):
		var d := fposmod(g - rumo + 180.0, 360.0) - 180.0
		if absf(d) > 58.0:
			continue
		var x := c.x + d * px_por_grau
		var alto := 8.0 if g % 45 == 0 else 4.0
		draw_line(Vector2(x, r.end.y - alto * k), Vector2(x, r.end.y - 1), Color(1, 1, 1, 0.6), 1.0)
		if nomes.has(g):
			_text(Vector2(x, r.position.y + 15 * k), nomes[g], int((14 if g % 90 == 0 else 11) * k), ACENTO if g == 0 else Color.WHITE, true)
	draw_colored_polygon(PackedVector2Array([Vector2(c.x - 5 * k, r.end.y + 6 * k), Vector2(c.x + 5 * k, r.end.y + 6 * k), Vector2(c.x, r.end.y)]), ACENTO)
	_text(Vector2(c.x, r.end.y + 20 * k), "%03d°" % int(rumo), int(11 * k), Color(1, 1, 1, 0.6), true)
	# vivos e abates (ao lado do minimapa)
	var mx := s.x - 186 * k - 16 * k
	for i in 2:
		var br := Rect2(mx - (i + 1) * 74 * k, 16 * k, 68 * k, 40 * k)
		_painel(br, PAINEL, 6 * k)
		var rot: String = "VIVOS" if i == 1 else "ABATES"
		var val := arena.alive_count if i == 1 else p.kills
		_text(br.position + Vector2(34, 14) * k, rot, int(10 * k), Color(1, 1, 1, 0.55), true)
		_text(br.position + Vector2(34, 34) * k, str(val), int(19 * k), ACENTO if i == 0 else Color.WHITE, true)
	# zona
	var zs := arena.zone.status_text()
	if zs != "":
		var zc := Color(0.85, 0.6, 1) if arena.zone.phase == ZoneController.Phase.SHRINK else Color(1, 1, 1, 0.9)
		_text(Vector2(c.x, r.end.y + 40 * k), zs, int(15 * k), zc, true)
	if p.alive and not arena.zone.is_inside(p.global_position) and arena.zone.phase_index >= 0:
		_text(Vector2(c.x, r.end.y + 62 * k), "VOCÊ ESTÁ NA TEMPESTADE  -%d/s" % int(arena.zone.current_damage()), int(17 * k), Color(1, 0.4, 0.9), true)

var _map_tex: Texture2D
var _map_tex_checked := false

func _draw_minimap(s: Vector2, k: float) -> void:
	var size := 170.0 * k
	var origin := Vector2(s.x - size - 16 * k, 16 * k)
	if not _map_tex_checked:
		_map_tex_checked = true
		_map_tex = arena.island.minimap_texture()
	var pp := arena.player.global_position
	# Janela do minimapa (m): mapa pequeno mostra tudo; mapa grande mostra a região do jogador.
	var span: float = arena.rules.map_size if arena.rules.map_size <= 800.0 else 900.0
	var half_map: float = arena.rules.map_size * 0.5
	var view_c := Vector2.ZERO if span >= arena.rules.map_size else Vector2(pp.x, pp.z)
	view_c = view_c.clamp(Vector2.ONE * (-half_map + span * 0.5), Vector2.ONE * (half_map - span * 0.5))
	var scale := size / span
	var to_px := func(w: Vector2) -> Vector2: return origin + (w - view_c) * scale + Vector2(size, size) * 0.5
	if _map_tex:
		var ts := _map_tex.get_size()
		var src := Rect2((view_c - Vector2(span, span) * 0.5 + Vector2(half_map, half_map)) / arena.rules.map_size * ts, Vector2(span, span) / arena.rules.map_size * ts)
		draw_texture_rect_region(_map_tex, Rect2(origin, Vector2(size, size)), src)
	else:
		draw_rect(Rect2(origin, Vector2(size, size)), Color(0.2, 0.55, 0.8, 0.75))
		draw_circle(to_px.call(Vector2.ZERO), arena.rules.island_radius * scale * 0.95, Color(0.4, 0.8, 0.45, 0.9))
		for v in arena.island.village_info:
			var vp: Vector3 = v.pos
			draw_circle(to_px.call(Vector2(vp.x, vp.z)), 5.0 * k, Color(1, 0.9, 0.7, 0.9))
	var z := arena.zone
	_clip_arc(to_px.call(z.center), z.radius * scale, Color(0.75, 0.4, 1), 2.0 * k, origin, size)
	if z.phase_index >= 0:
		_clip_arc(to_px.call(z.next_center), z.next_radius * scale, Color.WHITE, 1.5 * k, origin, size)
	if is_instance_valid(arena.ship):
		var a: Vector2 = to_px.call(Vector2(arena.ship.start_point.x, arena.ship.start_point.z))
		var b: Vector2 = to_px.call(Vector2(arena.ship.end_point.x, arena.ship.end_point.z))
		var r := Rect2(origin, Vector2(size, size))
		var cut = Geometry2D.clip_polyline_with_polygon(PackedVector2Array([a, b]), PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
		for seg in cut:
			draw_polyline(seg, Color(1, 0.85, 0.3, 0.8), 1.5 * k)
		var sp := arena.ship.global_position
		var spx: Vector2 = to_px.call(Vector2(sp.x, sp.z))
		if r.has_point(spx):
			draw_circle(spx, 4.0 * k, Color(1, 0.85, 0.3))
	var pc: Vector2 = (to_px.call(Vector2(pp.x, pp.z)) as Vector2).clamp(origin, origin + Vector2(size, size))
	var yaw := arena.rig.yaw
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(-fwd.y, fwd.x)
	draw_colored_polygon(PackedVector2Array([pc + fwd * 8 * k, pc - fwd * 5 * k + right * 5 * k, pc - fwd * 5 * k - right * 5 * k]), Color(1, 0.55, 0.17))
	draw_rect(Rect2(origin, Vector2(size, size)), Color(0, 0, 0, 0.6), false, 3.0)
	draw_rect(Rect2(origin, Vector2(size, size)), Color(1, 1, 1, 0.35), false, 1.0)
	_text(origin + Vector2(size * 0.5, 14 * k), "N", int(12 * k), ACENTO, true)
	_text(origin + Vector2(0, size + 20 * k), arena.island.region_name(pp), int(15 * k))

## Círculo recortado pela moldura do minimapa.
func _clip_arc(c: Vector2, r: float, col: Color, w: float, origin: Vector2, size: float) -> void:
	var pts := PackedVector2Array()
	var rect := Rect2(origin, Vector2(size, size))
	for i in 65:
		var p := c + Vector2(cos(TAU * i / 64.0), sin(TAU * i / 64.0)) * r
		if rect.has_point(p):
			pts.append(p)
		else:
			if pts.size() > 1:
				draw_polyline(pts, col, w)
			pts = PackedVector2Array()
	if pts.size() > 1:
		draw_polyline(pts, col, w)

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

func _toggle_pause() -> void:
	Sfx.play("ui")
	if _pause_panel != null:
		_pause_panel.queue_free()
		_pause_panel = null
		return
	var pb := _panel("Menu")
	_pause_panel = pb[0]
	_button(pb[1], "Continuar", _toggle_pause)
	_button(pb[1], "Sair da partida", _go_menu)
	_pause_panel.position = get_viewport_rect().size * 0.5 - Vector2(200, 130)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _show_end(victory: bool, place: int) -> void:
	if _pause_panel:
		_pause_panel.queue_free()
		_pause_panel = null
	var pb := _panel("A COROA É SUA!" if victory else "Fim de jogo")
	_end_panel = pb[0]
	var box: VBoxContainer = pb[1]
	var p := arena.player
	var info := Label.new()
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 24)
	var mins := int(p.survived_time) / 60
	var secs := int(p.survived_time) % 60
	info.text = "Posição  #%d de %d\nAbates  %d\nDano causado  %d\nTempo vivo  %d:%02d" % [place, arena.actors.size(), p.kills, int(p.damage_dealt), mins, secs]
	box.add_child(info)
	_button(box, "Voltar ao menu", _go_menu)
	_end_panel.position = get_viewport_rect().size * 0.5 - Vector2(210, 200)
	if victory:
		Sfx.play("kill")

func _go_menu() -> void:
	Sfx.play("ui")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
