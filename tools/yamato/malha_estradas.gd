extends RefCounted
## Superfície única das estradas (visual = física). Usada pelo gerador de malhas
## (gerar_malhas.gd) e pela conformação ao relevo (conformar_estradas.gd).
##
## Por que assim: antes cada estrada era uma fita de 2 vértices de largura, pousada 10 cm
## acima do relevo por uma conta diferente da dos triângulos do terreno. Sobrava uma borda
## vertical de ~13 cm em toda a rede, degraus nas junções e terreno furando a pista.
## Agora a altura de qualquer ponto da pista sai de uma função só (altura_em):
##  - cada estrada tem o próprio perfil (pts.y = altura do asfalto, plano de lado a lado);
##  - perto de uma estrada mais importante a altura passa suavemente para a DELA, então as
##    duas superfícies coincidem dentro da junção;
##  - as bordas descem num acostamento inclinado que entra no chão: a união relevo + pista é
##    contínua, sem face vertical para a roda bater.
const L := preload("res://scripts/yamato/yamato_layout.gd")
const ZONA := 11.0         # m fora da estrada principal em que a secundária assume a altura dela
const BALDE := 32.0
const ACOST_MIN := 1.2     # largura mínima do acostamento
const ACOST_INCL := 0.34   # inclinação máxima do acostamento
const ENTERRA := 0.14      # quanto o acostamento entra no chão
const PISTA := 0
const ACOST := 1
const PEDRA := 2

var estradas: Array = []
var relevo: Callable       # (x, z) -> altura do terreno (mesma diagonal da malha)
var _grade := {}
var _ordem: PackedInt32Array   # posição de cada estrada na prioridade (0 = principal)

func preparar(p_estradas: Array, p_relevo: Callable) -> void:
	estradas = p_estradas
	relevo = p_relevo
	var ids := range(estradas.size())
	ids.sort_custom(func(a, b):
		var ea: Dictionary = estradas[a]
		var eb: Dictionary = estradas[b]
		var pa: float = float(ea.width) + (100.0 if ea.kind == "asfalto" else 0.0)
		var pb: float = float(eb.width) + (100.0 if eb.kind == "asfalto" else 0.0)
		return a < b if is_equal_approx(pa, pb) else pa > pb)
	# entroncamento: quem TERMINA na outra cede a ela, seja qual for a largura
	for volta in 4:
		for a in estradas.size():
			for b in estradas.size():
				if a != b and _termina_em(a, b) and not _termina_em(b, a) and ids.find(b) > ids.find(a):
					ids.erase(b)
					ids.insert(ids.find(a), b)
	_ordem.resize(estradas.size())
	for k in ids.size():
		_ordem[ids[k]] = k
	indexar()

## Alguma ponta de "a" cai no meio de "b"?
func _termina_em(a: int, b: int) -> bool:
	var pa: PackedVector3Array = estradas[a].pts
	var pb: PackedVector3Array = estradas[b].pts
	for ponta in [pa[0], pa[-1]]:
		var v := Vector2(ponta.x, ponta.z)
		for i in range(3, pb.size() - 4):
			if Geometry2D.get_closest_point_to_segment(v, Vector2(pb[i].x, pb[i].z), Vector2(pb[i + 1].x, pb[i + 1].z)).distance_to(v) < float(estradas[b].width) * 0.5 + 1.0:
				return true
	return false

func prioridade(i: int) -> int:
	return _ordem[i]

func meia_em(est: Dictionary, i: int) -> float:
	var larg: PackedFloat32Array = est.get("larguras", PackedFloat32Array())
	return (larg[i] if larg.size() == (est.pts as PackedVector3Array).size() else float(est.width)) * 0.5

## Trechos por balde, com folga para achar tudo que influencia um ponto.
func indexar() -> void:
	_grade.clear()
	for ri in estradas.size():
		var pts: PackedVector3Array = estradas[ri].pts
		for i in pts.size() - 1:
			if pts[i].y < -20.0 or pts[i + 1].y < -20.0:
				continue
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var f := maxf(meia_em(estradas[ri], i), meia_em(estradas[ri], i + 1)) + ZONA + 1.0
			var mn := (a.min(b) - Vector2.ONE * f) / BALDE
			var mx := (a.max(b) + Vector2.ONE * f) / BALDE
			for gz in range(floori(mn.y), floori(mx.y) + 1):
				for gx in range(floori(mn.x), floori(mx.x) + 1):
					var k := Vector2i(gx, gz)
					if not _grade.has(k):
						_grade[k] = []
					_grade[k].append([ri, i])

