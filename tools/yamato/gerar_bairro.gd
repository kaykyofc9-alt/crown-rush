extends RefCounted
## Bairro Hanami: bairro urbano no platô entre o Castelo Himeji e o lago.
## Chamado por gerar_construcoes.gd (usa os mesmos ladrilhos, colisões, loot e enfeites).
## Ruas curvas (spline), cruzamentos com disco de asfalto, calçadas com meio-fio, faixas de
## pedestres, linhas, bueiros e remendos; lotes com casas e comércio virados para a rua;
## postes de luz e de energia com fiação, semáforos (um material só, ciclo no shader),
## praça, mirante do lago e calçadão.
const L := preload("res://scripts/yamato/yamato_layout.gd")
const MK := preload("res://scripts/yamato/kit/materiais_kit.gd")

const Y := L.BAIRRO_Y
const ASF := 0.05       # topo do asfalto das ruas (acima do chão plano)
const DISCO := 0.07     # disco do cruzamento (cobre as emendas das ruas)
const MARCA := 0.078    # linhas pintadas
const FAIXA := 0.092    # faixas de pedestres
const CALC := 0.2       # topo da calçada
const COR_ASF := Color("4b4e55")
const COR_CALC := Color("c4c0b6")
const COR_GUIA := Color("dedad0")
const COR_TINTA := Color("ecebe4")
const COR_AMARELA := Color("e8c04a")

const BK := preload("res://scripts/yamato/kit/bairro_kit.gd")
var g   # gerar_construcoes.gd
var rng := RandomNumberGenerator.new()
var ruas: Array = []       # {nome, pts: PackedVector2Array, meia: float, calc: float, rank: int, grupos: Array}
var cruz: Array = []       # {p: Vector2, r: float, ruas: [i, j], braços: [[rua, dir: Vector2]], fase: float}
var lotes: Array = []      # [centro: Vector2, eixo_x: Vector2, eixo_z: Vector2, meia: Vector2]
var reservas: Array = []   # Rect2 livres de casas (praça, mirante)
var stats := {}
var entradas: Array = []   # [porta: Vector2, frente: Vector2] (caminho que precisa ficar livre)

func gerar(gc) -> void:
	g = gc
	rng.seed = 2024
	_tracar_ruas()
	_achar_cruzamentos()
	_aparar_pontas()
	reservas.append(Rect2(-6.0, -139.0, 62.0, 55.0))    # Praça Hanami
	reservas.append(Rect2(110.0, -46.0, 32.0, 22.0))     # mirante do lago
	for i in ruas.size():
		_asfalto(i)
		_calcadas(i)
		_pinturas(i)
	for c in cruz:
		_disco(c)
		_faixas_pedestre(c)
		_esquinas(c)
	_praca(Vector2(25.0, -111.0))
	_mirante(Vector2(126.0, -34.0))
	_destaques()
	_lotes()
	_segunda_fileira()
	_postes()
	_semaforos()
	_calcadao()
	_detalhes_rua()
	_verde_nos_vazios()
	_espacar_loot(5.5)
	for k in stats:
		g.stats["bairro " + k] = stats[k]

# ================================================================ traçado
func _tracar_ruas() -> void:
	# [nome, pontos de controle (m), largura do asfalto, largura da calçada, importância]
	var defs := [
		["Avenida Hanami", [Vector2(-150, -89), Vector2(-115, -87), Vector2(-70, -78), Vector2(-20, -72),
			Vector2(35, -76), Vector2(90, -88), Vector2(140, -96), Vector2(190, -95), Vector2(235, -89), Vector2(270, -91)], 12.0, 3.2, 0],
		["Rua do Castelo", [Vector2(184.5, -249), Vector2(182, -232), Vector2(176, -200), Vector2(173, -165),
			Vector2(168, -130), Vector2(160, -96), Vector2(150, -68), Vector2(140, -50), Vector2(131, -43)], 9.0, 2.6, 1],
		["Rua Sakura", [Vector2(-106, -152), Vector2(-99, -126), Vector2(-89, -100), Vector2(-80, -79),
			Vector2(-72, -58), Vector2(-66, -42), Vector2(-63, -36)], 8.0, 2.4, 2],
		["Rua da Lua", [Vector2(-103, -128), Vector2(-60, -141), Vector2(0, -146), Vector2(60, -143),
			Vector2(120, -137), Vector2(172, -133)], 8.0, 2.4, 3],
		["Rua do Lago", [Vector2(-76, -52), Vector2(-30, -43), Vector2(30, -40), Vector2(90, -45), Vector2(152, -63)], 8.0, 2.4, 4],
	]
	for d in defs:
		var pts := _spline(PackedVector2Array(d[1]), 2.0)
		var r := {"nome": d[0], "pts": pts, "meia": d[2] * 0.5, "calc": d[3], "rank": d[4], "grupos": []}
		# grupos de 8 segmentos com caixa envolvente (consultas de distância rápidas)
		var i := 0
		while i < pts.size() - 1:
			var j := mini(i + 8, pts.size() - 1)
			var bb := Rect2(pts[i], Vector2.ZERO)
			for k in range(i, j + 1):
				bb = bb.expand(pts[k])
			r.grupos.append([i, j, bb])
			i = j
		ruas.append(r)

## Catmull-Rom centrípeta simplificada, amostrada a cada "passo" metros.
func _spline(ctrl: PackedVector2Array, passo: float) -> PackedVector2Array:
	var denso := PackedVector2Array()
	for i in ctrl.size() - 1:
		var p0 := ctrl[maxi(i - 1, 0)]
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p3 := ctrl[mini(i + 2, ctrl.size() - 1)]
		if i == 0:
			p0 = p1 * 2.0 - p2
		if i + 2 >= ctrl.size():
			p3 = p2 * 2.0 - p1
		for s in 24:
			var t := s / 24.0
			var t2 := t * t
			var t3 := t2 * t
			denso.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	denso.append(ctrl[ctrl.size() - 1])
	# reamostra com espaçamento constante
	var out := PackedVector2Array([denso[0]])
	var resto := 0.0
	for i in denso.size() - 1:
		var a := denso[i]
		var b := denso[i + 1]
		var seg := a.distance_to(b)
		var t := passo - resto
		while t <= seg:
			out.append(a.lerp(b, t / seg))
			t += passo
		resto = seg - (t - passo)
	if out[out.size() - 1].distance_to(denso[denso.size() - 1]) > 0.5:
		out.append(denso[denso.size() - 1])
	return out

func _tangente(pts: PackedVector2Array, i: int) -> Vector2:
	var a := pts[maxi(i - 1, 0)]
	var b := pts[mini(i + 1, pts.size() - 1)]
	return (b - a).normalized()

func dist_rua(p: Vector2, i: int) -> float:
	var r: Dictionary = ruas[i]
	var pts: PackedVector2Array = r.pts
	var melhor := 1e9
	for gr in r.grupos:
		var bb: Rect2 = gr[2]
		var dx := maxf(maxf(bb.position.x - p.x, p.x - bb.end.x), 0.0)
		var dz := maxf(maxf(bb.position.y - p.y, p.y - bb.end.y), 0.0)
		if dx * dx + dz * dz >= melhor * melhor:
			continue
		for k in range(gr[0], gr[1]):
			var q := Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])
			melhor = minf(melhor, p.distance_to(q))
	return melhor

