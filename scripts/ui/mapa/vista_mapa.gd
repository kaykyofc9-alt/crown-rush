class_name VistaMapa
extends Control
## Base do minimapa e do mapa grande: a mesma carta e as mesmas camadas, de baixo para cima:
## carta + zona (shader) · rota da nave · nomes · destinos · equipe · nave · jogador.
## A carta é uma textura pronta (tools/yamato/gerar_minimapa.sh); aqui ninguém renderiza o 3D.

const BRANCO := Color(1, 1, 1)
const SOMBRA := Color(0.03, 0.05, 0.1, 0.85)
## Posições alternativas de um nome quando a dele está ocupada (em larguras/alturas do texto).
const DESVIOS := [Vector2.ZERO, Vector2(0, -1.5), Vector2(0, 1.5), Vector2(0.75, 0), Vector2(-0.75, 0),
	Vector2(0.6, -1.4), Vector2(-0.6, -1.4), Vector2(0.6, 1.4), Vector2(-0.6, 1.4), Vector2(0, -2.8), Vector2(0, 2.8)]

var arena: MatchController
var carta: Cartografia
var k := 1.0                     # escala da interface (altura da tela / 720)
var letra := 13.0                # tamanho base dos nomes
var icone := 1.0                 # tamanho dos ícones
var raio_canto := 14.0
## [{nome, xz, peso (0..1), tam, alfa, desvio, larg}]
var nomes: Array[Dictionary] = []
## Preenchidos a cada desenho (os testes conferem a sobreposição).
var rect_nave := Rect2()
var rects_nomes: Array[Rect2] = []
var _fundo: Control
var _mat: ShaderMaterial
var _tex: Texture2D
var _fonte: Font
var _borda := PackedVector2Array()
var _borda_de := Rect2()
var _dt := 0.0
var _janela: Control              # recorta as camadas na moldura
var _camadas: Control
var _ci: CanvasItem = self        # onde os desenhos vão agora (camadas ou por cima da moldura)

func montar(m: MatchController) -> void:
	arena = m
	carta = Cartografia.new(m.island.limites_mapa())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fonte = Tema.fonte()
	var vistos := {}
	for v in m.island.village_info + m.island.distritos:
		var p: Vector3 = v.pos
		if vistos.has(v.name):
			continue                                 # casas iguais do mesmo bairro: um nome só
		vistos[v.name] = true
		var local: bool = float(v.radius) < 45.0     # um prédio com nome, não uma região
		nomes.append({"nome": String(v.name).to_upper(), "xz": Vector2(p.x, p.z), "raio": float(v.radius), "local": local,
			"peso": 0.0 if local else clampf(float(v.radius) / 260.0, 0.2, 1.0), "alfa": 0.0, "desvio": Vector2.ZERO, "larg": {}})
	nomes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.peso > b.peso)
	_janela = Control.new()
	_janela.clip_contents = true
	_janela.show_behind_parent = true
	_janela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camadas = Control.new()
	_camadas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camadas.draw.connect(_desenhar_camadas)
	_janela.add_child(_camadas)
	add_child(_janela)
	if DisplayServer.get_name() == "headless":
		return   # servidor e testes sem tela: nada de texturas
	_tex = m.island.minimap_texture()
	if _tex == null:
		var liso := Image.create(2, 2, false, Image.FORMAT_RGB8)
		liso.fill(Color("6fb35a"))
		_tex = ImageTexture.create_from_image(liso)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/carta.gdshader")
	_fundo = Control.new()
	_fundo.show_behind_parent = true
	_fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fundo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fundo.material = _mat
	_fundo.draw.connect(_desenhar_fundo)
	add_child(_fundo)
	move_child(_fundo, 0)

## Pede novo desenho; dt = tempo desde o último (para os nomes deslizarem).
func atualizar(dt: float) -> void:
	_dt = minf(dt, 0.1)
	_janela.position = carta.tela.position
	_janela.size = carta.tela.size
	_camadas.position = -carta.tela.position
	_camadas.queue_redraw()
	queue_redraw()
	if _fundo:
		_fundo.queue_redraw()

func moldura() -> PackedVector2Array:
	if _borda_de != carta.tela:
		_borda_de = carta.tela
		_borda.clear()
		var r := raio_canto * k
		var t := carta.tela
		for q in 4:
			var c := Vector2(t.end.x - r if q in [0, 1] else t.position.x + r, t.end.y - r if q in [1, 2] else t.position.y + r)
			for i in 6:
				_borda.append(c + Vector2.from_angle(-PI * 0.5 + (q + i / 5.0) * PI * 0.5) * r)
	return _borda

