class_name Mochila
extends Control
## Mochila: abre por cima da partida (que continua rodando), à direita da tela, para o
## joystick da esquerda seguir livre. Arrastar de uma casa para outra troca; soltar fora
## do painel descarta; tocar mostra os detalhes. Tudo num _draw só, e só enquanto aberta.
## Celular: botão ao lado da barra de itens. PC: Tab ou I.

const RARIDADE := [Color(0.62, 0.65, 0.7), Color(0.36, 0.78, 0.3), Color(0.22, 0.58, 1.0), Color(0.68, 0.32, 1.0), Color(1.0, 0.68, 0.15)]
const NOME_RARIDADE := ["Comum", "Incomum", "Raro", "Épico", "Lendário"]
const TIPO_ARMA := ["Fuzil", "Submetralhadora", "Escopeta", "Sniper", "Pistola", "Corpo a corpo"]
const LARG := 880.0
const ALT := 590.0
const PEGAR := 12.0          # quanto o dedo anda até virar arrasto (px em 720p)

var arena: MatchController
var aberta := false
var _t := 0.0                # 0 fechada, 1 aberta (animação)
var _k := 1.0
var _sel := ""               # item escolhido: "casa:N" ou "mun:N"
var _dedo := -99             # dedo que está mexendo no painel (-1 = mouse)
var _ini := Vector2.ZERO
var _pos := Vector2.ZERO
var _vel := 0.0
var _origem := ""
var _arrastando := false
var _voltas: Array = []      # animações: {de, para, t, que}
var _pulso := {}             # casa -> tempo do brilho depois da troca
var _tempo := 0.0

func setup(m: MatchController) -> void:
	arena = m
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)

func pode_abrir() -> bool:
	return arena.player != null and arena.player.pode_mexer_mochila() and not arena.finished \
		and not arena.autopilot and not get_tree().paused

func alternar() -> void:
	if aberta:
		fechar()
	else:
		abrir()

func abrir() -> void:
	if aberta or not pode_abrir():
		return
	aberta = true
	visible = true
	set_process(true)
	_sel = "casa:%d" % arena.player.inventory.current if arena.player.inventory.current >= 0 else ""
	_soltar_dedo()
	_voltas.clear()
	_pulso.clear()
	Sfx.play("ui", -4.0)
	if not Settings.is_touch():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if arena.touch:
		arena.touch.abrir_mochila(true)

func fechar() -> void:
	if not aberta:
		return
	aberta = false
	_soltar_dedo()
	Sfx.play("ui", -6.0)
	if arena.touch:
		arena.touch.abrir_mochila(false)
	if not Settings.is_touch() and not get_tree().paused and not arena.finished:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _soltar_dedo() -> void:
	_dedo = -99
	_arrastando = false
	_origem = ""

func _process(delta: float) -> void:
	_tempo += delta
	if aberta and not pode_abrir():
		fechar()   # morreu, entrou no carro, acabou a partida, pausou
	_t = move_toward(_t, 1.0 if aberta else 0.0, delta / 0.16)
	_vel = lerpf(_vel, 0.0, clampf(delta * 10.0, 0.0, 1.0))
	for i in range(_voltas.size() - 1, -1, -1):
		_voltas[i].t += delta / 0.17
		if _voltas[i].t >= 1.0:
			_voltas.remove_at(i)
	for c in _pulso.keys():
		_pulso[c] -= delta * 2.2
		if _pulso[c] <= 0.0:
			_pulso.erase(c)
	if _t <= 0.0 and not aberta:
		visible = false
		set_process(false)
	queue_redraw()

# ------------------------------------------------------------------ medidas
func _painel() -> Rect2:
	var s := get_viewport_rect().size
	_k = minf(s.y / 720.0, s.x / 1180.0)
	var tam := Vector2(LARG, ALT) * _k
	var e := 1.0 - pow(1.0 - _t, 3.0)
	return Rect2(Vector2(s.x - tam.x - 28.0 * _k + (1.0 - e) * 90.0 * _k, (s.y - tam.y) * 0.5), tam)