## Quanto a estrada pode ceder à principal (0 = presa: cabeceira de ponte, piso de cidade).
func _solta(est: Dictionary, i: int) -> float:
	var t: PackedFloat32Array = est.get("soltas", PackedFloat32Array())
	return t[i] if t.size() == (est.pts as PackedVector3Array).size() else 1.0

## Estradas perto do ponto: {índice: [distância até a borda (<0 = dentro), altura própria, solta]}.
func perto(p: Vector2) -> Dictionary:
	var out := {}
	for item in _grade.get(Vector2i(floori(p.x / BALDE), floori(p.y / BALDE)), []):
		var ri: int = item[0]
		var i: int = item[1]
		var pts: PackedVector3Array = estradas[ri].pts
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var c := Geometry2D.get_closest_point_to_segment(p, a, b)
		var t := a.distance_to(c) / maxf(a.distance_to(b), 0.001)
		var meia := lerpf(meia_em(estradas[ri], i), meia_em(estradas[ri], i + 1), t)
		var d := p.distance_to(c) - meia
		# além da ponta não há pista: a distância conta a partir da linha reta do fim
		if (i == 0 and t <= 0.0) or (i == pts.size() - 2 and t >= 1.0):
			var u := (b - a).normalized()
			var alem := absf((p - c).dot(u))
			var lat := maxf(absf((p - c).dot(u.orthogonal())) - meia, 0.0)
			if alem > 0.001:
				d = Vector2(alem, lat).length()
		if not out.has(ri) or d < out[ri][0]:
			out[ri] = [d, lerpf(pts[i].y, pts[i + 1].y, t), lerpf(_solta(estradas[ri], i), _solta(estradas[ri], i + 1), t)]
	return out

## Altura da superfície da estrada "ri" em p (própria = altura do perfil dela ali).
## Devolve [altura, quanto está dentro de uma estrada mais importante (m; <0 = fora)].
func altura_em(ri: int, p: Vector2, propria: float) -> Array:
	var viz := perto(p)
	var maiores: Array = []
	for j in viz:
		if _ordem[j] < _ordem[ri]:
			maiores.append(j)
	maiores.sort_custom(func(a, b): return _ordem[a] > _ordem[b])
	var y := propria
	var solta: float = viz[ri][2] if viz.has(ri) else 1.0
	var dentro := -INF
	for j in maiores:
		var d: float = viz[j][0]
		y = lerpf(y, viz[j][1], (1.0 - smoothstep(0.0, ZONA, d)) * solta)
		if solta > 0.05:
			dentro = maxf(dentro, -d)
	return [y, dentro]

## Altura da pista (maior prioridade) sob o ponto, até "folga" m fora da borda; INF = nenhuma.
func teto(p: Vector2, folga: float) -> float:
	var viz := perto(p)
	var m := INF
	for j in viz:
		if viz[j][0] <= folga:
			m = minf(m, altura_em(j, p, viz[j][1])[0])
	return m

## Limite do relevo perto da pista: rente até "faixa" m da borda e depois um talude.
func limite(p: Vector2, faixa: float, talude: float) -> float:
	var viz := perto(p)
	var m := INF
	for j in viz:
		if viz[j][0] < ZONA + 0.5:
			m = minf(m, float(altura_em(j, p, viz[j][1])[0]) + maxf(viz[j][0] - faixa, 0.0) * talude)
	return m

# ------------------------------------------------------------ malhas
class Setor extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	func ponto(p: Vector3, nrm: Vector3, u: Vector2, cor: Color) -> int:
		v.append(p)
		n.append(nrm)
		uv.append(u)
		c.append(cor)
		return v.size() - 1
	func quad(a: int, b: int, d: int, e: int) -> void:
		idx.append_array([a, d, b, b, d, e])
	func arrays() -> Array:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = idx
		return arr

static func setor_de(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x + L.MAP_SIZE * 0.5) / L.CHUNK_SIZE), 0, L.CHUNKS - 1),
		clampi(int((p.y + L.MAP_SIZE * 0.5) / L.CHUNK_SIZE), 0, L.CHUNKS - 1))

static func tangente(pts: PackedVector3Array, i: int) -> Vector2:
	var p := Vector2(pts[i].x, pts[i].z)
	var out := Vector2.ZERO
	if i > 0:
		out += (p - Vector2(pts[i - 1].x, pts[i - 1].z)).normalized()
	if i < pts.size() - 1:
		out += (Vector2(pts[i + 1].x, pts[i + 1].z) - p).normalized()
	return out.normalized()