func _desenhar_fundo() -> void:
	if _tex == null:
		return
	var pts := moldura()
	var uv := PackedVector2Array()
	for p in pts:
		uv.append(carta.screen_to_map(p))
	var z := arena.zone
	var tam := carta.limites.size.x
	var zona := Vector3.ZERO
	var prox := Vector3.ZERO
	if z.phase != ZoneController.Phase.IDLE:
		var c := carta.world_to_map(Vector3(z.center.x, 0, z.center.y))
		zona = Vector3(c.x, c.y, z.radius / tam)
		if z.phase_index >= 0 and z.phase != ZoneController.Phase.DONE:
			c = carta.world_to_map(Vector3(z.next_center.x, 0, z.next_center.y))
			prox = Vector3(c.x, c.y, z.next_radius / tam)
	_mat.set_shader_parameter("zona", zona)
	_mat.set_shader_parameter("proxima", prox)
	_mat.set_shader_parameter("px", 1.0 / (carta.escala * tam))
	_mat.set_shader_parameter("grossura", 2.4 * k)
	_fundo.draw_colored_polygon(pts, BRANCO, uv, _tex)

func _desenhar_camadas() -> void:
	_ci = _camadas
	if arena == null or arena.foco == null or carta.tela.size.x <= 0.0:
		return
	var eu := arena.foco
	var t := carta.tela
	# --- áreas que nenhum nome pode cobrir
	var livres: Array[Rect2] = reservado()
	var nave := _nave_visivel()
	var p_nave := Vector2.ZERO
	var dir := Vector2.ZERO
	rect_nave = Rect2()
	if nave:
		p_nave = carta.world_to_minimap(arena.ship.global_position)
		dir = (carta.world_to_minimap(arena.ship.end_point) - carta.world_to_minimap(arena.ship.start_point)).normalized()
		rect_nave = _quadro(p_nave, 21.0 * icone * k)
		livres.append(rect_nave)
	var p_eu := _prender(carta.world_to_minimap(eu.global_position), 10.0 * icone * k)
	livres.append(_quadro(p_eu, 13.0 * icone * k))
	var destinos := []
	for d: Actor in arena.marcacoes.visiveis(arena.player):
		var m: Dictionary = arena.marcacoes.marcas[d]
		var p := carta.world_to_minimap(m.pos)
		var preso := _prender(p, 13.0 * icone * k)
		destinos.append([d, m, preso, preso.distance_squared_to(p) > 1.0])
		livres.append(_quadro(preso, 15.0 * icone * k).merge(_quadro(preso + Vector2(0, 17 * icone * k), 11.0 * icone * k)).merge(_quadro(preso - Vector2(0, 17 * icone * k), 9.0 * icone * k)))
	var equipe := []
	for a: Actor in arena.actors:
		if a != eu and a.alive and a.team == arena.player.team:
			var p := _prender(carta.world_to_minimap(a.global_position), 8.0 * icone * k)
			equipe.append([a, p])
			livres.append(_quadro(p, 9.0 * icone * k))
	# --- camadas
	_arrumar_nomes(livres)
	if nave:
		_rota(p_nave)
	for n in nomes:
		if n.alfa > 0.03 and n.rect.size.x > 0.0:
			_nome(n)
	for d in destinos:
		_destino(d[2], arena.marcacoes.cor(d[0]), d[1], d[3])
	for e in equipe:
		var c := arena.marcacoes.cor(e[0])
		_ci.draw_circle(e[1], 6.5 * icone * k, SOMBRA)
		_ci.draw_circle(e[1], 5.0 * icone * k, c)
		_texto(e[1] + Vector2(0, 3.6 * icone * k), str(arena.marcacoes.indice(e[0]) + 1), 9.0 * icone * k, BRANCO, 0.0)
	if nave and t.grow(-14.0 * icone * k).has_point(p_nave):
		_icone_nave(p_nave, dir)
	if eu.state != Actor.State.IN_SHIP:
		_icone_jogador(p_eu)

## Áreas da interface que os nomes evitam (botões do mapa grande).
func reservado() -> Array[Rect2]:
	return []

## Quais nomes entram nesta vista.
func mostra_nome(_n: Dictionary) -> bool:
	return true

func _nave_visivel() -> bool:
	# a rota só existe enquanto o transporte interessa: pousou, some
	return is_instance_valid(arena.ship) and arena.ship.running and arena.ship.progress < 1.0 \
		and arena.foco.state != Actor.State.GROUND

func _quadro(c: Vector2, r: float) -> Rect2:
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)

## Traz para dentro da moldura o que está fora da janela.
func _prender(p: Vector2, margem: float) -> Vector2:
	var r := carta.tela.grow(-margem)
	return p.clamp(r.position, r.end)