func rect_casa(i: int) -> Rect2:
	var p := _painel()
	var m := 26.0 * _k
	var gap := 10.0 * _k
	var w := (p.size.x - m * 2 - gap * 4) / 5.0
	return Rect2(p.position + Vector2(m + i * (w + gap), 112 * _k), Vector2(w, 178 * _k))

func rect_mun(i: int) -> Rect2:
	var p := _painel()
	var m := 26.0 * _k
	var gap := 10.0 * _k
	var w := (p.size.x - m * 2 - gap * 3) / 4.0
	return Rect2(p.position + Vector2(m + i * (w + gap), 332 * _k), Vector2(w, 66 * _k))

func _rect_detalhe() -> Rect2:
	var p := _painel()
	return Rect2(p.position + Vector2(26, 418) * _k, Vector2(p.size.x - 52 * _k, 146 * _k))

func rect_fechar() -> Rect2:
	var p := _painel()
	return Rect2(Vector2(p.end.x - 70 * _k, p.position.y + 16 * _k), Vector2(52, 52) * _k)

func rect_botao(i: int) -> Rect2:   # 0 = usar/equipar, 1 = descartar
	var d := _rect_detalhe()
	return Rect2(d.end - Vector2(196 * _k, (130 - i * 62) * _k), Vector2(180, 54) * _k)

func _area_descarte() -> Rect2:
	var s := get_viewport_rect().size
	var p := _painel()
	var m := 22.0 * _k
	return Rect2(m, p.position.y, p.position.x - m * 2, p.size.y)

func _em(p: Vector2) -> String:
	for i in 5:
		if rect_casa(i).grow(4 * _k).has_point(p):
			return "casa:%d" % i
	for i in 4:
		if rect_mun(i).grow(4 * _k).has_point(p):
			return "mun:%d" % (i + 1)
	return ""

func _tem(que: String) -> bool:
	if que == "":
		return false
	var inv := arena.player.inventory
	var n := int(que.get_slice(":", 1))
	return inv.conteudo(n) != "" if que.begins_with("casa") else int(inv.ammo.get(n, 0)) > 0