## Menor folga até a borda externa de qualquer calçada (negativa = dentro da rua/calçada).
func folga_ruas(p: Vector2) -> float:
	var f := 1e9
	for i in ruas.size():
		f = minf(f, dist_rua(p, i) - ruas[i].meia - ruas[i].calc)
	return f

func _achar_cruzamentos() -> void:
	for i in ruas.size():
		for j in range(i + 1, ruas.size()):
			var a: PackedVector2Array = ruas[i].pts
			var b: PackedVector2Array = ruas[j].pts
			for ka in a.size() - 1:
				for kb in b.size() - 1:
					var x = Geometry2D.segment_intersects_segment(a[ka], a[ka + 1], b[kb], b[kb + 1])
					if x == null:
						continue
					var repetido := false
					for c0 in cruz:
						if c0.p.distance_to(x) < 3.0:
							repetido = true
					if repetido:
						continue
					var ta := _tangente(a, ka)
					var tb := _tangente(b, kb)
					var seno := maxf(absf(ta.cross(tb)), 0.5)
					var wa: float = ruas[i].meia * 2.0
					var wb: float = ruas[j].meia * 2.0
					var c := {"p": x, "r": 0.5 * sqrt(wa * wa + wb * wb) / seno + 1.0, "ruas": [i, j],
						"braços": [], "fase": rng.randf()}
					# braços: direções em que cada rua continua além do cruzamento
					for par in [[i, a, ka, ta], [j, b, kb, tb]]:
						var pts: PackedVector2Array = par[1]
						var k: int = par[2]
						var t: Vector2 = par[3]
						var antes: float = k * 2.0
						var depois: float = (pts.size() - 1 - k) * 2.0
						if depois > c.r + 3.0:
							c.braços.append([par[0], t])
						if antes > c.r + 3.0:
							c.braços.append([par[0], -t])
					cruz.append(c)
	stats["cruzamentos"] = cruz.size()

## Rua que termina num cruzamento (em T): corta o pedaço que atravessa a outra rua, para
## que a ponta fique no eixo dela (sem furar a calçada do outro lado).
func _aparar_pontas() -> void:
	for c in cruz:
		for i in c.ruas:
			var pts: PackedVector2Array = ruas[i].pts
			var p: Vector2 = c.p
			if pts[0].distance_to(p) < c.r + 3.0:
				var k := _indice_mais_proximo(p, i)
				var novo := PackedVector2Array([p])
				novo.append_array(pts.slice(k + 1))
				ruas[i].pts = novo
			elif pts[pts.size() - 1].distance_to(p) < c.r + 3.0:
				var k := _indice_mais_proximo(p, i)
				var novo := pts.slice(0, k + 1)
				novo.append(p)
				ruas[i].pts = novo
	for r in ruas:
		var pts: PackedVector2Array = r.pts
		r.grupos = []
		var i := 0
		while i < pts.size() - 1:
			var j := mini(i + 8, pts.size() - 1)
			var bb := Rect2(pts[i], Vector2.ZERO)
			for k in range(i, j + 1):
				bb = bb.expand(pts[k])
			r.grupos.append([i, j, bb])
			i = j

func perto_cruz(p: Vector2, extra: float) -> bool:
	for c in cruz:
		if p.distance_to(c.p) < c.r + extra:
			return true
	return false

# ================================================================ geometria
func _quad(pts: Array, nrm: Vector3, cor: Color, mat := "fosco", longe := false) -> void:
	var c: Vector3 = (pts[0] + pts[2]) * 0.5
	var st: SurfaceTool = g._st_near(g._tile(c), mat)
	g._face(st, pts, nrm, cor)
	if longe:
		g._face(g._st_far(g._tile(c)), pts, nrm, cor)

## Faixa ao longo da rua entre os deslocamentos laterais "a" e "b" (b > a), na altura "y".
## pular(i) → true omite o trecho i..i+1.
func _fita(pts: PackedVector2Array, a: float, b: float, y: float, cor: Color, pular: Callable, mat := "fosco", longe := false, variar := 0.0) -> void:
	for i in pts.size() - 1:
		if pular.call(i):
			continue
		var n0 := _tangente(pts, i).orthogonal()
		var n1 := _tangente(pts, i + 1).orthogonal()
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var q := [Vector3(p0.x + n0.x * a, Y + y, p0.y + n0.y * a), Vector3(p1.x + n1.x * a, Y + y, p1.y + n1.y * a),
			Vector3(p1.x + n1.x * b, Y + y, p1.y + n1.y * b), Vector3(p0.x + n0.x * b, Y + y, p0.y + n0.y * b)]
		var tom := cor
		if variar > 0.0:
			tom = cor.darkened(variar) if (i / 2) % 2 == 0 else cor.lightened(variar * 0.5)
		_quad(_ordem_cima(q), Vector3.UP, tom, mat, longe)

## Garante a ordem dos vértices para a face de cima (normal +Y).
func _ordem_cima(q: Array) -> Array:
	var a: Vector3 = q[0]
	var b: Vector3 = q[1]
	var c: Vector3 = q[2]
	if (c - a).cross(b - a).y > 0.0:
		return q
	return [q[0], q[3], q[2], q[1]]

## Parede vertical ao longo da rua no deslocamento "off", de y0 a y1, normal para "lado".
func _parede_fita(pts: PackedVector2Array, off: float, y0: float, y1: float, lado: float, cor: Color, pular: Callable) -> void:
	for i in pts.size() - 1:
		if pular.call(i):
			continue
		var n0 := _tangente(pts, i).orthogonal()
		var n1 := _tangente(pts, i + 1).orthogonal()
		var a := Vector3(pts[i].x + n0.x * off, 0, pts[i].y + n0.y * off)
		var b := Vector3(pts[i + 1].x + n1.x * off, 0, pts[i + 1].y + n1.y * off)
		var nrm := Vector3((n0.x + n1.x) * 0.5 * lado, 0, (n0.y + n1.y) * 0.5 * lado).normalized()
		var q := [a + Vector3.UP * (Y + y0), b + Vector3.UP * (Y + y0), b + Vector3.UP * (Y + y1), a + Vector3.UP * (Y + y1)]
		if (q[2] - q[0]).cross(q[1] - q[0]).dot(nrm) < 0.0:
			q = [q[0], q[3], q[2], q[1]]
		_quad(q, nrm, cor)

## Barra fina entre dois pontos 3D (fios, guarda-corpos inclinados).
func viga(a: Vector3, b: Vector3, esp: float, cor: Color, mat := "metal") -> void:
	var d := b - a
	var y := d.normalized()
	var x := (Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).cross(y).normalized() * esp * 0.5
	var z := y.cross(x).normalized() * esp * 0.5
	for par in [[x, z], [z, -x], [-x, -z], [-z, x]]:
		var u: Vector3 = par[0]
		var v: Vector3 = par[1]
		var q := [a + u - v, b + u - v, b + u + v, a + u + v]
		var nrm := u.normalized()
		if (q[2] - q[0]).cross(q[1] - q[0]).dot(nrm) < 0.0:
			q = [q[0], q[3], q[2], q[1]]
		_quad(q, nrm, cor, mat)

func disco(c: Vector2, r: float, y: float, cor: Color, lados := 20, mat := "fosco", longe := false) -> void:
	for k in lados:
		var a0 := TAU * k / lados
		var a1 := TAU * (k + 1) / lados
		var p := Vector3(c.x, Y + y, c.y)
		var q := [p, p + Vector3(cos(a0), 0, sin(a0)) * r, p + Vector3(cos(a1), 0, sin(a1)) * r, p + Vector3(cos(a1), 0, sin(a1)) * r]
		_quad(_ordem_cima(q), Vector3.UP, cor, mat, longe)