# ---------------------------------------------------------------- nomes
## Lugar de cada nome, dos maiores para os menores: o primeiro espaço livre perto da região.
## Sem espaço, o nome some aos poucos; volta quando a nave (ou o marcador) passa.
func _arrumar_nomes(livres: Array[Rect2]) -> void:
	var usados: Array[Rect2] = []
	rects_nomes.clear()
	var area := carta.tela.grow(-5.0 * k)
	for n in nomes:
		var alvo := 0.0
		n.rect = Rect2()
		var p := carta.ponto(n.xz)
		if mostra_nome(n) and area.has_point(p):
			var tam := int(letra * k * (0.78 if n.local else 0.86 + 0.34 * n.peso))
			if not n.larg.has(tam):
				if n.larg.size() > 12:
					n.larg.clear()
				n.larg[tam] = _fonte.get_string_size(n.nome, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
			n.tam = tam
			var cx := Vector2(n.larg[tam] + tam * 0.5, tam * 1.15)
			if n.local:
				p.y -= tam * 1.1          # nome do prédio em cima dele, sem tampar o telhado
			# o nome nunca sai da região dele: o desvio vale até a borda (ou uma linha de texto)
			var folga := maxf(minf(n.raio, 260.0) * carta.escala, tam * 1.9)
			var novo := Vector2.ZERO
			for d: Vector2 in DESVIOS:
				if (d * cx).length() > folga:
					continue
				var r := Rect2(p + d * cx - cx * 0.5, cx)
				if area.encloses(r) and not _bate(r, livres) and not _bate(r, usados):
					alvo = 1.0
					novo = d
					n.desvio = n.desvio.lerp(d, clampf(_dt * 9.0, 0.0, 1.0)) if n.alfa > 0.05 else d
					break
			if alvo > 0.0:
				# deslizando de um lugar para o outro: se o caminho está ocupado, vai direto
				var real := Rect2(p + n.desvio * cx - cx * 0.5, cx)
				if not area.encloses(real) or _bate(real, livres) or _bate(real, usados):
					n.desvio = novo
					real = Rect2(p + novo * cx - cx * 0.5, cx)
				n.rect = real
				usados.append(real)
			else:
				n.alfa = 0.0
		n.alfa = move_toward(n.alfa, alvo, _dt * 5.0)
		if n.alfa > 0.03 and n.rect.size.x > 0.0:
			rects_nomes.append(n.rect)

func _bate(r: Rect2, lista: Array[Rect2]) -> bool:
	for o in lista:
		if r.intersects(o):
			return true
	return false

func _nome(n: Dictionary) -> void:
	var r: Rect2 = n.rect
	var base := Vector2(r.position.x + n.tam * 0.25, r.position.y + n.tam * 0.95)
	_ci.draw_string_outline(_fonte, base + Vector2(0, k), n.nome, HORIZONTAL_ALIGNMENT_LEFT, -1, n.tam, int(maxf(n.tam * 0.36, 3.0)), Color(0.03, 0.05, 0.1, 0.8 * n.alfa))
	_ci.draw_string(_fonte, base, n.nome, HORIZONTAL_ALIGNMENT_LEFT, -1, n.tam, Color(1, 1, 1, n.alfa) if not n.local else Color(1, 0.93, 0.7, n.alfa))

func _texto(p: Vector2, t: String, tam: float, cor: Color, contorno := 0.34) -> void:
	var s := int(tam)
	var o := p - Vector2(_fonte.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x * 0.5, 0)
	if contorno > 0.0:
		_ci.draw_string_outline(_fonte, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, int(maxf(tam * contorno, 3.0)), SOMBRA)
	_ci.draw_string(_fonte, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, cor)

# ---------------------------------------------------------------- nave
## Rota: tracejada no que falta, apagada no que já passou. Recortada pela moldura e aberta
## sob a nave e os nomes.
func _rota(p_nave: Vector2) -> void:
	var a := carta.world_to_minimap(arena.ship.start_point)
	var b := carta.world_to_minimap(arena.ship.end_point)
	var furos: Array[Rect2] = [rect_nave]
	furos.append_array(rects_nomes)
	_tracejar(a, p_nave, Color(1, 1, 1, 0.3), furos)
	_tracejar(p_nave, b, Color(1, 1, 1, 0.92), furos)
	for e in [[a, 0.45], [b, 1.0]]:
		if carta.tela.grow(-6.0 * k).has_point(e[0]):
			_ci.draw_circle(e[0], 4.5 * icone * k, SOMBRA)
			_ci.draw_circle(e[0], 3.0 * icone * k, Color(1, 1, 1, e[1]))

func _tracejar(a: Vector2, b: Vector2, cor: Color, furos: Array[Rect2]) -> void:
	var tracos: Array = Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), moldura())
	var caixa := Rect2(a, Vector2.ZERO).expand(b)
	var lado := (b - a).orthogonal()
	for f in furos:
		if f.size.x <= 0.0 or not caixa.intersects(f):
			continue
		# os quatro cantos do mesmo lado da linha: não cruza
		var c := (f.get_center() - a).dot(lado)
		if absf(c) > absf(lado.x) * f.size.x * 0.5 + absf(lado.y) * f.size.y * 0.5:
			continue
		var q := PackedVector2Array([f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)])
		var resto := []
		for s in tracos:
			resto.append_array(Geometry2D.clip_polyline_with_polygon(s, q))
		tracos = resto
	var w := 2.2 * k
	for s in tracos:
		_ci.draw_dashed_line(s[0], s[-1], Color(0, 0, 0, 0.4 * cor.a), w + 2.0 * k, 8.0 * k, true, true)
		_ci.draw_dashed_line(s[0], s[-1], cor, w, 8.0 * k, true, true)