# ------------------------------------------------------------------ toque e mouse
## Vem antes dos controles da partida (nó mais novo recebe primeiro): o que é da mochila
## para aqui; o resto (joystick) segue.
func _input(event: InputEvent) -> void:
	if arena == null or get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var tecla: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if tecla == KEY_TAB or tecla == KEY_I:
			alternar()
			get_viewport().set_input_as_handled()
		elif tecla == KEY_ESCAPE and aberta:
			fechar()
			get_viewport().set_input_as_handled()
		return
	if not aberta:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _apertou(event.position, event.index):
				get_viewport().set_input_as_handled()
		elif event.index == _dedo:
			_soltou(event.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _dedo:
			_moveu(event.position)
			get_viewport().set_input_as_handled()
	elif Settings.is_touch():
		return   # no celular o mouse é imitação do toque
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_apertou(event.position, -1)
			elif _dedo == -1:
				_soltou(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			descartar(_em(event.position))   # atalho do PC
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_moveu(event.position)
		get_viewport().set_input_as_handled()

func _apertou(p: Vector2, dedo: int) -> bool:
	if not _painel().has_point(p):
		var s := get_viewport_rect().size
		if dedo >= 0 and p.x < s.x * 0.42 and p.y > s.y * 0.45:
			return false   # joystick e botão de correr
		if _dedo == -99:
			fechar()
		return true
	if _dedo != -99:
		return true
	if rect_fechar().grow(8 * _k).has_point(p):
		fechar()
		return true
	if _tem(_sel):
		if rect_botao(0).has_point(p) and _acao(_sel) != "":
			_usar(_sel)
			return true
		if rect_botao(1).has_point(p):
			descartar(_sel)
			return true
	_dedo = dedo
	_ini = p
	_pos = p
	_origem = _em(p)
	if _origem != "":
		_sel = _origem
		Sfx.play("ui", -12.0)
	return true

func _moveu(p: Vector2) -> void:
	if _dedo == -99:
		_pos = p
		return
	_vel = clampf(_vel + (p.x - _pos.x) * 0.03, -1.0, 1.0)
	_pos = p
	if not _arrastando and _tem(_origem) and p.distance_to(_ini) > PEGAR * _k:
		_arrastando = true
		Settings.vibrar(12)

func _soltou(p: Vector2) -> void:
	var de := _origem
	var arrastou := _arrastando
	_soltar_dedo()
	if not arrastou or not _tem(de):
		return
	if not _painel().has_point(p):
		descartar(de)
		return
	var alvo := _em(p)
	if de.begins_with("casa") and alvo.begins_with("casa") and alvo != de:
		var a := int(de.get_slice(":", 1))
		var b := int(alvo.get_slice(":", 1))
		if trocar(a, b):
			return
		Sfx.play("ui", -4.0)
	# não vale ali: o item volta para a casa
	_voltas.append({"de": p, "para": _centro(de), "t": 0.0, "que": de})

func _centro(que: String) -> Vector2:
	var n := int(que.get_slice(":", 1))
	return rect_casa(n).get_center() if que.begins_with("casa") else rect_mun(n - 1).get_center()

func trocar(a: int, b: int) -> bool:
	if not arena.player.trocar_casas(a, b):
		return false
	_sel = "casa:%d" % b
	_pulso[a] = 1.0
	_pulso[b] = 1.0
	if arena.player.inventory.conteudo(a) != "":
		_voltas.append({"de": rect_casa(b).get_center(), "para": rect_casa(a).get_center(), "t": 0.0, "que": "casa:%d" % a})
	Sfx.play("ui", -3.0)
	Settings.vibrar(18)
	return true

func descartar(que: String) -> bool:
	if not _tem(que):
		return false
	var n := int(que.get_slice(":", 1))
	var ok := arena.player.descartar_casa(n) if que.begins_with("casa") else arena.player.descartar_municao(n)
	if ok:
		if _sel == que:
			_sel = ""
		Settings.vibrar(25)
	return ok

## Texto do botão principal (vazio = não há o que fazer com o item).
func _acao(que: String) -> String:
	if not que.begins_with("casa"):
		return ""
	var c := int(que.get_slice(":", 1))
	match arena.player.inventory.conteudo(c):
		"kit", "energetico":
			return "USAR"
		"":
			return ""
	return "NA MÃO" if arena.player.inventory.current == c else "EQUIPAR"

func _usar(que: String) -> void:
	var c := int(que.get_slice(":", 1))
	if arena.player.inventory.current != c or c >= Inventory.KIT:
		arena.player.input.switch_to = c
		Sfx.play("ui", -4.0)
	if c >= Inventory.KIT:
		fechar()

# ------------------------------------------------------------------ desenho
static var _imagens := {}
static func imagem_arma(id: String) -> Texture2D:
	if not _imagens.has(id):
		var f := "res://assets/ui/armas/%s.png" % id
		_imagens[id] = load(f) if ResourceLoader.exists(f) else null
	return _imagens[id]

var _caixas := {}
func _caixa(r: Rect2, cor: Color, raio: float, borda := Color.TRANSPARENT, esp := 0.0) -> void:
	# StyleBox guardado por uso: nada é criado a cada quadro
	var ch := int(raio) * 100 + int(esp * 10)
	if not _caixas.has(ch):
		var n := StyleBoxFlat.new()
		n.set_corner_radius_all(int(raio))
		n.set_border_width_all(int(ceilf(esp)))
		n.corner_detail = 5
		_caixas[ch] = n
	var sb: StyleBoxFlat = _caixas[ch]
	sb.bg_color = cor
	sb.border_color = borda
	draw_style_box(sb, r)

func _txt(p: Vector2, t: String, tam: float, cor := Color.WHITE, alinha := 0, larg := -1.0, titulo := false) -> void:
	var f := Tema.fonte() if titulo else Tema.fonte_texto()
	var fs := int(tam * _k)
	if larg > 0.0:
		while fs > 9 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > larg:
			fs -= 1
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var o := p - Vector2(w * [0.0, 0.5, 1.0][alinha], 0)
	draw_string(f, o + Vector2(1.5, 1.5) * _k, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.55 * cor.a))
	draw_string(f, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, cor)

func _degrade(r: Rect2, cima: Color, baixo: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([cima, cima, baixo, baixo]))

## {cor, nome, linha, qtd} de uma casa.
func _info(c: int) -> Dictionary:
	var p := arena.player
	var inv := p.inventory
	match inv.conteudo(c):
		"arma":
			var w: WeaponInstance = inv.slots[c]
			return {"cor": RARIDADE[clampi(w.data.rarity, 0, 4)], "nome": w.data.display_name, "linha": NOME_RARIDADE[clampi(w.data.rarity, 0, 4)] + " · " + TIPO_ARMA[w.data.kind],
				"qtd": "%d / %d" % [w.mag, int(inv.ammo.get(w.data.ammo_type, 0))]}
		"granada":
			return {"cor": Color(0.55, 0.75, 0.25), "nome": "Granada", "linha": "Explosiva", "qtd": "×%d" % inv.granadas}
		"drone":
			var rest := p.drone.recarga_restante() if p.drone else 0.0
			return {"cor": Color(1.0, 0.7, 0.15), "nome": "Drone", "linha": "Equipamento", "qtd": "%ds" % ceili(rest) if rest > 0.0 else "Pronto"}
		"kit":
			return {"cor": Color(0.3, 0.78, 0.35), "nome": "Curas", "linha": "%d kit · %d bandagem" % [inv.medkits, inv.bandages], "qtd": "×%d" % (inv.medkits + inv.bandages)}
		"energetico":
			return {"cor": Color(0.25, 0.6, 1.0), "nome": "Escudo", "linha": "Cápsula de energia", "qtd": "×%d" % inv.shield_potions}
	return {"cor": Color(0.4, 0.42, 0.55), "nome": "", "linha": "", "qtd": ""}

func _desenhar_item(que: String, r: Rect2, alfa := 1.0) -> void:
	var inv := arena.player.inventory
	var n := int(que.get_slice(":", 1))
	if que.begins_with("mun"):
		_balas(r.get_center(), r.size.y * 0.3, LootPickup.AMMO_COLORS.get(n, Color.WHITE), n, alfa)
		return
	match inv.conteudo(n):
		"arma":
			var d := (inv.slots[n] as WeaponInstance).data
			var tex := imagem_arma(d.id)
			if tex:
				var esc := minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())
				var tam := tex.get_size() * esc
				draw_texture_rect(tex, Rect2(r.get_center() - tam * 0.5 + Vector2(3, 5) * _k, tam), false, Color(0, 0, 0, 0.4 * alfa))
				draw_texture_rect(tex, Rect2(r.get_center() - tam * 0.5, tam), false, Color(1, 1, 1, alfa))
			else:
				Icones.arma(self, d.kind, r, Color(1, 1, 1, alfa))
		"":
			pass
		var q:
			Icones.desenhar(self, {"granada": "granada", "drone": "drone", "kit": "kit", "energetico": "pocao"}[q],
				r.get_center(), minf(r.size.x, r.size.y) * 0.36, Color(1, 1, 1, alfa))

