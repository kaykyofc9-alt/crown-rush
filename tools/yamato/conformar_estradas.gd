extends Node
## Conforma TODAS as estradas ao terreno e às construções, medindo a física de verdade.
##  1) eixo suavizado (curvas sem quina) e perfil de altura suave, amostrado a cada 1 m
##  2) emendas na altura certa: piso de cidade/pátio, tabuleiro de ponte e outras estradas
##  3) relevo ajustado só na faixa da pista e margens (nunca acima do asfalto)
##  4) largura afunila na ponte e a calçada dela ganha rebaixo nas duas pontas
##  5) regrava estradas.dat, alturas.bin, malhas (perto/longe) e colisão do asfalto;
##     vegetação, enfeites, carros e loot da faixa acompanham o chão
## Não mexe em pontes, construções nem no traçado. Pode rodar de novo: parte do que está salvo.
## Uso: godot --headless --path . res://tools/yamato/conformar_estradas.tscn [-- --seco]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const ME := preload("res://tools/yamato/malha_estradas.gd")
const Relevo := preload("res://tools/yamato/gerar_relevo.gd")
const MK := preload("res://scripts/yamato/kit/materiais_kit.gd")
const DIR := "res://maps/yamato/"
const FOLGA := 0.07         # asfalto acima do terreno no eixo (m)
const SIGMA := 7.0          # suavização do perfil (m)
const ALCANCE := 34.0       # rampa de ajuste antes/depois de cada emenda (m)
const RAMPA := 0.34         # inclinação máxima ao chegar numa emenda
const INCL := 16.0          # distância em que a inclinação da emenda se acomoda (m)
const TALUDE := 0.75        # corte do barranco além da faixa
## [ponto do eixo, deslocamento, raio]: Porto (calçada do armazém estava no meio da pista)
const DESVIOS := [[Vector2(-906.9, 99.2), Vector2(-4.5, 1.8), 15.0]]
const CURVA := 5.0          # arredondamento das quinas do traçado (m)
const FAIXA := 5.7          # vértices do relevo ajustados até aqui da borda (diagonal da célula)

var n := L.GRID + 1
var h := PackedFloat32Array()
var h0 := PackedFloat32Array()
var rio := PackedFloat32Array()
var estradas: Array = []
var pontes: Array = []
var espaco: PhysicsDirectSpaceState3D
var q := PhysicsRayQueryParameters3D.new()
var relevo_no: StaticBody3D
var me = ME.new()
var densas: Array = []       # por estrada: {p: PackedVector2Array, y, fixo, piso, ponte}

func _ready() -> void:
	var seco := "--seco" in OS.get_cmdline_user_args()
	var ilha := YamatoMap.new()
	add_child(ilha)
	ilha.build(MatchConfig.new(), 7, 0)
	h = ilha._h.duplicate()
	h0 = h.duplicate()
	rio = FileAccess.get_file_as_bytes(DIR + "rio_nivel.bin").to_float32_array()
	relevo_no = ilha.get_node("Relevo")
	for i in range(relevo_no.get_child_count() - 1, 0, -1):
		relevo_no.get_child(i).free()        # tira o asfalto antigo: sobra relevo + construções
	for arq in DirAccess.get_files_at(DIR + "colisao"):
		if arq.begins_with("s_") and arq.ends_with(".res"):
			var b := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = load(DIR + "colisao/" + arq)
			b.add_child(cs)
			add_child(b)
	for i in 3:
		await get_tree().physics_frame
	espaco = ilha.get_world_3d().direct_space_state
	q.collision_mask = Actor.LAYER_WORLD
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	estradas = e.estradas
	pontes = e.pontes
	_unir()
	me.preparar(estradas, altura)
	var ordem := range(estradas.size())
	ordem.sort_custom(func(a, b): return me.prioridade(a) < me.prioridade(b))
	densas.resize(estradas.size())
	for i in ordem:
		_densa(i)
	# das principais para as secundárias: cada uma se ajusta às que já têm altura final
	for i in ordem:
		_perfil(i)
		_gravar_pontos(i)
	_separar_caudas()
	me.preparar(estradas, altura)
	ordem = range(estradas.size())
	for i in ordem:
		_rampas_ponte(i)
	_terreno()
	print('  %s %d ms' % ['_terreno', Time.get_ticks_msec()])
	if seco:
		print("CONFORMAR_FIM seco")
		get_tree().quit()
		return
	_acompanhar()
	print('  %s %d ms' % ['_acompanhar', Time.get_ticks_msec()])
	_mascara()
	print('  %s %d ms' % ['_mascara', Time.get_ticks_msec()])
	_salvar()
	print('  %s %d ms' % ['_salvar', Time.get_ticks_msec()])
	_faixas_sem_colisao()
	print('  %s %d ms' % ['_faixas_sem_colisao', Time.get_ticks_msec()])
	print("CONFORMAR_FIM")
	get_tree().quit()

# ------------------------------------------------------------ medidas
func altura(x: float, z: float) -> float:
	return _alt(h, x, z)