func _icone_nave(p: Vector2, dir: Vector2) -> void:
	var r := 13.0 * icone * k
	var l := dir.orthogonal()
	var f := PackedVector2Array()
	for q: Vector2 in [Vector2(1.2, 0), Vector2(0.55, 0.32), Vector2(0.2, 0.36), Vector2(-0.25, 1.05), Vector2(-0.6, 1.05), Vector2(-0.4, 0.36), Vector2(-0.8, 0.3),
			Vector2(-1.1, 0.6), Vector2(-1.1, -0.6), Vector2(-0.8, -0.3), Vector2(-0.4, -0.36), Vector2(-0.6, -1.05), Vector2(-0.25, -1.05), Vector2(0.2, -0.36), Vector2(0.55, -0.32)]:
		f.append(p + (dir * q.x + l * q.y) * r)
	_ci.draw_circle(p, r * 1.35, Color(0.05, 0.08, 0.16, 0.55), true, -1.0, true)
	_ci.draw_colored_polygon(f, Color("ffd34d"))
	f.append(f[0])
	_ci.draw_polyline(f, SOMBRA, 1.6 * k, true)

# ---------------------------------------------------------------- jogador e destino
func _icone_jogador(p: Vector2) -> void:
	var r := 9.5 * icone * k
	var f := Vector2(0, -1).rotated(carta.rot - arena.rig.yaw)
	var l := f.orthogonal()
	# cone do olhar
	_ci.draw_colored_polygon(PackedVector2Array([p, p + (f + l * 0.55) * r * 2.6, p + (f - l * 0.55) * r * 2.6]), Color(1, 1, 1, 0.22))
	var s := PackedVector2Array([p + f * r * 1.25, p - f * r * 0.85 + l * r * 0.85, p - f * r * 0.35, p - f * r * 0.85 - l * r * 0.85])
	_ci.draw_colored_polygon(s, Color("ffd34d"))
	s.append(s[0])
	_ci.draw_polyline(s, SOMBRA, 1.8 * k, true)

func _destino(p: Vector2, cor: Color, m: Dictionary, fora: bool) -> void:
	var e: float = 1.0 + 0.9 * pow(1.0 - minf(m.t / 0.3, 1.0), 2.0)      # entra encolhendo
	desenhar_marca(_ci, p, 9.0 * icone * k * e, cor)
	if fora:   # além da janela: seta na borda, para o lado certo
		var d := (carta.world_to_minimap(m.pos) - p).normalized()
		var q := p + d * 12.0 * icone * k
		_ci.draw_colored_polygon(PackedVector2Array([q + d * 5 * k, q + d.orthogonal() * 4 * k, q - d.orthogonal() * 4 * k]), cor)
	var acima := p.y + 24.0 * icone * k > carta.tela.end.y
	var txt := "%d m" % roundi(m.dist)
	var meio := _fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * icone * k)).x * 0.5 + 4.0 * k
	var x := clampf(p.x, carta.tela.position.x + meio, carta.tela.end.x - meio)
	_texto(Vector2(x, p.y + (-14.0 if acima else 21.0) * icone * k), txt, 11.0 * icone * k, BRANCO)

## Símbolo do destino: losango com coroa de três pontas (também usado no mundo pelo HUD).
static func desenhar_marca(ci: CanvasItem, p: Vector2, r: float, cor: Color) -> void:
	var los := func(e: float) -> PackedVector2Array:
		return PackedVector2Array([p + Vector2(0, -e), p + Vector2(e, 0), p + Vector2(0, e), p + Vector2(-e, 0)])
	ci.draw_colored_polygon(los.call(r * 1.42), SOMBRA)
	ci.draw_colored_polygon(los.call(r * 1.22), BRANCO)
	ci.draw_colored_polygon(los.call(r), cor)
	var c := PackedVector2Array()
	for q: Vector2 in [Vector2(-0.42, 0.26), Vector2(-0.46, -0.2), Vector2(-0.2, 0.02), Vector2(0, -0.38), Vector2(0.2, 0.02), Vector2(0.46, -0.2), Vector2(0.42, 0.26)]:
		c.append(p + q * r)
	ci.draw_colored_polygon(c, BRANCO)