## Retângulo pintado no chão (centro, tamanho, direção do comprimento).
func retangulo(c: Vector2, comp: float, larg: float, dir: Vector2, y: float, cor: Color, mat := "fosco") -> void:
	var u := dir.normalized() * comp * 0.5
	var v := dir.normalized().orthogonal() * larg * 0.5
	var q := [Vector3(c.x - u.x - v.x, Y + y, c.y - u.y - v.y), Vector3(c.x + u.x - v.x, Y + y, c.y + u.y - v.y),
		Vector3(c.x + u.x + v.x, Y + y, c.y + u.y + v.y), Vector3(c.x - u.x + v.x, Y + y, c.y - u.y + v.y)]
	_quad(_ordem_cima(q), Vector3.UP, cor, mat)

# ================================================================ ruas
func _corte_cruz(i: int, k: int) -> bool:
	# o asfalto da rua some dentro do disco do cruzamento (o disco cobre a emenda)
	var r: Dictionary = ruas[i]
	var m: Vector2 = (r.pts[k] + r.pts[k + 1]) * 0.5
	for c in cruz:
		if i in c.ruas and m.distance_to(c.p) < sqrt(maxf(c.r * c.r - r.meia * r.meia, 1.0)) - 0.6:
			return true
	return false

func _asfalto(i: int) -> void:
	var r: Dictionary = ruas[i]
	_fita(r.pts, -r.meia, r.meia, ASF, COR_ASF, func(k): return _corte_cruz(i, k), "fosco", true)
	stats["ruas"] = stats.get("ruas", 0) + 1

var _cache_calc := {}
func _calcada_pular(i: int, k: int, lado: float) -> bool:
	var chave := Vector3i(i, k, int(lado))
	if not _cache_calc.has(chave):
		_cache_calc[chave] = _calcada_pular_calc(i, k, lado)
	return _cache_calc[chave]

func _calcada_pular_calc(i: int, k: int, lado: float) -> bool:
	var r: Dictionary = ruas[i]
	var pts: PackedVector2Array = r.pts
	var n := _tangente(pts, k).orthogonal() * lado
	var meio: Vector2 = (pts[k] + pts[k + 1]) * 0.5 + n * (r.meia + r.calc * 0.5)
	for j in ruas.size():
		if j == i:
			continue
		var o: Dictionary = ruas[j]
		var d := dist_rua(meio, j)
		# rua mais importante (rank menor) mantém a calçada na esquina; a outra para antes
		var limite: float = o.meia + 0.15 if r.rank < o.rank else o.meia + o.calc + 0.05
		if d < limite:
			return true
	return false

func _calcadas(i: int) -> void:
	var r: Dictionary = ruas[i]
	for lado in [-1.0, 1.0]:
		var pular := func(k): return _calcada_pular(i, k, lado)
		var a: float = r.meia * lado
		var b: float = (r.meia + r.calc) * lado
		var guia: float = (r.meia + 0.25) * lado
		# guia (meio-fio, mais clara) e piso da calçada em placas alternadas
		_fita(r.pts, minf(a, guia), maxf(a, guia), CALC, COR_GUIA, pular)
		_fita(r.pts, minf(guia, b), maxf(guia, b), CALC, COR_CALC, pular, "fosco", true, 0.035)
		_parede_fita(r.pts, a, ASF - 0.02, CALC, -lado, COR_GUIA.darkened(0.12), pular)
		_parede_fita(r.pts, b, -0.15, CALC, lado, COR_CALC.darkened(0.2), pular)
		# tampas nas pontas de cada trecho de calçada
		var pts: PackedVector2Array = r.pts
		for k in pts.size() - 1:
			var este: bool = pular.call(k)
			var prox: bool = pular.call(k + 1) if k + 1 < pts.size() - 1 else true
			var ant: bool = pular.call(k - 1) if k > 0 else true
			if este:
				continue
			for ponta in [[ant, k, -1.0], [prox, k + 1, 1.0]]:
				if not ponta[0]:
					continue
				var idx: int = ponta[1]
				var t := _tangente(pts, idx)
				var n := t.orthogonal()
				var p0 := pts[idx] + n * a
				var p1 := pts[idx] + n * b
				var nrm: Vector3 = Vector3(t.x, 0, t.y) * float(ponta[2])
				var q := [Vector3(p0.x, Y - 0.15, p0.y), Vector3(p1.x, Y - 0.15, p1.y), Vector3(p1.x, Y + CALC, p1.y), Vector3(p0.x, Y + CALC, p0.y)]
				if (q[2] - q[0]).cross(q[1] - q[0]).dot(nrm) < 0.0:
					q = [q[0], q[3], q[2], q[1]]
				_quad(q, nrm, COR_GUIA.darkened(0.15))

func _pinturas(i: int) -> void:
	var r: Dictionary = ruas[i]
	var pts: PackedVector2Array = r.pts
	var longe_cruz := func(k): return perto_cruz((pts[k] + pts[k + 1]) * 0.5, 4.5)
	# faixa central tracejada (2 m pintado, 2 m vazio)
	if r.rank > 0:
		_fita(pts, -0.07, 0.07, MARCA, COR_TINTA, func(k): return longe_cruz.call(k) or k % 2 == 1, "fosco")
	else:
		# avenida: linha dupla amarela contínua no meio e linhas brancas nas bordas
		_fita(pts, 0.14, 0.26, MARCA, COR_AMARELA, longe_cruz)
		_fita(pts, -0.26, -0.14, MARCA, COR_AMARELA, longe_cruz)
		for lado in [-1.0, 1.0]:
			var e: float = (r.meia - 0.55) * lado
			_fita(pts, minf(e, e + 0.15 * lado), maxf(e, e + 0.15 * lado), MARCA, COR_TINTA, longe_cruz)
	# bueiros, tampas de inspeção e remendos no asfalto
	var k := 6
	while k < pts.size() - 6:
		var p := pts[k]
		var t := _tangente(pts, k)
		if not perto_cruz(p, 5.0):
			var lado := 1.0 if (k / 9) % 2 == 0 else -1.0
			var tampa: Vector2 = p + t.orthogonal() * lado * (float(r.meia) - 1.6)
			disco(tampa, 0.38, 0.064, Color("3a3c40"), 12)
			disco(tampa, 0.3, 0.068, Color("55585e"), 12)
			# grelha de escoamento junto ao meio-fio
			var grelha: Vector2 = p + t * 3.0 + t.orthogonal() * lado * (float(r.meia) - 0.35)
			retangulo(grelha, 0.9, 0.45, t, 0.062, Color("2e3034"))
			for b in 4:
				retangulo(grelha + t * (-0.3 + b * 0.2), 0.06, 0.4, t, 0.066, Color("6a6d72"))
			if rng.randf() < 0.7:
				var rem := p + t * rng.randf_range(-4.0, 4.0) + t.orthogonal() * rng.randf_range(-r.meia + 1.2, r.meia - 1.2)
				retangulo(rem, rng.randf_range(1.2, 3.5), rng.randf_range(0.8, 2.0), t.rotated(rng.randf_range(-0.3, 0.3)), 0.058,
					COR_ASF.darkened(0.12) if rng.randf() < 0.6 else COR_ASF.lightened(0.07))
			if rng.randf() < 0.5:
				var tr := p + t * rng.randf_range(-6.0, 6.0) + t.orthogonal() * rng.randf_range(-r.meia + 1.0, r.meia - 1.0)
				var dir := t.rotated(rng.randf_range(-1.2, 1.2))
				retangulo(tr, rng.randf_range(0.8, 2.2), 0.05, dir, 0.06, COR_ASF.darkened(0.3))
		k += rng.randi_range(14, 20)