## Três munições em pé (cartucho mais gordo para a escopeta, mais comprida para a pesada).
func _balas(c: Vector2, h: float, cor: Color, tipo: int, alfa: float) -> void:
	var larg: float = h * [0.0, 0.42, 0.42, 0.62, 0.44][tipo]
	var alto: float = h * [0.0, 1.5, 1.8, 1.6, 2.2][tipo]
	for i in 3:
		var x: float = c.x + (i - 1) * larg * 1.35 - larg * 0.5
		var y: float = c.y + alto * 0.5
		var corpo := Rect2(x, y - alto * 0.62, larg, alto * 0.62)
		_degrade(corpo, Color(cor.lightened(0.25), alfa), Color(cor.darkened(0.2), alfa))
		draw_rect(Rect2(x + larg * 0.16, corpo.position.y, larg * 0.18, corpo.size.y), Color(1, 1, 1, 0.4 * alfa))
		draw_rect(Rect2(x - larg * 0.06, y - alto * 0.09, larg * 1.12, alto * 0.09), Color(0.75, 0.6, 0.3, alfa))
		if tipo == 3:
			draw_rect(Rect2(x, y - alto * 0.72, larg, alto * 0.1), Color(cor.darkened(0.35), alfa))
		else:
			var topo: float = y - alto * 0.62
			draw_colored_polygon(PackedVector2Array([Vector2(x + larg * 0.08, topo), Vector2(x + larg * 0.14, topo - alto * 0.2),
				Vector2(x + larg * 0.5, topo - alto * 0.38), Vector2(x + larg * 0.86, topo - alto * 0.2), Vector2(x + larg * 0.92, topo)]), Color(0.85, 0.52, 0.3, alfa))