func _alt(hh: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := hh[j * n + i]
	var h10 := hh[j * n + i + 1]
	var h01 := hh[(j + 1) * n + i]
	var h11 := hh[(j + 1) * n + i + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

## Topo de construção (piso, tabuleiro) no ponto, perto da altura "ref"; -INF se só há relevo.
func piso(p: Vector2, ref: float) -> float:
	q.from = Vector3(p.x, ref + 1.6, p.y)
	q.to = Vector3(p.x, ref - 2.5, p.y)
	var r := espaco.intersect_ray(q)
	if r.is_empty() or r.collider == relevo_no or (r.normal as Vector3).y < 0.85:
		return -INF
	return (r.position as Vector3).y

func _obra(p: Vector2, ref: float) -> bool:
	for o in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		if piso(p + o, ref) > -INF:
			return true
	return false

func molhado(x: float, z: float) -> bool:
	var ix := clampi(roundi((x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((z + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var k := iz * n + ix
	return (rio[k] > -100.0 and h0[k] < rio[k] + 0.2) or h0[k] < 0.4

func ponte_em(p: Vector2, folga := 0.0) -> Array:
	for pt in pontes:
		var a := Vector2(pt.a.x, pt.a.z)
		var b := Vector2(pt.b.x, pt.b.z)
		var u := (b - a).normalized()
		var s := (p - a).dot(u)
		var c := a.distance_to(b)
		if s > -0.6 - folga and s < c + 0.6 + folga and absf((p - a).dot(u.orthogonal())) < float(pt.width) * 0.5 + 2.0:
			return [pt, s, c]
	return []

# ------------------------------------------------------------ 0) pedaços da mesma rodovia
## Estradas do mesmo tipo que se encontram ponta com ponta viram uma só: sem emenda, não há
## degrau. A largura muda aos poucos de um pedaço para o outro ("larguras").
func _unir() -> void:
	for i in range(estradas.size() - 1, -1, -1):       # cauda separada numa rodada anterior
		if estradas[i].has("cauda_de"):
			var dono: Dictionary = estradas[estradas[i].cauda_de]
			var c: PackedVector3Array = estradas[i].pts
			dono.pts = dono.pts + c.slice(1)
			dono.larguras = _larguras_de(dono, dono.pts.size() - c.size() + 1) + (estradas[i].larguras as PackedFloat32Array).slice(1)
			dono.erase("tan_fim")
			estradas.remove_at(i)
	var mudou := true
	while mudou:
		mudou = false
		for a in estradas.size():
			for b in range(a + 1, estradas.size()):
				var ea: Dictionary = estradas[a]
				var eb: Dictionary = estradas[b]
				if ea.kind != eb.kind or mudou:
					continue
				for inv_a in [false, true]:
					for inv_b in [false, true]:
						var pa: PackedVector3Array = ea.pts.duplicate()
						var pb: PackedVector3Array = eb.pts.duplicate()
						if inv_a:
							pa.reverse()
						if inv_b:
							pb.reverse()
						if mudou or Vector2(pa[-1].x, pa[-1].z).distance_to(Vector2(pb[0].x, pb[0].z)) > 5.0:
							continue
						var u := Vector2(pa[-1].x - pa[-3].x, pa[-1].z - pa[-3].z).normalized()
						var v := Vector2(pb[2].x - pb[0].x, pb[2].z - pb[0].z).normalized()
						if u.dot(v) < 0.1:
							continue
						var wa := _larguras(ea, inv_a)
						var wb := _larguras(eb, inv_b)
						print("UNIR E%d + E%d em (%.0f, %.0f)" % [a, b, pb[0].x, pb[0].z])
						estradas[a] = {"pts": pa + pb, "width": maxf(ea.width, eb.width), "kind": ea.kind, "nivel": 0.0, "larguras": wa + wb}
						mudou = true
				if mudou:
					estradas.remove_at(b)
					break
			if mudou:
				break

	# anel que começa no próprio meio: vira de lado (a cauda é sempre o fim)
	for est in estradas:
		var p: PackedVector3Array = est.pts
		var v := Vector2(p[0].x, p[0].z)
		for i in range(60, p.size()):
			if Vector2(p[i].x, p[i].z).distance_to(v) < float(est.width) * 0.5 and i < p.size() - 60:
				var w := _larguras(est, true)
				p.reverse()
				est.pts = p
				est["larguras"] = w
				break

func _larguras_de(est: Dictionary, quantos: int) -> PackedFloat32Array:
	if est.has("larguras"):
		return est.larguras
	var w := PackedFloat32Array()
	w.resize(quantos)
	w.fill(est.width)
	return w

func _larguras(est: Dictionary, inverter: bool) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	for i in (est.pts as PackedVector3Array).size():
		w.append(me.meia_em(est, i) * 2.0)
	if inverter:
		w.reverse()
	return w

## Estrada que cruza a si mesma (anel): é cortada 90 m antes de cada cruzamento. Os pedaços
## têm a mesma seção no corte, e a junção passa a ser a de duas estradas quaisquer.
func _separar_caudas() -> void:
	for ri in range(densas.size()):
		var d: Dictionary = densas[ri]
		var anterior := ri
		var feito := 0
		for par in d.get("auto", []):
			var est: Dictionary = estradas[anterior]
			var pts: PackedVector3Array = est.pts
			var corte: int = maxi(par[1] - 90, feito + 20)
			feito = corte
			var alvo: Vector2 = d.p[corte]
			var k := 2
			for i in range(2, pts.size() - 2):
				if Vector2(pts[i].x, pts[i].z).distance_to(alvo) < Vector2(pts[k].x, pts[k].z).distance_to(alvo) and pts[i].y > -20.0:
					k = i
			var t: Vector2 = ME.tangente(pts, k)
			var w := _larguras(est, false)
			var so: PackedFloat32Array = est.soltas
			var nova := {"pts": pts.slice(k), "width": est.width, "kind": est.kind, "nivel": 0.0, "conforme": true,
				"cauda_de": anterior, "tan_ini": t, "larguras": w.slice(k), "soltas": so.slice(k)}
			var s := 0.0
			for i in nova.pts.size():
				if i > 0:
					s += Vector2(nova.pts[i].x - nova.pts[i - 1].x, nova.pts[i].z - nova.pts[i - 1].z).length()
				nova.soltas[i] = minf(nova.soltas[i], smoothstep(12.0, 24.0, s))
			est.pts = pts.slice(0, k + 1)
			est["larguras"] = w.slice(0, k + 1)
			est["soltas"] = so.slice(0, k + 1)
			est["tan_fim"] = t
			anterior = estradas.size()
			estradas.append(nova)
			densas.append({"p": PackedVector2Array()})      # o eixo denso inteiro fica com o original
			print("ANEL: E%d continua como E%d a partir de (%.0f, %.0f), antes do cruzamento em (%.0f, %.0f)" % [nova.cauda_de, anterior, pts[k].x, pts[k].z, d.p[par[1]].x, d.p[par[1]].y])

# ------------------------------------------------------------ 1) eixo a cada 1 m
func _densa(ri: int) -> void:
	var est: Dictionary = estradas[ri]
	var pts: PackedVector3Array = est.pts
	var c := PackedVector2Array()
	var wc := PackedFloat32Array()
	var base := _larguras(est, false)
	for i in pts.size():
		var v := Vector2(pts[i].x, pts[i].z)
		if c.is_empty() or c[-1].distance_to(v) > 0.4:
			c.append(v)
			wc.append(base[i])
	var out := PackedVector2Array([c[0]])
	var w := PackedFloat32Array([wc[0]])
	for k in c.size() - 1:
		var p0 := c[maxi(k - 1, 0)]
		var p3 := c[mini(k + 2, c.size() - 1)]
		var seg := c[k].distance_to(c[k + 1])
		var sub := maxi(int(seg / 0.1), 2)
		for s in range(1, sub + 1):
			# Catmull-Rom com tangentes limitadas ao tamanho do trecho (pontos desiguais)
			var t := float(s) / sub
			var m0 := (c[k + 1] - p0).normalized() * seg
			var m1 := (p3 - c[k]).normalized() * seg
			var t2 := t * t
			var t3 := t2 * t
			var v := c[k] * (2 * t3 - 3 * t2 + 1) + m0 * (t3 - 2 * t2 + t) + c[k + 1] * (3 * t2 - 2 * t3) + m1 * (t3 - t2)
			if out[-1].distance_to(v) >= 1.0:
				out.append(v)
				w.append(lerpf(wc[k], wc[k + 1], t))
	if out[-1].distance_to(c[-1]) > 0.35:
		out.append(c[-1])
		w.append(wc[-1])
	var m := out.size()
	# arredonda as quinas do traçado (uma vez só); pontas e pontes ficam onde estão
	if not est.has("conforme"):
		var liso := out.duplicate()
		for k in m:
			var r := mini(int(CURVA * 2.5), mini(k, m - 1 - k))
			var soma := Vector2.ZERO
			var peso := 0.0
			for j in range(k - r, k + r + 1):
				var g := exp(-0.5 * pow((j - k) / CURVA, 2.0))
				soma += out[j] * g
				peso += g
			var solto := 1.0
			for pt in pontes:
				var c0 := Geometry2D.get_closest_point_to_segment(out[k], Vector2(pt.a.x, pt.a.z), Vector2(pt.b.x, pt.b.z))
				solto = minf(solto, smoothstep(6.0, 16.0, c0.distance_to(out[k])))
			liso[k] = out[k].lerp(soma / peso, solto)
		# desvios pontuais: a pista não passa por cima do que já está construído
		for dv in DESVIOS:
			for k in m:
				var s: float = liso[k].distance_to(dv[0])
				if s < dv[2] * 3.0:
					liso[k] += (dv[1] as Vector2) * exp(-0.5 * pow(s / float(dv[2]), 2.0))
		out = liso
	densas[ri] = {"p": out, "w": _suavizar(w, 8.0)}
	# passa por cima dela mesma? [ponto antigo, ponto novo] de cada encontro
	var auto: Array = []
	var k := 150
	while k < m:
		var j := _mais_perto(out, out[k], 0, k - 150)
		if out[j].distance_to(out[k]) < est.width * 0.5:
			var melhor := k
			while k < m and _dist_a(out, out[k], j) < est.width * 0.5:
				if _dist_a(out, out[k], j) < _dist_a(out, out[melhor], j):
					melhor = k
				k += 1
			auto.append([_mais_perto(out, out[melhor], 0, melhor - 150), melhor])
			k += 60
		k += 2
	if not auto.is_empty():
		densas[ri]["auto"] = auto

func _mais_perto(p: PackedVector2Array, v: Vector2, de: int, ate: int) -> int:
	var melhor := de
	var dm := INF
	var i := de
	while i <= ate:
		var dd := p[i].distance_to(v)
		if dd < dm:
			dm = dd
			melhor = i
		i += maxi(int(dd * 0.5) - 1, 1)      # pontos a ~1 m: dá para pular
	return melhor

func _dist_a(p: PackedVector2Array, v: Vector2, j: int) -> float:
	return p[_mais_perto(p, v, maxi(j - 25, 0), mini(j + 25, p.size() - 1))].distance_to(v)

# ------------------------------------------------------------ 2) perfil
func _suavizar(y: PackedFloat32Array, sigma: float) -> PackedFloat32Array:
	var r := int(ceil(sigma * 2.5))
	var out := PackedFloat32Array()
	out.resize(y.size())
	for i in y.size():
		var s := 0.0
		var w := 0.0
		# nas pontas a janela encolhe dos dois lados (não puxa a inclinação)
		var rr := mini(r, mini(i, y.size() - 1 - i))
		for j in range(i - rr, i + rr + 1):
			var k := exp(-0.5 * pow((j - i) / sigma, 2.0))
			s += y[j] * k
			w += k
		out[i] = s / w
	return out

func _perfil(ri: int) -> void:
	var est: Dictionary = estradas[ri]
	var d: Dictionary = densas[ri]
	var p: PackedVector2Array = d.p
	var m := p.size()
	var y := PackedFloat32Array()
	y.resize(m)
	var ponte := PackedByteArray()
	ponte.resize(m)
	for i in m:
		var meia: float = d.w[i] * 0.5
		var t := (p[mini(i + 1, m - 1)] - p[maxi(i - 1, 0)]).normalized().orthogonal()
		y[i] = (altura(p[i].x, p[i].y) * 2.0 + altura(p[i].x + t.x * meia * 0.8, p[i].y + t.y * meia * 0.8) + altura(p[i].x - t.x * meia * 0.8, p[i].y - t.y * meia * 0.8)) * 0.25
		var pe := ponte_em(p[i])
		if not pe.is_empty():
			ponte[i] = 1
			y[i] = lerpf(pe[0].a.y, pe[0].b.y, clampf(pe[1] / pe[2], 0.0, 1.0))
	# rio debaixo da ponte não entra na média: liga as cabeceiras em linha reta (acima)
	y = _suavizar(y, SIGMA)
	for i in m:
		y[i] += FOLGA
	# emendas: alvo por ponto (NAN = livre)
	var alvo := PackedFloat32Array()
	alvo.resize(m)
	alvo.fill(NAN)
	# a) pisos de construção e tabuleiros
	var top := PackedFloat32Array()
	top.resize(m)
	for i in m:
		var ref := y[i]
		var pe := ponte_em(p[i])
		if not pe.is_empty():
			ref = lerpf(pe[0].a.y, pe[0].b.y, clampf(pe[1] / pe[2], 0.0, 1.0))
		top[i] = piso(p[i], ref)
	var i := 0
	var pisos: Array = []
	while i < m:
		if top[i] == -INF:
			i += 1
			continue
		var j := i
		while j + 1 < m and top[j + 1] > -INF and absf(top[j + 1] - top[j]) < 0.16:
			j += 1
		if j - i >= 2:
			pisos.append([i, j])
		i = j + 1
	for r in pisos:
		var a: int = r[0]
		var b: int = r[1]
		# posição exata da borda do piso (a cada 5 cm) para encostar na altura certa
		for k in range(a, b + 1):
			# rente na borda e mergulha 5 cm nos 3 m seguintes: o piso fica por cima
			var fundo := minf(k - a if a > 0 else 99.0, b - k if b < m - 1 else 99.0)
			alvo[k] = top[k] + 0.006 - 0.055 * smoothstep(0.0, 1.0, clampf((fundo - 0.5) / 3.0, 0.0, 1.0))
		if a > 0:
			alvo[a - 1] = top[a] + 0.006 - (top[mini(a + 1, b)] - top[a])
		if b < m - 1:
			alvo[b + 1] = top[b] + 0.006 + (top[b] - top[maxi(b - 1, a)])
	# a2) ponte de OUTRA estrada começando logo ao lado: passa na altura do tabuleiro, em nível
	for pt in pontes:
		var pa := Vector2(pt.a.x, pt.a.z)
		var pb := Vector2(pt.b.x, pt.b.z)
		for ponta in [[pa, (pa - pb).normalized(), pt.a.y], [pb, (pb - pa).normalized(), pt.b.y]]:
			var perto_k := -1
			for k in m:
				var v: Vector2 = p[k] - ponta[0]
				if absf(v.dot((ponta[1] as Vector2).orthogonal())) < 0.8 and v.dot(ponta[1]) > 2.0 and v.dot(ponta[1]) < float(d.w[k]) * 0.5 + 12.0:
					perto_k = k
			if perto_k < 0 or _dono_ponte(pt) == ri or me.prioridade(_dono_ponte(pt)) < me.prioridade(ri):
				continue
			var mw := int(float(pt.width) * 0.5) + 1
			for k in range(maxi(perto_k - mw, 0), mini(perto_k + mw + 1, m)):
				if is_nan(alvo[k]):
					alvo[k] = float(ponta[2]) + 0.5   # sobra uma rampinha de ~8% até o tabuleiro
	# b) estradas mais importantes
	for k in m:
		if not is_nan(alvo[k]):
			continue
		var viz: Dictionary = me.perto(p[k])
		for o in viz:
			if me.prioridade(o) < me.prioridade(ri) and viz[o][0] < 0.5:
				alvo[k] = me.altura_em(o, p[k], viz[o][1])[0]
	# c) ela mesma, nos cruzamentos do anel
	for par in d.get("auto", []):
		for k in range(maxi(par[1] - 25, 0), mini(par[1] + 26, m)):
			var j := _mais_perto(p, p[k], maxi(par[0] - 40, 0), mini(par[0] + 40, m - 1))
			if p[j].distance_to(p[k]) < float(d.w[j]) * 0.5 + 0.5 and is_nan(alvo[k]):
				alvo[k] = y[j]
	# leva o perfil às emendas com rampas suaves
	var esq := PackedInt32Array()
	esq.resize(m)
	var dir := PackedInt32Array()
	dir.resize(m)
	var u := -1
	for k in m:
		if not is_nan(alvo[k]):
			u = k
		esq[k] = u
	u = -1
	for k in range(m - 1, -1, -1):
		if not is_nan(alvo[k]):
			u = k
		dir[k] = u
	var novo := y.duplicate()
	var maior := 0.0
	for k in m:
		if not is_nan(alvo[k]):
			novo[k] = alvo[k]
			maior = maxf(maior, absf(alvo[k] - y[k]))
			continue
		var de := float(k - esq[k]) if esq[k] >= 0 else INF
		var dd := float(dir[k] - k) if dir[k] >= 0 else INF
		# desnível grande ganha rampa mais comprida
		var we := 1.0 - smoothstep(0.0, clampf(absf(alvo[esq[k]] - y[esq[k]]) * 24.0, ALCANCE, 80.0), de) if esq[k] >= 0 else 0.0
		var wd := 1.0 - smoothstep(0.0, clampf(absf(alvo[dir[k]] - y[dir[k]]) * 24.0, ALCANCE, 80.0), dd) if dir[k] >= 0 else 0.0
		if we <= 0.0 and wd <= 0.0:
			continue
		var ie := we / de
		var idd := wd / dd
		# casa a altura E a inclinação da emenda (sem quina na entrada da junção)
		var ce := 0.0
		if esq[k] >= 0:
			var a: int = esq[k]
			var s_fixa := alvo[a] - alvo[a - 1] if a > 0 and not is_nan(alvo[a - 1]) else 0.0
			ce = alvo[a] - y[a] + clampf(s_fixa - (y[mini(a + 2, m - 1)] - y[a]) * 0.5, -0.6, 0.6) * de * (1.0 - smoothstep(0.0, INCL, de))
		var cd := 0.0
		if dir[k] >= 0:
			var a: int = dir[k]
			var s_fixa := alvo[a] - alvo[a + 1] if a < m - 1 and not is_nan(alvo[a + 1]) else 0.0
			cd = alvo[a] - y[a] + clampf(s_fixa - (y[maxi(a - 2, 0)] - y[a]) * 0.5, -0.6, 0.6) * dd * (1.0 - smoothstep(0.0, INCL, dd))
		novo[k] = y[k] + (ce * ie + cd * idd) / (ie + idd) * maxf(we, wd)
	# perto das emendas a rampa não passa de RAMPA (só corta, nunca aterra)
	for volta in 2:
		for q0 in range(1, m):
			var k := q0 if volta == 0 else m - 1 - q0
			var v := k - 1 if volta == 0 else k + 1
			var de := mini(k - esq[k] if esq[k] >= 0 else 999, dir[k] - k if dir[k] >= 0 else 999)
			if is_nan(alvo[k]) and de < 80:
				novo[k] = minf(novo[k], novo[v] + RAMPA * p[k].distance_to(p[v]))
	# tira a quina das emendas sem mexer nelas
	for passe in 3:
		var s := _suavizar(novo, 2.0)
		for k in m:
			if is_nan(alvo[k]):
				var perto_fixo := mini(k - esq[k] if esq[k] >= 0 else 99, dir[k] - k if dir[k] >= 0 else 99)
				novo[k] = lerpf(novo[k], s[k], clampf((perto_fixo) / 3.0, 0.0, 1.0))
	d["y"] = novo
	d["ponte"] = ponte
	d["alvo"] = alvo
	d["pisos"] = pisos
	var gmax := 0.0
	var gp := 0
	for k in m - 1:
		var g := absf(novo[k + 1] - novo[k]) / maxf(p[k].distance_to(p[k + 1]), 0.3)
		if g > gmax and ponte[k] == 0:
			gmax = g
			gp = k
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perfil=") and ri == int(a.split("=")[1].split(",")[0]):
			var w := a.split("=")[1].split(",")
			for k in m:
				if p[k].distance_to(Vector2(float(w[1]), float(w[2]))) < 55.0:
					print("  k=%d (%.0f, %.0f) chão=%.2f suave=%.2f final=%.2f %s" % [k, p[k].x, p[k].y, altura(p[k].x, p[k].y), y[k], novo[k], "" if is_nan(alvo[k]) else "ALVO"])
	print("E%d %s: %d m, %d pisos/pontes, maior ajuste de emenda %.2f m, inclinação máx %.0f%% em (%.0f, %.0f)" % [ri, est.kind, m, pisos.size(), maior, gmax * 100.0, p[gp].x, p[gp].y])

## Pontos salvos: só os necessários (erro de até 4 mm na altura e 3 cm no traçado),
## no máx. 6 m entre eles; junções e emendas a cada ~1 m.
func _gravar_pontos(ri: int) -> void:
	var est: Dictionary = estradas[ri]
	var d: Dictionary = densas[ri]
	var p: PackedVector2Array = d.p
	var y: PackedFloat32Array = d.y
	var m := p.size()
	var fino := PackedByteArray()
	fino.resize(m)
	for par in d.get("auto", []):
		for j in range(maxi(par[1] - 30, 0), mini(par[1] + 31, m)):
			fino[j] = 1
		for j in range(maxi(par[0] - 25, 0), mini(par[0] + 26, m)):
			fino[j] = 1
	for k in m:
		if not is_nan(d.alvo[k]):
			for j in range(maxi(k - 4, 0), mini(k + 5, m)):
				fino[j] = 1
		var viz: Dictionary = me.perto(p[k])
		for o in viz:
			if me.prioridade(o) < me.prioridade(ri) and viz[o][0] < float(est.width) * 0.5 + ME.ZONA:
				fino[k] = 1
	var pts := PackedVector3Array()
	var larg := PackedFloat32Array()
	var soltas := PackedFloat32Array()
	var k := 0
	while true:
		# debaixo do tabuleiro (3 m para dentro): marca de "sem pista"
		var some := false
		var pe := ponte_em(p[k])
		if not pe.is_empty() and pe[1] > 3.0 and pe[1] < pe[2] - 3.0:
			some = true
		pts.append(Vector3(p[k].x, y[k] - (50.0 if some else 0.0), p[k].y))
		larg.append(_largura(p[k], d.w[k]))
		var preso := 99
		for r in d.pisos:
			preso = mini(preso, maxi(maxi(int(r[0]) - k, k - int(r[1])), 0))
		soltas.append(smoothstep(0.5, 5.0, preso))
		if k >= m - 1:
			break
		var f := k + 1
		while f + 1 < m and f - k < 6 and not fino[k] and not fino[f] and not fino[f + 1] and ponte_em(p[f + 1], 20.0).is_empty():
			var ok := true
			for j in range(k + 1, f + 1):
				var t := float(j - k) / (f + 1 - k)
				if absf(lerpf(y[k], y[f + 1], t) - y[j]) > 0.004 or Geometry2D.get_closest_point_to_segment(p[j], p[k], p[f + 1]).distance_to(p[j]) > 0.03:
					ok = false
					break
			if not ok:
				break
			f += 1
		k = f
	est.pts = pts
	est["conforme"] = true
	est["soltas"] = soltas
	est.erase("larguras")
	var muda := false
	for w in larg:
		if absf(w - est.width) > 0.01:
			muda = true
	if muda:
		est["larguras"] = larg
	me.indexar()

func _dono_ponte(pt: Dictionary) -> int:
	var meio := Vector2(pt.a.x + pt.b.x, pt.a.z + pt.b.z) * 0.5
	var melhor := INF
	var dono := -1
	for j in estradas.size():
		for v in densas[j].p:
			var dd: float = (v as Vector2).distance_squared_to(meio)
			if dd < melhor:
				melhor = dd
				dono = j
	return dono

## A pista afunila até a largura do tabuleiro nos 18 m antes da ponte.
func _largura(p: Vector2, base: float) -> float:
	var w := base
	for pt in pontes:
		if float(pt.width) >= base:
			continue
		var a := Vector2(pt.a.x, pt.a.z)
		var b := Vector2(pt.b.x, pt.b.z)
		var u := (b - a).normalized()
		var s := (p - a).dot(u)
		if absf((p - a).dot(u.orthogonal())) > float(pt.width) or s < -25.0 or s > a.distance_to(b) + 25.0:
			continue
		var fora := maxf(-s, s - a.distance_to(b))
		w = minf(w, lerpf(float(pt.width), base, smoothstep(3.0, 18.0, fora)))
	return w

## Rebaixo nas pontas das calçadas da ponte (1,8 m de rampa do asfalto até a calçada).
func _rampas_ponte(ri: int) -> void:
	var est: Dictionary = estradas[ri]
	est.erase("rampas")
	var lista: Array = []
	for pt in pontes:
		var a := Vector2(pt.a.x, pt.a.z)
		var b := Vector2(pt.b.x, pt.b.z)
		if _dono_ponte(pt) != ri:
			continue
		var u := (b - a).normalized()
		for ponta in [[a, -u, pt.a.y], [b, u, pt.b.y]]:
			var fora: Vector2 = ponta[1]
			for sg in [1.0, -1.0]:
				var l: Vector2 = u.orthogonal() * sg
				var dentro_b: Vector2 = ponta[0] + fora * 0.6 + l * (float(pt.width) * 0.5 - 0.02)
				var fora_b: Vector2 = dentro_b + l * 1.34
				var topo := piso(dentro_b.lerp(fora_b, 0.5) - fora * 0.25, float(ponta[2]))
				if topo == -INF:
					continue
				var pe := [dentro_b + fora * 1.8, fora_b + fora * 1.8]
				var r := []
				for v: Vector2 in pe:
					var chao := maxf(altura(v.x, v.y), me.teto(v, 3.0) if me.teto(v, 3.0) < INF else -INF)
					r.append(Vector3(v.x, chao - 0.05, v.y))
				r.append(Vector3(dentro_b.x, topo + 0.004, dentro_b.y))
				r.append(Vector3(fora_b.x, topo + 0.004, fora_b.y))
				lista.append(r)
	if not lista.is_empty():
		est["rampas"] = lista
		print("E%d: %d rebaixos de calçada em ponte" % [ri, lista.size()])

# ------------------------------------------------------------ 3) relevo
func _terreno() -> void:
	var baixou := 0
	var subiu := 0
	var pior := 0.0
	var onde := Vector2.ZERO
	var alvo := {}
	for ri in estradas.size():
		var p: PackedVector2Array = densas[ri].p
		var alc: float = estradas[ri].width * 0.5 + ME.ZONA
		for v in p:
			for iz in range(int((v.y - alc + L.MAP_SIZE * 0.5) / L.CELL), int((v.y + alc + L.MAP_SIZE * 0.5) / L.CELL) + 2):
				for ix in range(int((v.x - alc + L.MAP_SIZE * 0.5) / L.CELL), int((v.x + alc + L.MAP_SIZE * 0.5) / L.CELL) + 2):
					if ix >= 0 and iz >= 0 and ix < n and iz < n:
						alvo[iz * n + ix] = true
	for kk in alvo:
		var x: float = -L.MAP_SIZE * 0.5 + (kk % n) * L.CELL
		var z: float = -L.MAP_SIZE * 0.5 + (kk / n) * L.CELL
		var t: float = me.limite(Vector2(x, z), FAIXA, TALUDE)
		if t == INF:
			continue
		var velho := h[kk]
		# talude: não cava ao pé de construção
		if me.teto(Vector2(x, z), FAIXA) == INF and (velho <= t or _obra(Vector2(x, z), velho)):
			continue
		if velho > t - FOLGA + 0.01:
			h[kk] = t - FOLGA
			baixou += 1
		elif velho < t - 0.32 and me.teto(Vector2(x, z), 1.5) < INF and not molhado(x, z) and ponte_em(Vector2(x, z), 3.0).is_empty():
			h[kk] = t - 0.25
			subiu += 1
		if absf(h[kk] - velho) > pior:
			pior = absf(h[kk] - velho)
			onde = Vector2(x, z)
	# confere a pista inteira: onde o triângulo do relevo ainda encosta, baixa a célula
	var ajustes := 0
	for volta in 25:
		var ruins := 0
		for ri in estradas.size():
			var est: Dictionary = estradas[ri]
			var pts: PackedVector3Array = est.pts
			for i in pts.size() - 1:
				if pts[i].y < -20.0 or pts[i + 1].y < -20.0:
					continue
				var a := Vector2(pts[i].x, pts[i].z)
				var b := Vector2(pts[i + 1].x, pts[i + 1].z)
				var c := a.distance_to(b)
				var lado := (b - a).normalized().orthogonal()
				var passos := maxi(int(c / 0.8), 1)
				for s in passos:
					var t := float(s) / passos
					var meia: float = me.meia_em(est, i) + 0.15
					for l in [-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0]:
						var v: Vector2 = a.lerp(b, t) + lado * meia * l
						var pista: float = me.altura_em(ri, v, lerpf(pts[i].y, pts[i + 1].y, t))[0]
						var sobra := altura(v.x, v.y) - (pista - 0.045)
						if sobra > 0.0:
							ruins += 1
							_baixar(v, sobra + 0.004)
		ajustes += ruins
		if ruins == 0:
			break
	print("RELEVO baixados=%d subidos=%d ajustes finos=%d maior mudança=%.2f m em %s" % [baixou, subiu, ajustes, pior, str(onde.round())])

func _baixar(v: Vector2, quanto: float) -> void:
	var fx := (v.x + L.MAP_SIZE * 0.5) / L.CELL
	var fz := (v.y + L.MAP_SIZE * 0.5) / L.CELL
	var i := int(fx)
	var j := int(fz)
	var tri := [j * n + i, j * n + i + 1, (j + 1) * n + i] if (fx - i) + (fz - j) <= 1.0 else [(j + 1) * n + i + 1, j * n + i + 1, (j + 1) * n + i]
	for k in tri:
		h[k] -= quanto

# ------------------------------------------------------------ 5) o que está em cima do chão
func _mudou(x: float, z: float) -> float:
	return altura(x, z) - _alt(h0, x, z)

func _acompanhar() -> void:
	var veg: Dictionary = FileAccess.open(DIR + "vegetacao.dat", FileAccess.READ).get_var()
	var mexidos := 0
	for esp in veg:
		var arr: PackedFloat32Array = veg[esp]
		for i in range(0, arr.size(), 6):
			var dy := _mudou(arr[i], arr[i + 2])
			if absf(dy) > 0.005:
				arr[i + 1] += dy
				mexidos += 1
		veg[esp] = _fora_da_pista(arr, esp)
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	for esp in d.decor:
		var arr: PackedFloat32Array = d.decor[esp]
		for i in range(0, arr.size(), 6):
			var dy := _mudou(arr[i], arr[i + 2])
			if absf(dy) > 0.005 and absf(arr[i + 1] - _alt(h0, arr[i], arr[i + 2])) < 1.0:
				arr[i + 1] += dy
				mexidos += 1
		d.decor[esp] = _fora_da_pista(arr, esp)
	var carros: PackedFloat32Array = d.get("carros", PackedFloat32Array())
	for i in range(0, carros.size(), 7):
		var v := Vector2(carros[i], carros[i + 2])
		if absf(carros[i + 1] - _alt(h0, v.x, v.y)) > 1.5:
			continue
		# carro parado sobre a pista: assenta no asfalto novo
		var t: float = me.teto(v, 0.0)
		carros[i + 1] = t if t < INF else carros[i + 1] + _mudou(v.x, v.y)
	d["carros"] = carros
	var loot = d.loot
	for i in loot.size():
		var p: Vector3 = loot[i]
		if absf(p.y - _alt(h0, p.x, p.z)) < 1.2:
			p.y += _mudou(p.x, p.z)
			loot[i] = p
	d.loot = loot
	FileAccess.open(DIR + "vegetacao.dat", FileAccess.WRITE).store_var(veg)
	FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE).store_var(d)
	print("ACOMPANHAR itens reassentados=%d" % mexidos)

## Tira planta/enfeite que ficou dentro da pista (só onde o traçado andou de lugar).
func _fora_da_pista(arr: PackedFloat32Array, esp) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(0, arr.size(), 6):
		var t: float = me.teto(Vector2(arr[i], arr[i + 2]), 0.3)
		if t < INF and absf(arr[i + 1] - t) < 1.5 and ponte_em(Vector2(arr[i], arr[i + 2])).is_empty():
			print("  tirado da pista: %s em (%.0f, %.0f)" % [esp, arr[i], arr[i + 2]])
			continue
		out.append_array(arr.slice(i, i + 6))
	return out

## Máscara da pista (grama não nasce nela): acrescenta a faixa nova, não apaga nada.
func _mascara() -> void:
	var m := FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	var mudou := 0
	var vistas := {}
	for est in estradas:
		for p in est.pts:
			var cx := int((p.x + L.MAP_SIZE * 0.5) / L.CELL)
			var cz := int((p.z + L.MAP_SIZE * 0.5) / L.CELL)
			for iz in range(maxi(cz - 3, 0), mini(cz + 5, n)):
				for ix in range(maxi(cx - 3, 0), mini(cx + 5, n)):
					vistas[iz * n + ix] = true
	for k in vistas:
		var viz: Dictionary = me.perto(Vector2(-L.MAP_SIZE * 0.5 + (k % n) * L.CELL, -L.MAP_SIZE * 0.5 + (k / n) * L.CELL))
		for ri in viz:
			var v := int((1.0 - smoothstep(-1.0, 2.5, viz[ri][0])) * (255 if estradas[ri].kind == "asfalto" else 128))
			if v > m[k]:
				m[k] = v
				mudou += 1
	FileAccess.open(DIR + "estrada_mascara.bin", FileAccess.WRITE).store_buffer(m)
	print("MÁSCARA células acrescentadas=%d" % mudou)

## As faixas pintadas de pontes e cidades são caixinhas de 1 a 2 cm: não podem ter colisão.
func _faixas_sem_colisao() -> void:
	var cor: Color = MK.C.faixa
	var total := 0
	for arq in DirAccess.get_files_at(DIR + "colisao"):
		if not arq.begins_with("s_") or not arq.ends_with(".res"):
			continue
		var malha := DIR + "construcoes/" + arq.replace("s_", "n_")
		if not ResourceLoader.exists(malha):
			continue
		var m: Mesh = load(malha)
		var pintadas := {}
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			if a[Mesh.ARRAY_COLOR] == null or a[Mesh.ARRAY_INDEX] == null:
				continue
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for i in range(0, ix.size(), 3):
				var q := c[ix[i]]
				if absf(q.r - cor.r) + absf(q.g - cor.g) + absf(q.b - cor.b) < 0.03:
					var lo := minf(v[ix[i]].y, minf(v[ix[i + 1]].y, v[ix[i + 2]].y))
					var hi := maxf(v[ix[i]].y, maxf(v[ix[i + 1]].y, v[ix[i + 2]].y))
					if hi - lo < 0.12 or absf((v[ix[i + 1]] - v[ix[i]]).cross(v[ix[i + 2]] - v[ix[i]]).normalized().y) > 0.9:
						var ctr := (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0
						if ctr.y - altura(ctr.x, ctr.z) > 0.45 and ponte_em(Vector2(ctr.x, ctr.z)).is_empty():
							continue      # não é pintura de chão (telhado, móvel branco)
						pintadas[((v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0).snappedf(0.001)] = true
		if pintadas.is_empty():
			continue
		var forma: ConcavePolygonShape3D = load(DIR + "colisao/" + arq)
		var faces := forma.get_faces()
		var out := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			if pintadas.has(((faces[i] + faces[i + 1] + faces[i + 2]) / 3.0).snappedf(0.001)):
				continue
			out.append_array([faces[i], faces[i + 1], faces[i + 2]])
		if out.size() < faces.size() and not out.is_empty():
			total += (faces.size() - out.size()) / 3
			forma.set_faces(out)
			ResourceSaver.save(forma, DIR + "colisao/" + arq, ResourceSaver.FLAG_COMPRESS)
	print("FAIXAS sem colisão: %d faces" % total)

func _salvar() -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.WRITE)
	f.store_32(n)
	f.store_buffer(h.to_byte_array())
	f.close()
	var fe := FileAccess.open(DIR + "estradas.dat", FileAccess.WRITE)
	fe.store_var({"estradas": estradas, "pontes": pontes})
	fe.close()
	var rel = Relevo.new()
	rel.h = h
	rel.river_level = rio
	rel.splat = FileAccess.get_file_as_bytes(DIR + "splat.bin")
	rel.road_mask = FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	rel.road_profiles = estradas
	rel.bridges = pontes
	load("res://tools/yamato/gerar_malhas.gd").new().gerar(rel, DIR)
	colisao_asfalto()

## Colisão = exatamente os triângulos desenhados (pista + acostamento) de cada setor.
static func colisao_asfalto() -> void:
	var total := 0
	for cz in L.CHUNKS:
		for cx in L.CHUNKS:
			var caminho := DIR + "terreno/c_%02d_%02d.res" % [cx, cz]
			var saida := DIR + "colisao/e_%02d_%02d.res" % [cx, cz]
			var faces := PackedVector3Array()
			if FileAccess.file_exists(caminho):
				var m: ArrayMesh = ResourceLoader.load(caminho, "", ResourceLoader.CACHE_MODE_IGNORE)
				for s in m.get_surface_count():
					if m.surface_get_name(s) == "estrada":
						var a := m.surface_get_arrays(s)
						for k in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
							faces.append((a[Mesh.ARRAY_VERTEX] as PackedVector3Array)[k])
			if faces.is_empty():
				if FileAccess.file_exists(saida):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(saida))
				continue
			var forma := ConcavePolygonShape3D.new()
			forma.backface_collision = true
			forma.set_faces(faces)
			ResourceSaver.save(forma, saida, ResourceSaver.FLAG_COMPRESS)
			total += faces.size() / 3
	print("COLISÃO asfalto faces=%d" % total)