func _disco(c: Dictionary) -> void:
	disco(c.p, c.r, DISCO, COR_ASF.darkened(0.03), 24, "fosco", true)

func _faixas_pedestre(c: Dictionary) -> void:
	for b in c.braços:
		var r: Dictionary = ruas[b[0]]
		var dir: Vector2 = b[1]
		var base: Vector2 = c.p + dir * (c.r + 1.9)
		# a faixa acompanha a rua: recentraliza no ponto mais próximo do traçado
		base = _ponto_mais_proximo(base, b[0])
		var t := _tangente_em(base, b[0])
		if t.dot(dir) < 0.0:
			t = -t
		var n := t.orthogonal()
		var listras := int((r.meia * 2.0 - 0.8) / 1.0)
		for s in listras:
			var off: float = -r.meia + 0.6 + s * 1.0 + 0.25
			retangulo(base + n * off, 3.0, 0.5, t, FAIXA, COR_TINTA)
		# linha de retenção antes da faixa (só na mão que chega ao cruzamento: lado esquerdo no Japão)
		retangulo(base + t * 2.3 + n * (r.meia * 0.5), 0.35, r.meia - 0.4, t, FAIXA, COR_TINTA)

func _ponto_mais_proximo(p: Vector2, i: int) -> Vector2:
	var pts: PackedVector2Array = ruas[i].pts
	var melhor := pts[0]
	var dm := 1e9
	for k in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])
		var d := p.distance_squared_to(q)
		if d < dm:
			dm = d
			melhor = q
	return melhor

func _tangente_em(p: Vector2, i: int) -> Vector2:
	var pts: PackedVector2Array = ruas[i].pts
	var mk := 0
	var dm := 1e9
	for k in pts.size():
		var d := p.distance_squared_to(pts[k])
		if d < dm:
			dm = d
			mk = k
	return _tangente(pts, mk)

# ================================================================ praça, mirante, calçadão
func _laje(c: Vector2, tam: Vector2, y: float, cor: Color, xadrez := 0.0) -> void:
	# piso elevado com bordas (placas de 4 m em xadrez suave)
	var nx := maxi(int(tam.x / 4.0), 1)
	var nz := maxi(int(tam.y / 4.0), 1)
	for i in nx:
		for j in nz:
			var p := c + Vector2((i + 0.5) * tam.x / nx - tam.x * 0.5, (j + 0.5) * tam.y / nz - tam.y * 0.5)
			var tom := cor.darkened(xadrez) if (i + j) % 2 else cor
			retangulo(p, tam.x / nx, tam.y / nz, Vector2.RIGHT, y, tom, "fosco")
	g.caixa(Vector3(c.x, Y + (y - 0.21) * 0.5, c.y), Vector3(tam.x, y + 0.19, tam.y), 0.0, cor.darkened(0.2), "fosco", false, true)

func _praca(c: Vector2) -> void:
	var tam := Vector2(58.0, 50.0)
	_laje(c, tam, 0.14, Color("d8cbb4"), 0.05)
	# chafariz central
	var y := Y + 0.14
	g.cilindro(Vector3(c.x, y, c.y), 5.2, 0.6, Color("a9a49a"), "fosco", 20, true)
	g.cilindro(Vector3(c.x, y + 0.45, c.y), 4.7, 0.12, Color("4fb3cf"), "brilho", 20)
	g.cilindro(Vector3(c.x, y, c.y), 0.9, 2.2, Color("b9b3a6"), "fosco", 12, true)
	g.cilindro(Vector3(c.x, y + 2.2, c.y), 1.6, 0.25, Color("a9a49a"), "fosco", 14)
	g.elipsoide(Vector3(c.x, y + 2.9, c.y), Vector3(0.35, 0.7, 0.35), Color("cfeffa"), "brilho", 10)
	# cerejeiras em volta, bancos virados para o chafariz, lanternas
	for k in 10:
		var a := TAU * k / 10.0 + 0.3
		var p := c + Vector2(cos(a) * 15.0, sin(a) * 11.5)
		g.arvore_decor("sakura", p.x, p.y, 1.05)
		var b := c + Vector2(cos(a + 0.31) * 10.0, sin(a + 0.31) * 7.5)
		g.peca("banco_praca", 0, Vector3(b.x, y, b.y), g.olhar(b, c), 1.0, false)
	for k in 6:
		var a := TAU * k / 6.0
		g.lanterna_pedra(c.x + cos(a) * 21.0, c.y + sin(a) * 13.0)
	# coberturas para combate: canteiros e muretas espalhados
	for p in [Vector2(-20, -10), Vector2(20, 10), Vector2(-21, 9), Vector2(22, -11), Vector2(0, -15), Vector2(0, 15)]:
		var q: Vector2 = c + p
		g.peca("canteiro", 0, Vector3(q.x, y, q.y), 90.0 if absf(p.x) < 1.0 else 0.0, 1.0, false)
		g.arvore_decor("arbusto", q.x, q.y, 0.8)
	# coreto (pavilhão de madeira com telhado curvo) num canto da praça
	g.peca("templo_lago", 0, Vector3(c.x - 21.0, y, c.y - 11.0), 45.0, 0.55, false)
	g.peca("maquina_bebidas", 0, Vector3(c.x + 27.0, y, c.y - 17.0), 180.0, 1.0, false)
	g.peca("maquina_bebidas", 1, Vector3(c.x + 25.9, y, c.y - 17.0), 180.0, 1.0, false)
	g.peca("lixeira", 0, Vector3(c.x + 23.0, y, c.y - 17.3), 180.0, 1.0, false)
	for k in 4:
		g.loot.append(Vector3(c.x + [-12.0, 12.0, -6.0, 6.0][k], y, c.y + [6.0, -6.0, -12.0, 12.0][k]))
	stats["praça"] = 1

func _mirante(c: Vector2) -> void:
	# plataforma semicircular olhando o lago, com guarda-corpo e binóculo
	var y := 0.16
	_laje(c, Vector2(26.0, 14.0), y, Color("cfc4ae"), 0.04)
	for k in 13:
		var a0 := PI * k / 13.0
		var a1 := PI * (k + 1) / 13.0
		var p0 := c + Vector2(cos(a0) * 12.5, sin(a0) * 6.5)
		var p1 := c + Vector2(cos(a1) * 12.5, sin(a1) * 6.5)
		viga(Vector3(p0.x, Y + y + 1.05, p0.y), Vector3(p1.x, Y + y + 1.05, p1.y), 0.08, MK.C.vermelho_jp, "fosco")
		viga(Vector3(p0.x, Y + y + 0.55, p0.y), Vector3(p1.x, Y + y + 0.55, p1.y), 0.05, MK.C.vermelho_jp, "fosco")
		g.cilindro(Vector3(p0.x, Y + y, p0.y), 0.07, 1.1, MK.C.vermelho_escuro, "fosco", 6)
		var m := (p0 + p1) * 0.5
		g._col(Transform3D(Basis(Vector3.UP, atan2(p1.x - p0.x, p1.y - p0.y) + PI * 0.5), Vector3(m.x, Y + y + 0.55, m.y)), Vector3(p0.distance_to(p1), 1.1, 0.15))
	var bino := c + Vector2(0, 4.5)
	g.cilindro(Vector3(bino.x, Y + y, bino.y), 0.08, 1.1, Color("5a6270"), "metal", 6)
	g.caixa(Vector3(bino.x, Y + y + 1.2, bino.y), Vector3(0.5, 0.25, 0.3), 0.0, Color("3f7fd1"), "metal", false, false)
	for s in [-1.0, 1.0]:
		g.peca("banco_praca", 0, Vector3(c.x + s * 7.0, Y + y, c.y + 1.0), 0.0, 1.0, false)
	g.arvore_decor("sakura", c.x - 11.0, c.y - 5.0, 1.0)
	g.arvore_decor("sakura", c.x + 11.0, c.y - 5.0, 1.0)
	g.loot.append(Vector3(c.x, Y + y, c.y - 2.0))