## Tangente da estrada; ponta colada em outra (mesma seção nas duas) usa a tangente comum.
func tan_em(est: Dictionary, i: int) -> Vector2:
	if i == 0 and est.has("tan_ini"):
		return est.tan_ini
	if i == (est.pts as PackedVector3Array).size() - 1 and est.has("tan_fim"):
		return est.tan_fim
	return tangente(est.pts, i)

## Uma seção da estrada: colunas da pista e os dois acostamentos.
## {cols: [Vector3], dentro: [m], ae: Vector3, ad: Vector3, colunas}
func _secao(ri: int, i: int, colunas: int) -> Dictionary:
	var est: Dictionary = estradas[ri]
	var pts: PackedVector3Array = est.pts
	var c := Vector2(pts[i].x, pts[i].z)
	var lado := tan_em(est, i).orthogonal() * -1.0      # direita: (-dz, dx)
	var meia := meia_em(est, i)
	var cols := PackedVector3Array()
	var dentro := PackedFloat32Array()
	for k in colunas + 1:
		var p := c + lado * meia * (-1.0 + 2.0 * k / colunas)
		var r := altura_em(ri, p, pts[i].y)
		# dentro da pista principal a secundária mergulha 3 cm (a principal fica por cima);
		# na linha da borda as duas estão na mesma altura
		cols.append(Vector3(p.x, float(r[0]) - clampf((float(r[1]) - 0.3) * 0.04, 0.0, 0.03), p.y))
		dentro.append(r[1])
	return {"cols": cols, "dentro": dentro, "ae": _acost(cols[0], -lado), "ad": _acost(cols[colunas], lado), "meia": meia}

## Ponto externo do acostamento: afasta até a rampa ficar suave e termina enterrado.
func _acost(borda: Vector3, fora: Vector2) -> Vector3:
	var larg := ACOST_MIN
	var y := 0.0
	while true:
		var p := Vector2(borda.x, borda.z) + fora * larg
		y = minf(borda.y - 0.22, float(relevo.call(p.x, p.y)) - ENTERRA)
		if borda.y - y <= larg * ACOST_INCL or larg >= 5.0:
			return Vector3(p.x, y, p.y)
		larg += 0.6
	return borda

func _normal(pts: PackedVector3Array, i: int) -> Vector3:
	var a := pts[maxi(i - 1, 0)]
	var b := pts[mini(i + 1, pts.size() - 1)]
	if a.y < -20.0 or b.y < -20.0:
		return Vector3.UP
	var t := (b - a).normalized()
	var l := Vector3(-t.z, 0, t.x).normalized()
	var n := l.cross(t)
	return (n if n.y > 0.0 else -n).normalized()

## Vector2i (setor) -> Setor. longe: só a pista, pontos espaçados, levantada "sobe" metros.
func gerar(longe := false, sobe := 0.0) -> Dictionary:
	var out := {}
	for ri in estradas.size():
		_gerar_estrada(ri, out, longe, sobe)
	return out

func _perto_de_maior(ri: int, i: int) -> bool:
	var est: Dictionary = estradas[ri]
	var p: Vector3 = est.pts[i]
	var viz := perto(Vector2(p.x, p.z))
	for j in viz:
		if _ordem[j] < _ordem[ri] and viz[j][0] < meia_em(est, i) + ZONA:
			return true
	return false

func _gerar_estrada(ri: int, out: Dictionary, longe: bool, sobe: float) -> void:
	var est: Dictionary = estradas[ri]
	var pts: PackedVector3Array = est.pts
	var asf := Color(1, 0, 0) if est.kind == "asfalto" else Color(0, 0, 0)
	var dist := 0.0
	var ant := {}
	var ant_i := -1
	var ant_d := 0.0
	var acum := 0.0
	for i in pts.size():
		if i > 0:
			dist += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
		if pts[i].y < -20.0:
			ant = {}
			continue
		if longe and not ant.is_empty() and i < pts.size() - 1 and pts[i + 1].y > -20.0 and dist - ant_d < 7.0:
			continue
		var juncao := not longe and _perto_de_maior(ri, i)
		# mesmas colunas nas duas seções do trecho: junção usa 8, reta usa 1
		var sec := _secao(ri, i, 8 if not longe else 1)
		sec["juncao"] = juncao
		sec["normal"] = _normal(pts, i)
		if not ant.is_empty() and dist - ant_d > 0.01:
			_trecho(ant, sec, ant_d, dist, asf, out, longe, sobe)
		if not longe:
			if ant.is_empty() and not (i == 0 and est.has("tan_ini")):
				_tampa(sec, -tangente(pts, i), asf, out)
			if (i == pts.size() - 1 and not est.has("tan_fim")) or (i < pts.size() - 1 and pts[i + 1].y < -20.0):
				_tampa(sec, tangente(pts, i), asf, out)
		ant = sec
		ant_i = i
		ant_d = dist
	# rampas das calçadas das pontes
	if not longe:
		for r in est.get("rampas", []):
			_rampa(r, out)