func _draw() -> void:
	if _t <= 0.0 or arena == null or arena.player == null:
		return
	var s := get_viewport_rect().size
	var p := _painel()
	var inv := arena.player.inventory
	var e := 1.0 - pow(1.0 - _t, 3.0)
	modulate.a = e
	# véu: escurece mais do lado do painel, deixa ver o jogo à esquerda
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]),
		PackedColorArray([Color(0.02, 0.01, 0.06, 0.12), Color(0.02, 0.01, 0.06, 0.62), Color(0.02, 0.01, 0.06, 0.62), Color(0.02, 0.01, 0.06, 0.12)]))
	if _arrastando:
		_desenhar_descarte()
	# painel
	_caixa(p.grow(5 * _k), Color(Tema.ROXO, 0.12), 24 * _k)
	_caixa(p, Color(0.055, 0.05, 0.13, 0.95), 20 * _k, Color(Tema.ROXO, 0.75), 2 * _k)
	var topo := p.position + Vector2(p.size.x * 0.5, 3 * _k)
	for l in [-1.0, 1.0]:
		var bx := Vector2(l * p.size.x * 0.48, 0)
		draw_polygon(PackedVector2Array([topo, topo + bx, topo + bx + Vector2(0, 70 * _k), topo + Vector2(0, 70 * _k)]),
			PackedColorArray([Color(Tema.ROXO, 0.34), Color(Tema.ROXO, 0.0), Color(Tema.ROXO, 0.0), Color(Tema.ROXO, 0.0)]))
	Icones.desenhar(self, "mochila", p.position + Vector2(52, 44) * _k, 20 * _k, Tema.AMARELO)
	_txt(p.position + Vector2(84, 56) * _k, "MOCHILA", 32, Color.WHITE, 0, -1, true)
	_txt(Vector2(p.end.x - 92 * _k, p.position.y + 50 * _k), "Arraste para trocar  ·  Solte fora para descartar", 16, Tema.TEXTO_2, 2, 420 * _k)
	var f := rect_fechar()
	_caixa(f, Color(0.95, 0.2, 0.3, 0.9), 14 * _k)
	var x := 10 * _k
	draw_line(f.get_center() - Vector2(x, x), f.get_center() + Vector2(x, x), Color.WHITE, 4 * _k, true)
	draw_line(f.get_center() - Vector2(x, -x), f.get_center() + Vector2(x, -x), Color.WHITE, 4 * _k, true)
	_titulo(Vector2(p.position.x + 26 * _k, p.position.y + 100 * _k), "EQUIPADOS", p.size.x - 52 * _k)
	_titulo(Vector2(p.position.x + 26 * _k, p.position.y + 320 * _k), "MUNIÇÃO", p.size.x - 52 * _k)
	var sob := _em(_pos) if (_arrastando or not Settings.is_touch()) else ""
	for i in 5:
		_desenhar_casa(i, sob)
	for i in 4:
		_desenhar_mun(i, sob)
	_desenhar_detalhe()
	# itens voltando ou trocando de lugar
	for v in _voltas:
		var q: float = 1.0 - pow(1.0 - float(v.t), 3.0)
		_desenhar_item(v.que, Rect2((v.de as Vector2).lerp(v.para, q) - Vector2(66, 40) * _k, Vector2(132, 80) * _k))
	if _arrastando:
		draw_set_transform(_pos, _vel * 0.35, Vector2.ONE * 1.12)
		_desenhar_item(_origem, Rect2(-Vector2(74, 46) * _k, Vector2(148, 92) * _k))
		draw_set_transform(Vector2.ZERO)