## Calçadão na borda do platô (acima da encosta do lago): guarda-corpo, bancos e postes.
func _calcadao() -> void:
	var x := -55.0
	var passo := 0
	while x < 205.0:
		passo += 1
		var z := -27.5
		var p := Vector2(x, z)
		if folga_ruas(p) > 1.0 and not _em_reserva(p, 1.0):
			viga(Vector3(x, Y + 1.0, z), Vector3(x + 4.0, Y + 1.0, z), 0.08, Color("6b4a35"), "madeira")
			viga(Vector3(x, Y + 0.5, z), Vector3(x + 4.0, Y + 0.5, z), 0.06, Color("6b4a35"), "madeira")
			g.caixa(Vector3(x, Y + 0.55, z), Vector3(0.16, 1.1, 0.16), 0.0, Color("5a402f"), "madeira", false, false)
			g._col(Transform3D(Basis(), Vector3(x + 2.0, Y + 0.55, z)), Vector3(4.0, 1.1, 0.15))
			if passo % 6 == 1:
				g.peca("banco_praca", 0, Vector3(x + 2.0, Y, z - 1.4), 0.0, 1.0, false)
			if passo % 9 == 4:
				g.arvore_decor("sakura", x, z - 3.0, 0.9)
		x += 4.0

func _em_reserva(p: Vector2, margem: float) -> bool:
	for r in reservas:
		if r.grow(margem).has_point(p):
			return true
	return false

# ================================================================ lotes
## Caixa orientada [centro, eixo x, eixo z, meia largura/fundo] e teste de sobreposição (SAT).
func _obb(c: Vector2, giro: float, meia: Vector2, frente: float) -> Array:
	# frente: quanto a planta avança para a rua (+Z local) além do meio
	var ex := Vector2(cos(giro), -sin(giro))
	var ez := Vector2(sin(giro), cos(giro))
	return [c + ez * frente, ex, ez, meia]

func _cantos(o: Array) -> Array:
	var c: Vector2 = o[0]
	var ex: Vector2 = o[1] * o[3].x
	var ez: Vector2 = o[2] * o[3].y
	return [c - ex - ez, c + ex - ez, c + ex + ez, c - ex + ez]

func _sobrepoe(a: Array, b: Array) -> bool:
	var ca := _cantos(a)
	var cb := _cantos(b)
	for eixo in [a[1], a[2], b[1], b[2]]:
		var mina := 1e9
		var maxa := -1e9
		var minb := 1e9
		var maxb := -1e9
		for p in ca:
			var d: float = p.dot(eixo)
			mina = minf(mina, d)
			maxa = maxf(maxa, d)
		for p in cb:
			var d: float = p.dot(eixo)
			minb = minf(minb, d)
			maxb = maxf(maxb, d)
		if maxa < minb or maxb < mina:
			return false
	return true

func _lote_livre(o: Array) -> bool:
	var pts := _cantos(o)
	var c: Vector2 = o[0]
	pts.append(c)
	for k in 4:
		pts.append((pts[k] + pts[(k + 1) % 4]) * 0.5)
	for p in pts:
		if p.x < -146.0 or p.x > 266.0 or p.y > -30.0:
			return false
		if p.y < -172.0 and not (p.x > 150.0 and p.x < 215.0 and p.y > -245.0):
			return false
		if folga_ruas(p) < 0.4:
			return false
		if _em_reserva(p, 1.5):
			return false
	for o2 in lotes:
		if _sobrepoe(o, o2):
			return false
	return true

## Escolhe o tipo do lote pela região: comércio a leste e na avenida, casas no resto.
func _tipo_lote(p: Vector2, rua: int, n: int, fundo := false) -> Array:
	var avenida: bool = ruas[rua].rank == 0 and not fundo
	if p.x > 185.0:
		if fundo or not avenida:
			return [["predio_hikari", n % 6], ["sobrado_moderno", n % 6], ["predio_hikari", (n + 3) % 6], ["casa_tradicional", n % 3]][n % 4]
		return [["predio_hikari", n % 6], ["loja_hikari", 0], ["predio_hikari", (n + 3) % 6], ["sobrado_moderno", n % 6]][n % 4]
	if avenida and p.x < -100.0 and stats.get("konbini", 0) < 2:
		return ["konbini", 0]
	if avenida:
		return [["predio_hikari", n % 6], ["loja_hikari", 0], ["sobrado_moderno", n % 6], ["predio_hikari", (n + 2) % 6], ["casa_tradicional", n % 3]][n % 5]
	if ruas[rua].nome == "Rua do Castelo" and p.y < -170.0:
		return [["casa_tradicional", n % 3], ["casa_tradicional", (n + 1) % 3]][n % 2]
	return [["sobrado_moderno", n % 6], ["casa_tradicional", n % 3], ["sobrado_moderno", (n + 2) % 6], ["sobrado_moderno", (n + 4) % 6], ["casa_tradicional", (n + 1) % 3]][n % 5]

## Medidas da planta: [meia largura, frente a partir da origem, fundo atrás da origem].
func _medidas(tipo: String, v: int) -> Vector3:
	if tipo == "sobrado_moderno":
		return Vector3(4.95, 7.6, 4.8)
	var d: Dictionary = g._kit(tipo, v)
	return Vector3(d.W * 0.5 + 0.3, d.D * 0.5 + 0.3, d.D * 0.5 + 0.3)

func _por_lote(tipo: String, v: int, c: Vector2, giro: float, meia: Vector3) -> void:
	var y := Y
	if tipo == "sobrado_moderno":
		y = Y + 0.25
	elif tipo in ["predio_hikari", "loja_hikari"]:
		y = Y + 0.18
	elif tipo == "konbini":
		y = Y + 0.24
	g.peca(tipo, v, Vector3(c.x, y, c.y), rad_to_deg(giro), 1.0, false)
	stats[tipo] = stats.get(tipo, 0) + 1
	if not g.bairro_info.has(tipo):
		g.bairro_info[tipo] = []
	g.bairro_info[tipo].append([Vector3(c.x, y, c.y), giro, v])
	var e: Vector3 = g._kit(tipo, v).get("entrada", Vector3.ZERO)
	var b := Basis(Vector3.UP, giro)
	var ew := b * e
	var fw := b * Vector3(0, 0, 1)
	entradas.append([c + Vector2(ew.x, ew.z), Vector2(fw.x, fw.z)])

## Fora do caminho da porta até a rua (poste, lixeira e árvore não podem tapar a entrada).
func livre_entrada(p: Vector2, folga := 1.3) -> bool:
	for e in entradas:
		var a: Vector2 = e[0] - e[1] * 1.0
		var b: Vector2 = e[0] + e[1] * 9.0
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < folga:
			return false
	return true