func _setor(out: Dictionary, p: Vector3) -> Setor:
	var k := setor_de(Vector2(p.x, p.z))
	if not out.has(k):
		out[k] = Setor.new()
	return out[k]

func _trecho(a: Dictionary, b: Dictionary, da: float, db: float, asf: Color, out: Dictionary, longe: bool, sobe: float) -> void:
	var ca: PackedVector3Array = a.cols
	var cb: PackedVector3Array = b.cols
	var m := ca.size() - 1
	var st := _setor(out, (ca[0] + ca[m] + cb[0] + cb[m]) * 0.25)
	var up := Vector3(0, sobe, 0)
	var na: Vector3 = a.normal
	var nb: Vector3 = b.normal
	# reta: basta 1 quadrilátero de lado a lado; junção: 8 colunas (a altura muda de lado a lado)
	var passo := 1 if (a.get("juncao", false) or b.get("juncao", false)) else m
	var k := 0
	while k < m:
		var k2 := k + passo
		if not (a.dentro[k] > 0.6 and a.dentro[k2] > 0.6 and b.dentro[k] > 0.6 and b.dentro[k2] > 0.6):
			var ua := -1.0 + 2.0 * k / m
			var ub := -1.0 + 2.0 * k2 / m
			st.quad(st.ponto(ca[k] + up, na, Vector2(ua, da), asf), st.ponto(ca[k2] + up, na, Vector2(ub, da), asf),
				st.ponto(cb[k] + up, nb, Vector2(ua, db), asf), st.ponto(cb[k2] + up, nb, Vector2(ub, db), asf))
		k = k2
	if longe:
		return
	var cor := Color(asf.r, 1, 0)
	if not (a.dentro[0] > 1.5 and b.dentro[0] > 1.5):
		st.quad(st.ponto(a.ae, na, Vector2(1, da), cor), st.ponto(ca[0], na, Vector2(0, da), cor),
			st.ponto(b.ae, nb, Vector2(1, db), cor), st.ponto(cb[0], nb, Vector2(0, db), cor))
	if not (a.dentro[m] > 1.5 and b.dentro[m] > 1.5):
		st.quad(st.ponto(ca[m], na, Vector2(0, da), cor), st.ponto(a.ad, na, Vector2(1, da), cor),
			st.ponto(cb[m], nb, Vector2(0, db), cor), st.ponto(b.ad, nb, Vector2(1, db), cor))

## Ponta da estrada: desce para o chão como o acostamento (sem parede no fim).
func _tampa(s: Dictionary, para_fora: Vector2, asf: Color, out: Dictionary) -> void:
	var cols: PackedVector3Array = s.cols
	var m := cols.size() - 1
	if s.dentro[0] > 0.6 and s.dentro[m] > 0.6:
		return
	var st := _setor(out, cols[m / 2])
	var cor := Color(asf.r, 1, 0)
	var n: Vector3 = s.normal
	var topo := [s.ae, cols[0], cols[m / 2], cols[m], s.ad]
	var fora: Array = []
	for p in topo:
		var q := _acost(p, para_fora)
		fora.append(q)
	for k in 4:
		var ids := [st.ponto(topo[k], n, Vector2(0, 0), cor), st.ponto(topo[k + 1], n, Vector2(0, 1), cor),
			st.ponto(fora[k], n, Vector2(1, 0), cor), st.ponto(fora[k + 1], n, Vector2(1, 1), cor)]
		if (topo[k + 1] - topo[k]).cross(fora[k] - topo[k]).y > 0.0:
			st.quad(ids[1], ids[0], ids[3], ids[2])
		else:
			st.quad(ids[0], ids[1], ids[2], ids[3])

## Rebaixo da calçada da ponte: [base esq, base dir, topo esq, topo dir].
func _rampa(r: Array, out: Dictionary) -> void:
	var st := _setor(out, r[0])
	var cor := Color(0, 0, 1)
	var n := ((r[1] - r[0]) as Vector3).cross(r[2] - r[0]).normalized()
	if n.y < 0.0:
		n = -n
	var ids := []
	for k in 4:
		ids.append(st.ponto(r[k], n, Vector2(k % 2, k / 2), cor))
	if ((r[1] - r[0]) as Vector3).cross(r[2] - r[0]).y > 0.0:
		st.quad(ids[1], ids[0], ids[3], ids[2])
	else:
		st.quad(ids[0], ids[1], ids[2], ids[3])