func _titulo(p: Vector2, t: String, larg: float) -> void:
	_txt(p, t, 16, Tema.AMARELO, 0, -1, true)
	var w := Tema.fonte().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * _k)).x + 14 * _k
	draw_line(p + Vector2(w, -5 * _k), p + Vector2(larg, -5 * _k), Color(Tema.ROXO, 0.45), 2 * _k)

func _desenhar_casa(i: int, sob: String) -> void:
	var inv := arena.player.inventory
	var que := "casa:%d" % i
	var r := rect_casa(i)
	var inf := _info(i)
	var cor: Color = inf.cor
	var tem := inv.conteudo(i) != ""
	var na_mao := inv.current == i and tem
	var saindo := _arrastando and _origem == que
	var pul: float = _pulso.get(i, 0.0)
	if pul > 0.0:
		r = r.grow(5 * _k * sin(pul * PI))
	var esp := 1.0 * _k
	var borda := Color(cor, 0.55 if tem else 0.3)
	if _sel == que:
		borda = Color.WHITE
		esp = 2 * _k
	if na_mao:
		borda = Tema.AMARELO
		esp = 3 * _k
	if _arrastando and _origem.begins_with("casa") and not saindo:
		var vale := inv.pode_trocar_casas(int(_origem.get_slice(":", 1)), i)
		var alvo := sob == que
		borda = Color(0.35, 1.0, 0.5, 1.0 if alvo else 0.45 + 0.3 * sin(_tempo * 7.0)) if vale else Color(1, 0.3, 0.3, 0.9 if alvo else 0.25)
		esp = (4.0 if alvo else 2.0) * _k
	_caixa(r, Color(0.1, 0.095, 0.2, 0.95), 12 * _k)
	var alfa := 0.35 if saindo else 1.0
	if tem:
		_degrade(Rect2(r.position + Vector2(4, 6) * _k, r.size - Vector2(8, 58) * _k), Color(cor, 0.1 * alfa), Color(cor, 0.55 * alfa))
		var trocando := false
		for v in _voltas:
			trocando = trocando or v.que == que
		if not saindo and not trocando:
			_desenhar_item(que, Rect2(r.position + Vector2(8, 26) * _k, Vector2(r.size.x - 16 * _k, 92 * _k)))
		draw_rect(Rect2(r.position + Vector2(4 * _k, r.size.y - 53 * _k), Vector2(r.size.x - 8 * _k, 4 * _k)), Color(cor, alfa))
		_txt(Vector2(r.get_center().x, r.end.y - 28 * _k), inf.nome, 18, Color(1, 1, 1, alfa), 1, r.size.x - 14 * _k, true)
		_txt(Vector2(r.get_center().x, r.end.y - 9 * _k), inf.qtd, 15, Color(Tema.TEXTO_2, alfa), 1, r.size.x - 14 * _k)
	else:
		if i >= Inventory.KIT:
			Icones.desenhar(self, "kit" if i == Inventory.KIT else "pocao", r.get_center() - Vector2(0, 14) * _k, 22 * _k, Color(1, 1, 1, 0.18))
		else:
			var c := r.get_center() - Vector2(0, 14) * _k
			draw_line(c - Vector2(11, 0) * _k, c + Vector2(11, 0) * _k, Color(1, 1, 1, 0.2), 3 * _k)
			draw_line(c - Vector2(0, 11) * _k, c + Vector2(0, 11) * _k, Color(1, 1, 1, 0.2), 3 * _k)
		_txt(Vector2(r.get_center().x, r.end.y - 18 * _k), "Vazio", 15, Color(1, 1, 1, 0.35), 1)
	# número da casa
	var nr := Rect2(r.position + Vector2(7, 7) * _k, Vector2(24, 22) * _k)
	_caixa(nr, Color(0, 0, 0, 0.55), 6 * _k)
	_txt(Vector2(nr.get_center().x, nr.end.y - 5 * _k), str(i + 1), 14, Color(1, 1, 1, 0.85), 1)
	if na_mao:
		var et := Rect2(Vector2(r.end.x - 72 * _k, r.position.y + 7 * _k), Vector2(65, 22) * _k)
		_caixa(et, Tema.AMARELO, 6 * _k)
		draw_string(Tema.fonte_texto(), et.position + Vector2(7, 16) * _k, "NA MÃO", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * _k), Color(0.12, 0.08, 0.0))
	_caixa(r, Color.TRANSPARENT, 12 * _k, borda, esp)
	if pul > 0.0:
		_caixa(r, Color(1, 1, 1, 0.35 * pul), 12 * _k)