func _destaques() -> void:
	# prédio de destaque na esquina da avenida com a Rua do Castelo (5 andares, terraço acessível)
	_fixo("predio_hikari", 2, Vector2(196.0, -117.0), Vector2(190.0, -96.0))
	# loja de conveniência com estacionamento, virada para a avenida
	var k := Vector2(236.0, -119.0)
	_fixo("konbini", 0, k, Vector2(236.0, -90.0))
	var t := (Vector2(236.0, -90.0) - k).normalized()
	var patio := k + t * 12.0
	_laje(patio, Vector2(18.0, 9.0), 0.12, Color("8d8f93"), 0.02)
	reservas.append(Rect2(patio - Vector2(9.5, 5.0), Vector2(19.0, 10.0)))
	for s in 5:
		var vaga := patio + t.orthogonal() * (-6.0 + s * 3.0)
		retangulo(vaga, 4.6, 0.12, t, 0.125, COR_TINTA)
	g.peca("maquina_bebidas", 2, Vector3(k.x + 7.3, Y + 0.12, k.y + 6.4), g.olhar(k, k + t), 1.0, false)
	g.peca("maquina_bebidas", 0, Vector3(k.x + 8.4, Y + 0.12, k.y + 6.4), g.olhar(k, k + t), 1.0, false)
	g.peca("lixeira", 0, Vector3(k.x - 7.4, Y + 0.12, k.y + 6.6), g.olhar(k, k + t), 1.0, false)
	g.carro(patio.x - t.orthogonal().x * 1.5, patio.y - t.orthogonal().y * 1.5, atan2(t.x, t.y), Color("f2f2f2"))

func _fixo(tipo: String, v: int, c: Vector2, olha: Vector2) -> void:
	var giro := deg_to_rad(g.olhar(c, olha))
	var m := _medidas(tipo, v)
	var o := _obb(c, giro, Vector2(m.x, (m.y + m.z) * 0.5), (m.y - m.z) * 0.5)
	lotes.append(o)
	_por_lote(tipo, v, c, giro, m)

func _lotes() -> void:
	var n := 0
	for i in ruas.size():
		var r: Dictionary = ruas[i]
		var pts: PackedVector2Array = r.pts
		for lado in [-1.0, 1.0]:
			var k := 3
			while k < pts.size() - 3:
				var p := pts[k]
				var t := _tangente(pts, k)
				var nrm: Vector2 = t.orthogonal() * float(lado)
				var tl := _tipo_lote(p, i, n)
				var tipo: String = tl[0]
				var v: int = tl[1]
				var m := _medidas(tipo, v)
				var recuo := 0.6 if tipo != "sobrado_moderno" else 0.4
				var c: Vector2 = p + nrm * (r.meia + r.calc + recuo + m.y)
				var giro := deg_to_rad(g.olhar(c, p))
				var o := _obb(c, giro, Vector2(m.x, (m.y + m.z) * 0.5), (m.y - m.z) * 0.5)
				if perto_cruz(p, m.x + 1.0) or not _lote_livre(o):
					k += 1
					continue
				lotes.append(o)
				_por_lote(tipo, v, c, giro, m)
				_enfeitar_lote(tipo, c, giro, m, p, t)
				n += 1
				k += int(ceil((m.x * 2.0 + rng.randf_range(2.0, 5.0)) / 2.0))
	stats["lotes"] = n

func _enfeitar_lote(tipo: String, c: Vector2, giro: float, m: Vector3, rua_p: Vector2, t: Vector2) -> void:
	var ex := Vector2(cos(giro), -sin(giro))
	var ez := Vector2(sin(giro), cos(giro))
	if tipo == "sobrado_moderno":
		# arbustos no quintal, bicicleta encostada no muro e entrada da garagem rebaixada
		g.arvore_decor("arbusto", c.x + ex.x * -3.6 + ez.x * 6.0, c.y + ex.y * -3.6 + ez.y * 6.0, 0.7)
		if rng.randf() < 0.5:
			var b := c + ex * -2.8 + ez * 5.6
			g.peca("bicicleta", rng.randi() % 3, Vector3(b.x, Y + 0.02, b.y), rad_to_deg(giro) + 90.0, 1.0, false)
		var porta := c + ex * BK.PORTA_X + ez * (m.y + 0.2)
		var dir_rua := (rua_p - c).normalized()
		retangulo(porta + dir_rua * 1.2, 2.4, 2.2, dir_rua.orthogonal(), CALC + 0.004, COR_CALC.darkened(0.12))
	elif tipo in ["predio_hikari", "loja_hikari"] and rng.randf() < 0.6:
		var q := c + ez * (m.y + 0.6) + ex * (m.x - 0.8)
		g.peca("maquina_bebidas", rng.randi() % 3, Vector3(q.x, Y + CALC, q.y), rad_to_deg(giro), 1.0, false)
	if rng.randf() < 0.25:
		# carro estacionado junto ao meio-fio, na frente do lote
		var lado_rua := (c - rua_p).normalized()
		var e: float = 0.0
		for i in ruas.size():
			if dist_rua(rua_p, i) < 0.5:
				e = ruas[i].meia
		var q := rua_p + lado_rua * (e - 1.4)
		if not perto_cruz(q, 8.0):
			g.carro(q.x, q.y, atan2(t.x, t.y), [Color("d94c4c"), Color("f2f2f2"), Color("3f6fd1"), Color("f2c14e"), Color("2f2f36"), Color("6fbf8f")][rng.randi() % 6])

# ================================================================ postes, fiação, semáforos
func _postes() -> void:
	for i in ruas.size():
		var r: Dictionary = ruas[i]
		var pts: PackedVector2Array = r.pts
		# luz: lados alternados a cada ~22 m, braço sobre a rua
		var k := 4
		var lado := 1.0
		while k < pts.size() - 2:
			var t := _tangente(pts, k)
			var n := t.orthogonal() * lado
			var p: Vector2 = pts[k] + n * (r.meia + r.calc - 0.45)
			for tenta in [1, -1, 2, -2]:
				if livre_entrada(p) or k + tenta >= pts.size() - 1:
					break
				p = pts[k + tenta] + _tangente(pts, k + tenta).orthogonal() * lado * (r.meia + r.calc - 0.45)
			if not perto_cruz(pts[k], 3.0) and not _calcada_pular(i, k, lado) and livre_entrada(p):
				g.peca("poste_luz", 0, Vector3(p.x, Y + CALC, p.y), g.olhar(p, pts[k]), 1.0, false)
				if r.rank == 0 and (k / 11) % 3 == 0:
					# árvore de rua num canteiro quadrado na calçada
					var a: Vector2 = pts[k] + t * 6.0 + n * (float(r.meia) + float(r.calc) * 0.55)
					if livre_entrada(a, 1.6):
						retangulo(a, 1.4, 1.4, t, CALC + 0.005, MK.C.terra.darkened(0.25))
						g.arvore_decor("sakura" if (k / 11) % 2 == 0 else "folhosa", a.x, a.y, 0.72)
				stats["postes de luz"] = stats.get("postes de luz", 0) + 1
			lado = -lado
			k += 11
		# energia: só nas ruas secundárias, do lado direito, a cada ~30 m, com 3 fios
		if r.rank == 0:
			continue
		var anterior := Vector3.INF
		k = 2
		while k < pts.size() - 1:
			var t := _tangente(pts, k)
			var n := t.orthogonal()
			var p: Vector2 = pts[k] + n * (r.meia + r.calc - 0.25)
			if perto_cruz(pts[k], 2.0) or _calcada_pular(i, k, 1.0) or not livre_entrada(p):
				anterior = Vector3.INF
				k += 3
				continue
			var base := Vector3(p.x, Y + CALC, p.y)
			g.peca("poste_energia", 0, base, g.olhar(p, p + t), 1.0, false)
			if anterior != Vector3.INF:
				_fios(anterior, base)
			anterior = base
			stats["postes de energia"] = stats.get("postes de energia", 0) + 1
			k += 15