func _desenhar_mun(i: int, sob: String) -> void:
	var r := rect_mun(i)
	var tipo := i + 1
	var que := "mun:%d" % tipo
	var n := int(arena.player.inventory.ammo.get(tipo, 0))
	var cor: Color = LootPickup.AMMO_COLORS[tipo]
	var alfa := 0.35 if n <= 0 or (_arrastando and _origem == que) else 1.0
	_caixa(r, Color(0.1, 0.095, 0.2, 0.95), 10 * _k)
	_degrade(Rect2(r.position + Vector2(4, 4) * _k, Vector2(58, r.size.y / _k - 8) * _k), Color(cor, 0.08 * alfa), Color(cor, 0.35 * alfa))
	_balas(r.position + Vector2(33 * _k, r.size.y * 0.5), 20 * _k, cor, tipo, alfa)
	_txt(r.position + Vector2(74, 27) * _k, LootPickup.AMMO_NAMES[tipo], 14, Color(Tema.TEXTO_2, maxf(alfa, 0.5)), 0, r.size.x - 82 * _k)
	_txt(r.position + Vector2(74, 53) * _k, str(n), 23, Color(1, 1, 1, maxf(alfa, 0.45)), 0, -1, true)
	_caixa(r, Color.TRANSPARENT, 10 * _k, Color.WHITE if _sel == que else Color(cor, 0.8 if sob == que and n > 0 else 0.35), (2 if _sel == que else 1) * _k)