func _fios(a: Vector3, b: Vector3) -> void:
	var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var lado := Vector3(d.z, 0, -d.x)
	for f in [[-0.8, 7.82], [0.0, 7.82], [0.8, 7.82], [0.0, 8.52]]:
		var o: Vector3 = lado * f[0]
		var pa: Vector3 = a + o + Vector3.UP * float(f[1])
		var pb: Vector3 = b + o + Vector3.UP * float(f[1])
		var flecha := pa.distance_to(pb) * 0.025
		var ant := pa
		for s in range(1, 5):
			var t := s / 4.0
			var q: Vector3 = pa.lerp(pb, t) - Vector3.UP * flecha * 4.0 * t * (1.0 - t)
			viga(ant, q, 0.035, Color("1f2124"), "fosco")
			ant = q

func _semaforos() -> void:
	for c in cruz:
		var principal: int = c.ruas[0] if ruas[c.ruas[0]].rank < ruas[c.ruas[1]].rank else c.ruas[1]
		for b in c.braços:
			var r: Dictionary = ruas[b[0]]
			var dir: Vector2 = b[1]
			var eixo_a: bool = b[0] == principal
			# poste na esquina à esquerda de quem chega (mão inglesa), antes da faixa
			var n := dir.orthogonal()
			var p: Vector2 = c.p + dir * (c.r + 4.2) + n * (r.meia + r.calc * 0.6)
			if folga_ruas(p) > 0.5 or _calcada_pular(b[0], _indice_mais_proximo(p, b[0]), 1.0 if n.dot(p - c.p) > 0 else -1.0):
				p = c.p + dir * (c.r + 4.2) - n * (r.meia + r.calc * 0.6)
				n = -n
			_semaforo(p, dir, n, r.meia, eixo_a, c.fase)
		stats["semáforos"] = stats.get("semáforos", 0) + c.braços.size()

func _indice_mais_proximo(p: Vector2, i: int) -> int:
	var pts: PackedVector2Array = ruas[i].pts
	var mk := 0
	var dm := 1e9
	for k in pts.size() - 1:
		var d := p.distance_squared_to(pts[k])
		if d < dm:
			dm = d
			mk = k
	return mini(mk, pts.size() - 2)

## Poste com braço sobre a rua; o grupo de 3 lâmpadas olha para quem vem de "dir".
func _semaforo(p: Vector2, dir: Vector2, n: Vector2, meia: float, eixo_a: bool, fase: float) -> void:
	var cinza := Color("5c6470")
	var base := Vector3(p.x, Y + CALC, p.y)
	g.cilindro(base, 0.1, 5.6, cinza, "metal", 8, true)
	var braco := -Vector3(n.x, 0, n.y)
	var alcance := meia * 0.75
	viga(base + Vector3.UP * 5.4, base + Vector3.UP * 5.4 + braco * alcance, 0.12, cinza)
	var caixa := base + Vector3.UP * 5.35 + braco * alcance * 0.62
	var frente := Vector3(dir.x, 0, dir.y)
	var lat := braco
	g.caixa(caixa, Vector3(0.4, 0.4, 1.25), atan2(lat.x, lat.z), Color("2b2e33"), "metal", false, false)
	var ids := [0.1, 0.2, 0.3] if eixo_a else [0.6, 0.7, 0.8]
	for k in 3:
		var centro: Vector3 = caixa + frente * 0.21 + lat * (-0.4 + k * 0.4)
		_lampada(centro, frente, lat, 0.15, Color(fase, 0, 0, ids[k]))
		# pala sobre cada lâmpada
		_quad_vertical(centro + Vector3.UP * 0.17 + frente * 0.08, lat, frente, 0.34, 0.16, Color("1d1f23"))
	# semáforo de pedestre no poste, olhando para quem atravessa esta rua
	var ped := base + Vector3.UP * 2.6
	var olho := lat
	g.caixa(ped, Vector3(0.38, 0.8, 0.38), 0.0, Color("2b2e33"), "metal", false, false)
	var ida := [0.4, 0.5] if eixo_a else [0.9, 1.0]
	for k in 2:
		_lampada(ped + olho * 0.2 + Vector3.UP * (0.18 - k * 0.36), olho, Vector3(olho.z, 0, -olho.x), 0.13, Color(fase, 0, 0, ida[k]))
	# placa de "pare" na rua secundária
	if not eixo_a:
		var pl := base - frente * 0.5
		g.peca("placa_transito", 0, pl, rad_to_deg(atan2(frente.x, frente.z)), 1.0, false)

func _lampada(c: Vector3, frente: Vector3, lat: Vector3, r: float, cor: Color) -> void:
	var up := Vector3.UP
	var q := [c - lat * r - up * r, c + lat * r - up * r, c + lat * r + up * r, c - lat * r + up * r]
	if (q[2] - q[0]).cross(q[1] - q[0]).dot(frente) < 0.0:
		q = [q[0], q[3], q[2], q[1]]
	_quad(q, frente, cor, "semaforo")

func _quad_vertical(c: Vector3, lat: Vector3, frente: Vector3, w: float, d: float, cor: Color) -> void:
	var q := [c - lat * w * 0.5 - frente * d * 0.5, c + lat * w * 0.5 - frente * d * 0.5, c + lat * w * 0.5 + frente * d * 0.5, c - lat * w * 0.5 + frente * d * 0.5]
	_quad(_ordem_cima(q), Vector3.UP, cor, "metal")

# ================================================================ mobiliário de rua
func _detalhes_rua() -> void:
	# ponto de ônibus e placas na avenida; lixeiras e máquinas nas esquinas
	var av: Dictionary = ruas[0]
	var pts: PackedVector2Array = av.pts
	for k in [30, 95, 150]:
		if k >= pts.size():
			continue
		var t := _tangente(pts, k)
		var n := t.orthogonal()
		var p: Vector2 = pts[k] + n * (av.meia + av.calc * 0.6)
		if not perto_cruz(pts[k], 6.0) and folga_ruas(p) < 0.0 and livre_entrada(p, 2.6):
			g.peca("ponto_onibus", 0, Vector3(p.x, Y + CALC, p.y), g.olhar(p, pts[k]), 1.0, false)
			g.loot.append(Vector3(p.x, Y + CALC, p.y))
	for c in cruz:
		for b in c.braços:
			var r: Dictionary = ruas[b[0]]
			var dir: Vector2 = b[1]
			var n := dir.orthogonal()
			var p: Vector2 = c.p + dir * (c.r + 7.0) - n * (r.meia + r.calc * 0.55)
			if folga_ruas(p) < 0.0 and rng.randf() < 0.6 and livre_entrada(p):
				var tipo := "lixeira" if rng.randf() < 0.6 else "placa_transito"
				g.peca(tipo, rng.randi() % 3, Vector3(p.x, Y + CALC, p.y), g.olhar(p, p - n), 1.0, false)
	# loot extra nas calçadas da avenida (área central do mapa: mais densa)
	var k2 := 8
	while k2 < pts.size() - 8:
		var n := _tangente(pts, k2).orthogonal() * (1.0 if k2 % 2 else -1.0)
		var p: Vector2 = pts[k2] + n * (av.meia + av.calc * 0.5)
		g.loot.append(Vector3(p.x, Y + CALC, p.y))
		k2 += 23