func _desenhar_detalhe() -> void:
	var r := _rect_detalhe()
	_caixa(r, Color(0.085, 0.08, 0.175, 0.95), 14 * _k)
	if not _tem(_sel):
		_txt(r.get_center() + Vector2(0, 6) * _k, "Toque em um item para ver os detalhes", 17, Color(1, 1, 1, 0.4), 1)
		return
	var n := int(_sel.get_slice(":", 1))
	var inv := arena.player.inventory
	var o := r.position + Vector2(22, 0) * _k
	if _sel.begins_with("mun"):
		_txt(o + Vector2(0, 42) * _k, LootPickup.AMMO_NAMES[n], 25, LootPickup.AMMO_COLORS[n], 0, -1, true)
		_txt(o + Vector2(0, 74) * _k, "%d na reserva" % int(inv.ammo.get(n, 0)), 17, Tema.TEXTO_2)
		var usa: PackedStringArray = []
		for w in inv.slots:
			if w != null and w.data.ammo_type == n:
				usa.append(w.data.display_name)
		_txt(o + Vector2(0, 104) * _k, "Usada por: " + ", ".join(usa) if usa.size() > 0 else "Nenhuma arma sua usa esta munição", 16, Color(1, 1, 1, 0.6))
	else:
		var inf := _info(n)
		_txt(o + Vector2(0, 40) * _k, inf.nome, 26, Color.WHITE, 0, -1, true)
		_txt(o + Vector2(0, 66) * _k, inf.linha, 16, inf.cor)
		match inv.conteudo(n):
			"arma":
				var d := (inv.slots[n] as WeaponInstance).data
				var barras := [["DANO", d.damage * d.pellets / 110.0, str(roundi(d.damage * d.pellets))], ["CADÊNCIA", d.fire_rate / 12.0, "%.1f/s" % d.fire_rate],
					["ALCANCE", d.effective_range / 200.0, "%d m" % roundi(d.effective_range)], ["PENTE", d.magazine / 40.0, str(d.magazine)]]
				for i in 4:
					var b := o + Vector2(i % 2 * 292, 92 + i / 2 * 30) * _k
					_txt(b, barras[i][0], 13, Color(1, 1, 1, 0.6))
					var br := Rect2(b + Vector2(76, -9) * _k, Vector2(130, 8) * _k)
					draw_rect(br, Color(1, 1, 1, 0.12))
					draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(barras[i][1], 0.04, 1.0), br.size.y)), inf.cor)
					_txt(b + Vector2(214, 0) * _k, barras[i][2], 14)
			"granada":
				_txt(o + Vector2(0, 100) * _k, "Segure para mirar e solte para lançar. Quica e explode.", 16, Color(1, 1, 1, 0.6), 0, 560 * _k)
			"drone":
				_txt(o + Vector2(0, 100) * _k, "Leva você para o alto e plana na direção que você olhar.", 16, Color(1, 1, 1, 0.6), 0, 560 * _k)
			"kit":
				_txt(o + Vector2(0, 100) * _k, "Usa primeiro o que a sua vida precisar.", 16, Color(1, 1, 1, 0.6), 0, 560 * _k)
			"energetico":
				_txt(o + Vector2(0, 100) * _k, "Recupera o escudo. Você anda mais devagar enquanto usa.", 16, Color(1, 1, 1, 0.6), 0, 560 * _k)
	var ac := _acao(_sel)
	if ac != "":
		var b := rect_botao(0)
		var ativo := ac != "NA MÃO"
		_caixa(b, Tema.AMARELO if ativo else Color(1, 1, 1, 0.12), 12 * _k)
		var fs := int(20 * _k)
		var w := Tema.fonte().get_string_size(ac, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(Tema.fonte(), b.get_center() + Vector2(-w * 0.5, 7 * _k), ac, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.13, 0.08, 0.0) if ativo else Color(1, 1, 1, 0.5))
	var bd := rect_botao(1)
	_caixa(bd, Color(0.95, 0.2, 0.3, 0.22), 12 * _k, Color(1.0, 0.35, 0.42), 2 * _k)
	_txt(bd.get_center() + Vector2(0, 7) * _k, "DESCARTAR", 19, Color(1, 0.75, 0.78), 1, -1, true)

func _desenhar_descarte() -> void:
	var r := _area_descarte()
	if r.size.x < 60 * _k:
		return
	var fora := not _painel().has_point(_pos)
	var a := 1.0 if fora else 0.6
	_caixa(r, Color(0.95, 0.15, 0.25, 0.3 if fora else 0.12), 20 * _k, Color(1, 0.4, 0.45, a), (4 if fora else 2) * _k)
	var c := r.get_center() + Vector2(0, -26 + (sin(_tempo * 8.0) * 5.0 if fora else 0.0)) * _k
	# lixeira
	var cor := Color(1, 1, 1, a)
	draw_polyline(PackedVector2Array([c + Vector2(-22, -14) * _k, c + Vector2(-17, 30) * _k, c + Vector2(17, 30) * _k, c + Vector2(22, -14) * _k]), cor, 4 * _k, true)
	draw_line(c + Vector2(-28, -18) * _k, c + Vector2(28, -18) * _k, cor, 4 * _k, true)
	draw_polyline(PackedVector2Array([c + Vector2(-9, -19) * _k, c + Vector2(-9, -27) * _k, c + Vector2(9, -27) * _k, c + Vector2(9, -19) * _k]), cor, 4 * _k, true)
	for i in [-1, 0, 1]:
		draw_line(c + Vector2(i * 8, -5) * _k, c + Vector2(i * 7, 22) * _k, cor, 3 * _k, true)
	_txt(r.get_center() + Vector2(0, 50) * _k, "DESCARTAR" if fora else "SOLTE AQUI", 22, cor, 1, r.size.x - 12 * _k, true)
	_txt(r.get_center() + Vector2(0, 76) * _k, "solte para jogar fora" if fora else "para descartar", 15, Color(cor, 0.8 * a), 1, r.size.x - 12 * _k)