# ================================================================ esquinas e vazios
## Fecha a quina da calçada entre dois braços vizinhos de um cruzamento (os trechos de
## calçada terminam em cortes retos; em ângulo, sobrava um triângulo de grama).
func _esquinas(c: Dictionary) -> void:
	var bracos: Array = c.braços.duplicate()
	bracos.sort_custom(func(a, b): return a[1].angle() < b[1].angle())
	for k in bracos.size():
		var a: Array = bracos[k]
		var b: Array = bracos[(k + 1) % bracos.size()]
		var da: Vector2 = a[1]
		var db: Vector2 = b[1]
		var ang := wrapf(db.angle() - da.angle(), 0.0, TAU)
		if ang > PI * 0.95 or ang < 0.2:
			continue
		var ra: Dictionary = ruas[a[0]]
		var rb: Dictionary = ruas[b[0]]
		var na := da.orthogonal()
		if na.dot(db) < 0.0:
			na = -na
		var nb := db.orthogonal()
		if nb.dot(da) < 0.0:
			nb = -nb
		var p: Vector2 = c.p
		var i_ = Geometry2D.line_intersects_line(p + na * float(ra.meia), da, p + nb * float(rb.meia), db)
		var k_ = Geometry2D.line_intersects_line(p + na * (float(ra.meia) + float(ra.calc)), da, p + nb * (float(rb.meia) + float(rb.calc)), db)
		if i_ == null or k_ == null:
			continue
		var I: Vector2 = i_
		var K: Vector2 = k_
		var e := 7.0
		var y := CALC - 0.004
		for par in [[da, na, float(ra.calc)], [db, nb, float(rb.calc)]]:
			var d: Vector2 = par[0]
			var n: Vector2 = par[1]
			var pts2 := [I, I + d * e, I + d * e + n * float(par[2]), K]
			var q := []
			for v in pts2:
				q.append(Vector3(v.x, Y + y, v.y))
			_quad(_ordem_cima(q), Vector3.UP, COR_CALC, "fosco")
		stats["esquinas"] = stats.get("esquinas", 0) + 1

func _dentro_lote(p: Vector2, margem: float) -> bool:
	for o in lotes:
		var d: Vector2 = p - o[0]
		if absf(d.dot(o[1])) < o[3].x + margem and absf(d.dot(o[2])) < o[3].y + margem:
			return true
	return false

func _rua_mais_proxima(p: Vector2) -> Array:
	var melhor := 1e9
	var ponto := p
	var qual := 0
	for i in ruas.size():
		var q := _ponto_mais_proximo(p, i)
		var d := p.distance_to(q)
		if d < melhor:
			melhor = d
			ponto = q
			qual = i
	return [qual, ponto, melhor]

func _celulas_livres(passo: float, margem: float) -> Array:
	var out := []
	var z := -170.0
	while z < -31.0:
		var x := -146.0
		while x < 266.0:
			var p := Vector2(x, z)
			if folga_ruas(p) > margem and not _em_reserva(p, margem) and not _dentro_lote(p, margem):
				out.append(p)
			x += passo
		z += passo
	return out

## Segunda fileira: casas atrás da primeira, viradas para a rua mais próxima, nos miolos de
## quadra que ficaram vazios (acesso pelos vãos entre as casas da frente).
func _segunda_fileira() -> void:
	var livres := _celulas_livres(3.0, 4.0)
	livres.shuffle()
	var n := 0
	for p in livres:
		if _dentro_lote(p, 4.0):
			continue
		var rp := _rua_mais_proxima(p)
		if rp[2] > 46.0:
			continue
		var tl := _tipo_lote(p, rp[0], n + 7, true)
		var tipo: String = tl[0]
		if tipo == "konbini":
			tipo = "sobrado_moderno"
		var v: int = tl[1]
		var m := _medidas(tipo, v)
		var giro := deg_to_rad(g.olhar(p, rp[1]))
		var o := _obb(p, giro, Vector2(m.x, (m.y + m.z) * 0.5), (m.y - m.z) * 0.5)
		if not _lote_livre(o):
			continue
		lotes.append(o)
		_por_lote(tipo, v, p, giro, m)
		if tipo == "sobrado_moderno":
			var ex := Vector2(cos(giro), -sin(giro))
			var ez := Vector2(sin(giro), cos(giro))
			g.arvore_decor("arbusto", p.x - ex.x * 3.6 + ez.x * 6.0, p.y - ex.y * 3.6 + ez.y * 6.0, 0.7)
			# caminho de pedras até a rua
			var alvo: Vector2 = rp[1]
			var ini: Vector2 = p + ez * (m.y + 0.2) + ex * BK.PORTA_X
			var dist: float = ini.distance_to(alvo) - float(ruas[rp[0]].meia) - float(ruas[rp[0]].calc)
			var dir: Vector2 = (alvo - ini).normalized()
			var t := 0.6
			while t < dist:
				var q: Vector2 = ini + dir * t
				if not _dentro_lote(q, 0.1):
					retangulo(q, 0.6, 0.9, dir.orthogonal(), 0.03, MK.C.pedra.lightened(0.08))
				t += 1.0
		n += 1
	stats["segunda fileira"] = n

## O que ainda sobrou vira jardim: árvores variadas e arbustos (também servem de cobertura).
func _verde_nos_vazios() -> void:
	var livres := _celulas_livres(3.0, 2.0)
	var n := 0
	for p in livres:
		var r := rng.randf()
		var q: Vector2 = p + Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
		if r < 0.1:
			var e := rng.randf()
			g.arvore_decor("sakura" if e < 0.4 else ("folhosa" if e < 0.8 else "pinheiro"), q.x, q.y, rng.randf_range(0.75, 1.0))
			n += 1
		elif r < 0.17:
			g.arvore_decor("arbusto", q.x, q.y, rng.randf_range(0.7, 1.1))
			n += 1
	stats["jardins"] = n

## Loot do bairro com espaçamento mínimo (4 pontos por casa davam 1/3 do loot do mapa
## numa área pequena: pesava no desempenho e desequilibrava a partida).
func _espacar_loot(minimo: float) -> void:
	var mantidos: Array[Vector3] = []
	var fora: Array[Vector3] = []
	var antes := 0
	var ordem: Array = Array(g.loot)
	for i in range(ordem.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = ordem[i]
		ordem[i] = ordem[j]
		ordem[j] = tmp
	for p: Vector3 in ordem:
		if not L.no_bairro(p.x, p.z, 12.0):
			fora.append(p)
			continue
		antes += 1
		var ok := true
		for q in mantidos:
			if absf(q.x - p.x) < minimo and absf(q.z - p.z) < minimo and Vector2(q.x - p.x, q.z - p.z).length() < minimo and absf(q.y - p.y) < 2.0:
				ok = false
				break
		if ok:
			mantidos.append(p)
	g.loot.clear()
	g.loot.append_array(fora)
	g.loot.append_array(mantidos)
	stats["loot antes do espaçamento"] = antes
	stats["loot"] = mantidos.size()
