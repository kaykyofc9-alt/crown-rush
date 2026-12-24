extends SceneTree
## Revisão das ruas do Yamatō (sem regerar o mapa nem as construções):
##  1) Traçado
##     - Kyoto: a estrada que cortava a cidade na diagonal (por cima de ruas e calçadas)
##       termina nas pontas das avenidas; as ligações entram retas no eixo da avenida.
##     - estradas emendadas por cima uma da outra viram uma só (largura em transição).
##     - pontas que invadiam praças/pátios pavimentados param na borda do piso.
##     - pontas que entravam em muro param antes; trechos que passavam por dentro de casa
##       desviam (deslocamento lateral suave).
##     - pontas que encostam noutra estrada viram junção em T no eixo dela (nada de estrada
##       correndo rente por cima da outra).
##  2) Perfil: altura suave ao longo de cada estrada; nas junções e cruzamentos as duas
##     estradas ficam na mesma altura; nas pontes o perfil do tabuleiro é mantido.
##  3) Relevo acomodado à estrada (corte/aterro com taludes suaves): a pista fica rente ao
##     chão, sem borda no ar. Máscara/terra da estrada, vegetação, enfeites e loot seguem.
##  4) Refaz as malhas do terreno/estradas e a colisão do asfalto (colisao/e_*.res).
## DEPOIS desta ferramenta (ou de qualquer mudança de traçado/relevo) rode SEMPRE
## tools/yamato/conformar_estradas.tscn (emendas, perfil e relevo da faixa) e confira com
## tests/validar_estradas.tscn. Só ela garante a pista sem degraus.
## Uso: godot --headless --path . --script res://tools/yamato/refazer_ruas.gd [-- --seco]
const L := preload("res://scripts/yamato/yamato_layout.gd")
const R := preload("res://tools/yamato/raster_mapa.gd")
const Relevo := preload("res://tools/yamato/gerar_relevo.gd")
const DIR := "res://maps/yamato/"
const NOVO := -9999.0        # altura ainda não calculada
const PASSO := 4.0
const PLANO := 5.0           # faixa plana além da borda da pista (m): cobre os cantos das células
const TALUDE := 9.0          # rampa do corte/aterro até o relevo original (m)

var r = R.new()
var n := L.GRID + 1
var h := PackedFloat32Array()
var h0 := PackedFloat32Array()
var estradas: Array = []
var pontes: Array = []
var juncoes: Array = []      # [estrada, ponta (0/1), outra estrada | -1 (piso), posição 2D, altura alvo]
var locais: Array = []
var seco := false
var passagens: Array = []    # [trecho da estrada, meia largura] onde a cerca ganha abertura
var log_txt: Array = []

func _initialize() -> void:
	seco = "--seco" in OS.get_cmdline_user_args()
	if "--so-malhas" in OS.get_cmdline_user_args():
		# só refaz malhas do terreno/estradas e a colisão do asfalto a partir dos arquivos atuais
		r.carregar(false, false)
		h = r.h
		var ee: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
		estradas = ee.estradas
		pontes = ee.pontes
		_malhas(FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin"))
		_colisao_asfalto()
		print("REFAZER_RUAS_FIM só malhas")
		quit()
		return
	r.carregar(false, true)
	h = r.h
	h0 = h.duplicate()
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	estradas = e.estradas
	pontes = e.pontes
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	for l in d.locais:
		locais.append((l.lote as Rect2).grow(3.0))
	for est in estradas:
		est["ini_fixo"] = false
		est["fim_fixo"] = false
	_patios()
	_kyoto()
	_emendadas()
	_pracas()
	_muros()
	_juncoes()
	_perfis()
	_cabeceiras()
	_niveis()
	for t in log_txt:
		print(t)
	_previa()
	if seco:
		print("REFAZER_RUAS_FIM seco")
		quit()
		return
	_terreno()
	var mascara := _mascara()
	_splat(mascara)
	_vegetacao_e_enfeites(d)
	_salvar(mascara, d)
	_malhas(mascara)
	_colisao_asfalto()
	_gravar_patios()
	_abrir_passagens()
	print("REFAZER_RUAS_FIM (agora rode tools/yamato/conformar_estradas.tscn)")
	quit()

# ------------------------------------------------------------ utilidades
func altura(x: float, z: float, hh := h) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(hh[iz * n + ix], hh[iz * n + ix + 1], tx), lerpf(hh[(iz + 1) * n + ix], hh[(iz + 1) * n + ix + 1], tx), tz)

func na_agua(x: float, z: float) -> bool:
	var ix := clampi(roundi((x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((z + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
	var k := iz * n + ix
	if r.rio[k] > -100.0 and h0[k] < r.rio[k] + 0.2:
		return true
	return h0[k] < 0.4

## Ponto da estrada sobre o rio ou debaixo do tabuleiro da ponte (refazer_pontes marca
## esses pontos 50 m abaixo do tabuleiro): nunca vira relevo nem muda de altura.
func na_ponte(p: Vector3) -> bool:
	return (p.y < -20.0 and p.y > NOVO + 1.0) or na_agua(p.x, p.z)

func v2(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func linha(est: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in est.pts:
		out.append(v2(p))
	return out

## Curva de Hermite de a (saindo na direção ta) até b (chegando na direção tb), a cada PASSO.
## Não inclui a; inclui b.
func hermite(a: Vector2, ta: Vector2, b: Vector2, tb: Vector2) -> PackedVector2Array:
	var dist := a.distance_to(b)
	var m0 := ta.normalized() * dist * 0.9
	var m1 := tb.normalized() * dist * 0.9
	var passos := maxi(int(ceil(dist / PASSO)), 2)
	var out := PackedVector2Array()
	for s in range(1, passos + 1):
		var t := float(s) / passos
		var t2 := t * t
		var t3 := t2 * t
		out.append(a * (2 * t3 - 3 * t2 + 1) + m0 * (t3 - 2 * t2 + t) + b * (-2 * t3 + 3 * t2) + m1 * (t3 - t2))
	return out

func para_3d(pts2: PackedVector2Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in pts2:
		out.append(Vector3(p.x, NOVO, p.y))
	return out

func direcao(pts: PackedVector3Array, i: int, passo := 2) -> Vector2:
	var a := v2(pts[maxi(i - passo, 0)])
	var b := v2(pts[mini(i + passo, pts.size() - 1)])
	return (b - a).normalized()

## Ponto mais próximo no eixo da estrada: [distância, posição 2D, índice do trecho, t].
func mais_perto(est: Dictionary, p: Vector2) -> Array:
	var pts: PackedVector3Array = est.pts
	var melhor := [INF, Vector2.ZERO, 0, 0.0]
	for k in pts.size() - 1:
		var a := v2(pts[k])
		var b := v2(pts[k + 1])
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var dd := p.distance_to(q)
		if dd < melhor[0]:
			var t := 0.0 if a.distance_squared_to(b) < 0.01 else clampf((q - a).dot(b - a) / a.distance_squared_to(b), 0.0, 1.0)
			melhor = [dd, q, k, t]
	return melhor

func indice_mais_perto(est: Dictionary, p: Vector2) -> int:
	var pts: PackedVector3Array = est.pts
	var melhor := 0
	var md := INF
	for k in pts.size():
		var dd := v2(pts[k]).distance_squared_to(p)
		if dd < md:
			md = dd
			melhor = k
	return melhor

func largura_em(est: Dictionary, i: int) -> float:
	var larg: PackedFloat32Array = est.get("larguras", PackedFloat32Array())
	return larg[i] if larg.size() == (est.pts as PackedVector3Array).size() else float(est.width)

## Comprimento do trecho entre dois índices.
func comprimento(pts: PackedVector3Array, i0: int, i1: int) -> float:
	var s := 0.0
	for k in range(mini(i0, i1), maxi(i0, i1)):
		s += v2(pts[k]).distance_to(v2(pts[k + 1]))
	return s

# ------------------------------------------------------------ 1a) Kyoto
func _kyoto() -> void:
	var c := L.poi_position("kyoto")
	var zona := Rect2(c - Vector2(246, 216), Vector2(492, 432))
	# pontas das avenidas: [posição (3 m para dentro, sobre o asfalto), direção para fora]
	var pontas: Array = []
	for k in [-110.0, 0.0, 110.0]:
		pontas.append([c + Vector2(-227, k), Vector2.LEFT])
		pontas.append([c + Vector2(227, k), Vector2.RIGHT])
		pontas.append([c + Vector2(k, -197), Vector2.UP])
		pontas.append([c + Vector2(k, 197), Vector2.DOWN])
	# pontas dentro da cidade: saem os pontos de dentro (a ponta é religada abaixo)
	for i in estradas.size():
		var est: Dictionary = estradas[i]
		for ponta in [0, 1]:
			var lista := Array(est.pts)
			if ponta == 0:
				lista.reverse()
			var tirados := 0
			while lista.size() > 6 and zona.has_point(v2(lista[lista.size() - 1])):
				lista.pop_back()
				tirados += 1
			if tirados == 0:
				continue
			if ponta == 0:
				lista.reverse()
			est.pts = PackedVector3Array(lista)
			log_txt.append("KYOTO estrada %d ponta %d: %d pontos dentro da cidade tirados" % [i, ponta, tirados])
	var cortadas: Array = []
	for i in estradas.size():
		var pts: PackedVector3Array = estradas[i].pts
		var dentro := 0
		for p in pts:
			if zona.has_point(v2(p)):
				dentro += 1
		if dentro > 2:
			cortadas.append(i)
	for i in cortadas:
		var est: Dictionary = estradas[i]
		var fim_original: bool = est.fim_fixo
		var pts: PackedVector3Array = est.pts
		# primeiro e último índice dentro da zona
		var a := -1
		var b := -1
		for k in pts.size():
			if zona.has_point(v2(pts[k])):
				if a < 0:
					a = k
				b = k
		if a <= 0 or b >= pts.size() - 1:
			log_txt.append("KYOTO estrada %d começa/termina dentro da cidade: não tratada" % i)
			continue
		# recua 30 m antes de entrar e depois de sair (a ligação faz a curva fora da cidade)
		var a2 := a
		while a2 > 1 and comprimento(pts, a2, a) < 30.0:
			a2 -= 1
		var b2 := b
		while b2 < pts.size() - 2 and comprimento(pts, b, b2) < 30.0:
			b2 += 1
		var ent := _ponta_kyoto(pontas, v2(pts[a2]), true)
		var sai := _ponta_kyoto(pontas, v2(pts[b2]), false)
		# lado de entrada: liga numa estrada que já sai da mesma avenida (junção em T),
		# senão entra pela ponta da avenida
		var parte1 := PackedVector3Array(pts.slice(0, a2 + 1))
		var ta := direcao(pts, a2)
		var outra := _estrada_na_ponta(ent[0], i)
		if outra >= 0:
			# junção em T na outra estrada, 45 m depois da ponta da avenida
			var alvo := _ponto_ao_longo(estradas[outra], ent[0], 45.0)
			var tang: Vector2 = alvo[1]
			var normal := tang.orthogonal()
			if normal.dot(alvo[0] - v2(pts[a2])) < 0:
				normal = -normal
			parte1.append_array(para_3d(hermite(v2(pts[a2]), ta, alvo[0], normal)))
			est["fim_fixo"] = true
			juncoes.append([i, 1, outra, alvo[0], NOVO])
			log_txt.append("KYOTO estrada %d: entra em T na estrada %d em %s" % [i, outra, str((alvo[0] as Vector2).round())])
		else:
			parte1.append_array(para_3d(hermite(v2(pts[a2]), ta, ent[0], -ent[1])))
			est["fim_fixo"] = true
			juncoes.append([i, 1, -1, ent[0], NOVO])
			log_txt.append("KYOTO estrada %d: termina na ponta da avenida %s" % [i, str((ent[0] as Vector2).round())])
		var parte2 := para_3d(PackedVector2Array([sai[0]]))
		var tb := direcao(pts, b2)
		parte2.append_array(para_3d(hermite(sai[0], sai[1], v2(pts[b2]), tb)))
		parte2.append_array(pts.slice(b2 + 1))
		est.pts = parte1
		var nova := {"pts": parte2, "width": est.width, "kind": est.kind, "ini_fixo": true, "fim_fixo": fim_original}
		estradas.append(nova)
		juncoes.append([estradas.size() - 1, 0, -1, sai[0], NOVO])
		log_txt.append("KYOTO estrada %d: trecho de saída vira a estrada %d, sai da avenida em %s (%d pontos dentro da cidade removidos)" % [i, estradas.size() - 1, str((sai[0] as Vector2).round()), b - a + 1])
	# estradas que começam/terminam perto da cidade sem tocar a avenida: entram pela ponta mais perto
	for i in estradas.size():
		var est: Dictionary = estradas[i]
		for ponta in [0, 1]:
			if (ponta == 0 and est.ini_fixo) or (ponta == 1 and est.fim_fixo):
				continue
			var pts: PackedVector3Array = est.pts
			var idx := 0 if ponta == 0 else pts.size() - 1
			var p := v2(pts[idx])
			if not zona.grow(70.0).has_point(p) or zona.has_point(p):
				continue
			var melhor: Array = _ponta_kyoto(pontas, p, ponta == 1)
			if p.distance_to(melhor[0]) > 80.0:
				continue
			# já começa numa estrada que sai dessa ponta? (ex.: a estrada da Base Costeira)
			var k2 := idx
			var dir_dentro := 1 if ponta == 0 else -1
			while k2 + dir_dentro > 0 and k2 + dir_dentro < pts.size() - 1 and comprimento(pts, idx, k2) < 25.0:
				k2 += dir_dentro
			var lig := hermite(melhor[0], melhor[1], v2(pts[k2]), direcao(pts, k2) * (1 if ponta == 0 else -1))
			var novo := para_3d(PackedVector2Array([melhor[0]]))
			novo.append_array(para_3d(lig))
			if ponta == 0:
				novo.append_array(pts.slice(k2 + 1))
				est.pts = novo
				est.ini_fixo = true
			else:
				var resto := PackedVector3Array(pts.slice(0, k2))
				novo.reverse()
				resto.append_array(novo)
				est.pts = resto
				est.fim_fixo = true
			juncoes.append([i, ponta, -1, melhor[0], NOVO])
			log_txt.append("KYOTO estrada %d ponta %d: ligada à ponta da avenida %s (estava a %.0f m)" % [i, ponta, str((melhor[0] as Vector2).round()), p.distance_to(melhor[0])])

## Ponta de avenida mais conveniente para um ponto fora da cidade (distância + curva).
func _ponta_kyoto(pontas: Array, p: Vector2, _chegando: bool) -> Array:
	var melhor: Array = pontas[0]
	var md := INF
	for pt in pontas:
		var q: Vector2 = pt[0]
		var fora: Vector2 = pt[1]
		var dd := p.distance_to(q)
		# o ponto deve estar do lado de fora daquela ponta
		var lado := (p - q).normalized().dot(fora)
		var custo := dd * (1.0 + (1.0 - lado))
		if custo < md:
			md = custo
			melhor = pt
	return melhor

## Estrada (≠ excluir) que começa ou termina a menos de 25 m da ponta da avenida.
func _estrada_na_ponta(q: Vector2, excluir: int) -> int:
	for j in estradas.size():
		if j == excluir:
			continue
		var pts: PackedVector3Array = estradas[j].pts
		for idx in [0, pts.size() - 1]:
			if v2(pts[idx]).distance_to(q) < 25.0:
				return j
	return -1

## Ponto a `dist` m ao longo da estrada a partir da ponta mais perto de q: [posição, tangente].
func _ponto_ao_longo(est: Dictionary, q: Vector2, dist: float) -> Array:
	var pts: PackedVector3Array = est.pts
	var inicio := v2(pts[0]).distance_to(q) < v2(pts[pts.size() - 1]).distance_to(q)
	var s := 0.0
	var k := 0 if inicio else pts.size() - 1
	var passo := 1 if inicio else -1
	while k + passo >= 0 and k + passo < pts.size():
		var a := v2(pts[k])
		var b := v2(pts[k + passo])
		var seg := a.distance_to(b)
		if s + seg >= dist:
			var t := (dist - s) / seg
			return [a.lerp(b, t), (b - a).normalized()]
		s += seg
		k += passo
	return [v2(pts[k]), direcao(pts, k)]

# ------------------------------------------------------------ 1b) estradas emendadas
## Ponta de uma estrada correndo por dentro de outra no mesmo sentido (sobreposição): as
## duas viram uma só, com a largura passando suavemente de uma para a outra.
func _emendadas() -> void:
	var feito := true
	while feito:
		feito = false
		for i in estradas.size():
			for j in estradas.size():
				if i == j:
					continue
				var a: Dictionary = estradas[i]
				var b: Dictionary = estradas[j]
				var pa: PackedVector3Array = a.pts
				var pb: PackedVector3Array = b.pts
				if a.kind != b.kind:
					continue
				# fim de a perto do começo de b, no mesmo sentido
				var fim := v2(pa[pa.size() - 1])
				var ini := v2(pb[0])
				if fim.distance_to(ini) > 25.0:
					continue
				# sobreposição de verdade: o começo de b corre por cima do fim de a
				if pb.size() < 4 or pa.size() < 12:
					continue
				var cauda := {"pts": PackedVector3Array(pa.slice(pa.size() - 10))}
				if (mais_perto(cauda, v2(pb[2]))[0] as float) > float(a.width) * 0.5:
					continue
				var da := direcao(pa, pa.size() - 1, 3)
				var db := direcao(pb, 0, 3)
				if da.dot(db) < 0.85:
					continue
				# corta a onde ela passa do começo de b (no eixo de b)
				var k := pa.size() - 1
				while k > 1 and (v2(pa[k]) - ini).dot(db) > -2.0:
					k -= 1
				var juntos := PackedVector3Array(pa.slice(0, k + 1))
				var larg := PackedFloat32Array()
				for q in juntos.size():
					larg.append(largura_em(a, q))
				# transição de largura nos últimos 40 m de a
				var wa: float = a.width
				var wb: float = b.width
				var s := 0.0
				for q in range(juntos.size() - 1, -1, -1):
					if q < juntos.size() - 1:
						s += v2(juntos[q]).distance_to(v2(juntos[q + 1]))
					larg[q] = lerpf(wb, wa, smoothstep(0.0, 40.0, s))
				for q in pb.size():
					juntos.append(pb[q])
					larg.append(largura_em(b, q))
				var nova := {"pts": juntos, "width": maxf(wa, wb), "kind": a.kind, "larguras": larg,
					"ini_fixo": a.ini_fixo, "fim_fixo": b.fim_fixo}
				log_txt.append("EMENDA estradas %d + %d viram uma (sobreposição de %.0f m em %s, largura %.0f→%.0f m)" % [i, j, comprimento(pa, k, pa.size() - 1), str(fim.round()), wa, wb])
				# junções que apontavam para i/j
				estradas[i] = nova
				estradas.remove_at(j)
				for jc in juncoes:
					if jc[0] == j:
						jc[0] = i
					elif jc[0] > j:
						jc[0] -= 1
					if jc[2] == j:
						jc[2] = i
					elif jc[2] > j:
						jc[2] -= 1
				feito = true
				break
			if feito:
				break

# ------------------------------------------------------------ 1c) praças/pátios
## Ponta que entra num piso pavimentado (pátio da Base Costeira, Fábrica Tanaka...) para
## na borda e avança 2,5 m sobre o piso, na altura dele.
func _pracas() -> void:
	for i in estradas.size():
		var est: Dictionary = estradas[i]
		for ponta in [0, 1]:
			if (ponta == 0 and est.ini_fixo) or (ponta == 1 and est.fim_fixo):
				continue
			var pts: PackedVector3Array = est.pts
			var lista := Array(pts)
			if ponta == 0:
				lista.reverse()
			var tirados := 0
			var piso := -INF
			while lista.size() > 4:
				var p: Vector3 = lista[lista.size() - 1]
				var pv: float = _piso_perto(p.x, p.z, 3.0)
				if pv == -INF or absf(pv - p.y) > 3.0:
					break
				piso = pv
				lista.pop_back()
				tirados += 1
			if tirados < 2:
				continue
			var ult: Vector3 = lista[lista.size() - 1]
			var dir := (v2(ult) - v2(lista[lista.size() - 2])).normalized()
			# avança até a borda do piso e mais 2,5 m sobre ele
			var q := v2(ult)
			for s in 40:
				q += dir * 0.5
				if _piso_perto(q.x, q.y, 1.5) > -INF:
					break
			q += dir * 2.5
			lista.append(Vector3(q.x, NOVO, q.y))
			if ponta == 0:
				lista.reverse()
			est.pts = PackedVector3Array(lista)
			if est.has("larguras"):
				est.erase("larguras")
			if ponta == 0:
				est.ini_fixo = true
			else:
				est.fim_fixo = true
			juncoes.append([i, ponta, -1, q, piso - 0.02])
			log_txt.append("PRAÇA estrada %d ponta %d: %d pontos sobre o piso tirados, para na borda em %s" % [i, ponta, tirados, str(q.round())])

## Maior piso pavimentado no raio. rente: só piso de rua (até 0,8 m do chão), não telhado.
func _piso_perto(x: float, z: float, raio: float, rente := false) -> float:
	var melhor := -INF
	var ri := int(ceil(raio))
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			var pv: float = r.pavimento(x + dx, z + dz)
			if rente and pv > -INF and absf(pv - altura(x + dx, z + dz)) > 0.8:
				continue
			melhor = maxf(melhor, pv)
	return melhor

# ------------------------------------------------------------ 1d) muros e casas
func _muros() -> void:
	for i in estradas.size():
		var est: Dictionary = estradas[i]
		# pontas que entram em muro: recuam até ficar 2 m livre + 8 m de folga
		for ponta in [0, 1]:
			if (ponta == 0 and est.ini_fixo) or (ponta == 1 and est.fim_fixo):
				continue
			var pts: PackedVector3Array = est.pts
			var lista := Array(pts)
			if ponta == 0:
				lista.reverse()
			var tirados := 0
			var fim3: Vector3 = lista[lista.size() - 1]
			if _piso_perto(fim3.x, fim3.z, 8.0, true) > -INF or L.BAIRRO_RECT.grow(20.0).has_point(v2(fim3)):
				continue   # entrada de rua de bairro/cidade: a ligação fica
			while lista.size() > 6:
				var p: Vector3 = lista[lista.size() - 1]
				var w := largura_em(est, 0 if ponta == 0 else pts.size() - 1)
				if not _bate(p, w * 0.5 + 2.0):
					break
				lista.pop_back()
				tirados += 1
			if tirados == 0:
				continue
			for k in 2:
				if lista.size() > 6:
					lista.pop_back()
			if ponta == 0:
				lista.reverse()
			est.pts = PackedVector3Array(lista)
			if est.has("larguras"):
				est.erase("larguras")
			log_txt.append("MURO estrada %d ponta %d: recuou %d pontos (entrava em muro/parede) até %s" % [i, ponta, tirados + 2, str(v2(lista[lista.size() - 1] if ponta == 1 else lista[0]).round())])
		# trechos do meio passando por dentro de casa: desvio lateral
		var tentativas := 0
		var inicio := 1
		while tentativas < 12:
			tentativas += 1
			var pts: PackedVector3Array = est.pts
			var k0 := -1
			var k1 := -1
			for k in range(inicio, pts.size() - 1):
				if _perto_de_agua(pts, k):
					continue
				# casas ao lado de rua de bairro/cidade são normais; pontas têm regra própria
				if L.BAIRRO_RECT.grow(20.0).has_point(v2(pts[k])):
					continue
				if comprimento(pts, 0, k) < 20.0 or comprimento(pts, k, pts.size() - 1) < 20.0:
					continue
				if _bate(pts[k], largura_em(est, k) * 0.5 + 1.0):
					if k0 < 0:
						k0 = k
					k1 = k
				elif k0 >= 0 and k > k1 + 3:
					break
			if k0 < 0:
				break
			var meio := (k0 + k1) / 2
			var yk := altura(pts[meio].x, pts[meio].z)
			var celulas: int = r.contar_paredes(pts[meio].x, pts[meio].z, 12.0, yk + 0.3, yk + 8.0)
			if celulas <= 50:
				# resto de construção cortada (empena, viga) ou cerca: sai a parte que está na pista
				passagens.append([PackedVector3Array(pts.slice(maxi(k0 - 2, 0), mini(k1 + 3, pts.size()))), largura_em(est, k0) * 0.5 + 1.5])
				log_txt.append("LIMPEZA estrada %d: resto de construção/cerca (%d células) em %s sai da pista" % [i, celulas, str(v2(pts[k0]).round())])
				inicio = k1 + 4
				continue
			if not _desviar(est, i, k0, k1):
				var y := altura(pts[k0].x, pts[k0].z)
				var topo := _topo_parede(pts, k0, k1, largura_em(est, k0) * 0.5 + 1.0)
				if topo - y <= 3.5:
					passagens.append([PackedVector3Array(pts.slice(maxi(k0 - 2, 0), mini(k1 + 3, pts.size()))), largura_em(est, k0) * 0.5 + 1.0])
					log_txt.append("PASSAGEM estrada %d: cerca/mureta de %.1f m em %s ganha abertura na largura da pista" % [i, topo - y, str(v2(pts[k0]).round())])
					break
				var ate_fim := comprimento(pts, k1, pts.size() - 1)
				var ate_ini := comprimento(pts, 0, k0)
				if minf(ate_fim, ate_ini) < 150.0:
					var lista := Array(pts)
					if ate_fim < ate_ini:
						var corte := k0
						while corte > 2 and comprimento(pts, corte, k0) < 6.0:
							corte -= 1
						lista = lista.slice(0, corte + 1)
					else:
						var corte := k1
						while corte < pts.size() - 3 and comprimento(pts, k1, corte) < 6.0:
							corte += 1
						lista = lista.slice(corte)
					est.pts = PackedVector3Array(lista)
					if est.has("larguras"):
						est.erase("larguras")
					log_txt.append("MURO estrada %d: muro de %.1f m em %s; a estrada agora para 6 m antes (o resto entrava na construção)" % [i, topo - y, str(v2(pts[k0]).round())])
					continue
				log_txt.append("MURO estrada %d: trecho %d-%d em %s passa por construção e NÃO achou desvio" % [i, k0, k1, str(v2(pts[k0]).round())])
				break

## Até 12 pontos (~45 m) de água ao longo da estrada: cabeceira e guarda-corpo da ponte.
func _perto_de_agua(pts: PackedVector3Array, k: int) -> bool:
	for j in range(maxi(k - 12, 0), mini(k + 13, pts.size())):
		if na_ponte(pts[j]):
			return true
	return false

func _topo_parede(pts: PackedVector3Array, k0: int, k1: int, raio: float) -> float:
	var topo := -INF
	for k in range(k0, k1 + 1):
		var ri := int(ceil(raio))
		for dz in range(-ri, ri + 1):
			for dx in range(-ri, ri + 1):
				var i: int = r.celula(pts[k].x + dx, pts[k].z + dz)
				if r.m_max[i] > -INF and r.m_max[i] < altura(pts[k].x, pts[k].z) + 30.0:
					topo = maxf(topo, r.m_max[i])
	return topo

func _bate(p: Vector3, raio: float) -> bool:
	var y := p.y if p.y > NOVO + 1 else altura(p.x, p.z)
	return r.contar_paredes(p.x, p.z, raio, y + 0.3, y + 2.5) >= 6

## Desloca lateralmente o trecho k0..k1 (com rampas suaves) até a faixa da estrada ficar livre.
func _desviar(est: Dictionary, i: int, k0: int, k1: int) -> bool:
	var pts: PackedVector3Array = est.pts
	var half := float(est.width) * 0.5
	var motivo := ""
	for mag in [3.0, 5.0, 7.0, 9.0, 11.0, 13.0, 16.0, 20.0, 25.0, 30.0]:
		for lado in [1.0, -1.0]:
			var delta: float = mag * lado
			var rampa := maxf(30.0, absf(delta) * 4.0)
			var novo := pts.duplicate()
			var ok := true
			for k in pts.size():
				var s := 0.0
				if k < k0:
					s = comprimento(pts, k, k0)
				elif k > k1:
					s = comprimento(pts, k1, k)
				var peso := 1.0 - smoothstep(0.0, rampa, s)
				if peso <= 0.0:
					continue
				var nrm := direcao(pts, k).orthogonal()
				var q := v2(pts[k]) + nrm * delta * peso
				novo[k] = Vector3(q.x, NOVO, q.y)
				if na_ponte(pts[k]):
					ok = false
					motivo = "ponte"
					break
				if na_agua(q.x, q.y) or _bate(novo[k], half + 1.5):
					motivo = "água" if na_agua(q.x, q.y) else "construção em %s" % str(q.round())
					ok = false
					break
				# não encostar em outra estrada no caminho
				for j in estradas.size():
					if j != i and (mais_perto(estradas[j], q)[0] as float) < half + float(estradas[j].width) * 0.5 + 2.0 and (mais_perto(estradas[j], v2(pts[k]))[0] as float) > half + float(estradas[j].width) * 0.5:
						motivo = "estrada %d" % j
						ok = false
						break
				if not ok:
					break
			if ok:
				est.pts = novo
				if est.has("larguras"):
					est.erase("larguras")
				log_txt.append("DESVIO estrada %d: trecho em %s afastado %.0f m da construção" % [i, str(v2(pts[k0]).round()), delta])
				return true
	log_txt.append("  (desvio impossível em %s: último impedimento %s)" % [str(v2(pts[k0]).round()), motivo])
	return false

# ------------------------------------------------------------ 1e) junções
## Ponta que encosta noutra estrada: termina exatamente no eixo dela, chegando num ângulo
## de pelo menos 40° (estrada rente por cima da outra parece emenda malfeita).
func _juncoes() -> void:
	for i in estradas.size():
		var est: Dictionary = estradas[i]
		for ponta in [0, 1]:
			if (ponta == 0 and est.ini_fixo) or (ponta == 1 and est.fim_fixo):
				continue
			var pts: PackedVector3Array = est.pts
			var idx := 0 if ponta == 0 else pts.size() - 1
			var p := v2(pts[idx])
			# nó de estradas (várias pontas no mesmo lugar): já está ligado
			var no := false
			for j in estradas.size():
				if j == i:
					continue
				var o: PackedVector3Array = estradas[j].pts
				if v2(o[0]).distance_to(p) < 6.0 or v2(o[o.size() - 1]).distance_to(p) < 6.0:
					no = true
			if no:
				continue
			var melhor_j := -1
			var melhor: Array = [INF]
			for j in estradas.size():
				if j == i:
					continue
				var mp := mais_perto(estradas[j], p)
				if mp[0] < melhor[0]:
					melhor = mp
					melhor_j = j
			if melhor_j < 0:
				continue
			var wj := float(estradas[melhor_j].width)
			if melhor[0] > maxf(wj * 0.5 + 6.0, 10.0):
				continue
			var outra: Dictionary = estradas[melhor_j]
			var tang := (v2(outra.pts[melhor[2] + 1]) - v2(outra.pts[melhor[2]])).normalized()
			var chegada := (p - v2(pts[mini(idx + 3, pts.size() - 1) if ponta == 0 else maxi(idx - 3, 0)])).normalized()
			var ang := rad_to_deg(acos(clampf(absf(chegada.dot(tang)), 0.0, 1.0)))
			var alvo: Vector2 = melhor[1]
			var lista := Array(pts)
			if ponta == 0:
				lista.reverse()
			# tira pontos que já estão sobre a outra estrada
			while lista.size() > 4 and (mais_perto(outra, v2(lista[lista.size() - 1]))[0] as float) < wj * 0.5 + 1.0:
				lista.pop_back()
			if ang < 40.0:
				# refaz os últimos 35 m chegando a 60° do eixo da outra
				var s := 0.0
				while lista.size() > 4 and s < 35.0:
					s += v2(lista[lista.size() - 1]).distance_to(v2(lista[lista.size() - 2]))
					lista.pop_back()
				var base := v2(lista[lista.size() - 1])
				var nrm := tang.orthogonal()
				var lado := signf(nrm.dot(base - alvo))
				if lado == 0.0:
					lado = 1.0
				var sentido := signf(chegada.dot(tang))
				if sentido == 0.0:
					sentido = 1.0
				# chega a 60° do eixo da outra, vindo do lado em que está
				var chegar := (-nrm * lado + tang * sentido * 0.58).normalized()
				var de := (base - v2(lista[lista.size() - 2])).normalized()
				var perp: float = mais_perto(outra, base)[0]
				alvo = (mais_perto(outra, base + chegar * perp / 0.866)[1] as Vector2)
				for q in hermite(base, de, alvo, chegar):
					lista.append(Vector3(q.x, NOVO, q.y))
				log_txt.append("JUNÇÃO estrada %d ponta %d: chegava a %.0f° na estrada %d (rente); refeita a ~60°" % [i, ponta, ang, melhor_j])
			else:
				var ult := v2(lista[lista.size() - 1])
				if ult.distance_to(alvo) > 1.0:
					for q in hermite(ult, (ult - v2(lista[lista.size() - 2])).normalized(), alvo, (alvo - ult).normalized()):
						lista.append(Vector3(q.x, NOVO, q.y))
			if ponta == 0:
				lista.reverse()
			est.pts = PackedVector3Array(lista)
			if est.has("larguras"):
				est.erase("larguras")
			juncoes.append([i, ponta, melhor_j, alvo, NOVO])

# ------------------------------------------------------------ 2) perfis
## Perto de ponte (até 45 m da água ao longo da estrada) o perfil das rampas é mantido.
func _perfis() -> void:
	for est in estradas:
		var pts: PackedVector3Array = est.pts
		var fixo := PackedByteArray()
		fixo.resize(pts.size())
		var agua_idx: Array = []
		for k in pts.size():
			if na_ponte(pts[k]):
				agua_idx.append(k)
		for k in pts.size():
			for a in agua_idx:
				if absi(a - k) < 15 and comprimento(pts, a, k) < 45.0 and pts[k].y > NOVO + 1:
					fixo[k] = 1
					break
		var bruto := PackedFloat32Array()
		for p in pts:
			bruto.append(altura(p.x, p.z))
		var y := PackedFloat32Array()
		y.resize(pts.size())
		for k in pts.size():
			if fixo[k]:
				y[k] = pts[k].y
				continue
			var soma := 0.0
			var peso := 0.0
			for j in range(maxi(k - 5, 0), mini(k + 6, pts.size())):
				var w := 1.0 - absf(j - k) / 6.0
				soma += (pts[j].y if fixo[j] and not na_ponte(pts[j]) else bruto[j]) * w
				peso += w
			y[k] = soma / peso
		for k in pts.size():
			pts[k].y = y[k]
		est.pts = pts
		est["fixo"] = fixo
	# alturas das junções: estradas mais largas mandam; a que chega se ajusta
	for jc in juncoes:
		var est: Dictionary = estradas[jc[0]]
		var alvo_y: float = jc[4]
		if jc[2] >= 0:
			var outra: Dictionary = estradas[jc[2]]
			var mp := mais_perto(outra, jc[3])
			var op: PackedVector3Array = outra.pts
			alvo_y = lerpf(op[mp[2]].y, op[mp[2] + 1].y, mp[3])
		elif alvo_y <= NOVO + 1:
			var pv: float = r.pavimento(jc[3].x, jc[3].y)
			alvo_y = (pv - 0.02) if pv > -INF else altura(jc[3].x, jc[3].y)
		_puxar_ponta(est, jc[1], alvo_y, 40.0)
	# cruzamentos no meio: as duas na mesma altura
	for i in estradas.size():
		for j in range(i + 1, estradas.size()):
			var pi: PackedVector3Array = estradas[i].pts
			var pj: PackedVector3Array = estradas[j].pts
			for a in pi.size() - 1:
				for b in pj.size() - 1:
					var x = Geometry2D.segment_intersects_segment(v2(pi[a]), v2(pi[a + 1]), v2(pj[b]), v2(pj[b + 1]))
					if x == null:
						continue
					if a < 2 or a > pi.size() - 3 or b < 2 or b > pj.size() - 3:
						continue   # junção de ponta: já tratada
					if na_agua(x.x, x.y) or na_ponte(pi[a]) or na_ponte(pi[a + 1]) or na_ponte(pj[b]) or na_ponte(pj[b + 1]):
						continue
					var yi := lerpf(pi[a].y, pi[a + 1].y, 0.5)
					var yj := lerpf(pj[b].y, pj[b + 1].y, 0.5)
					var meio := (yi + yj) * 0.5
					_puxar_meio(estradas[i], a, meio - yi, 40.0)
					_puxar_meio(estradas[j], b, meio - yj, 40.0)
					log_txt.append("CRUZAMENTO estradas %d × %d em %s: alturas %.2f/%.2f → %.2f" % [i, j, str((x as Vector2).round()), yi, yj, meio])

## Alcance da rampa de ajuste a partir do índice a: termina antes da água (tabuleiro da
## ponte nunca muda; o peso chega a zero na cabeceira).
func _ate_agua(pts: PackedVector3Array, a: int, passo: int, alcance: float) -> float:
	var k := a
	while k >= 0 and k < pts.size():
		if na_ponte(pts[k]):
			return minf(alcance, maxf(comprimento(pts, a, k) - 2.0, 4.0))
		if comprimento(pts, a, k) > alcance:
			break
		k += passo
	return alcance

func _puxar_ponta(est: Dictionary, ponta: int, alvo: float, alcance: float) -> void:
	var pts: PackedVector3Array = est.pts
	var idx := 0 if ponta == 0 else pts.size() - 1
	alcance = _ate_agua(pts, idx, 1 if ponta == 0 else -1, alcance)
	var delta := alvo - pts[idx].y
	var s := 0.0
	var k := idx
	var passo := 1 if ponta == 0 else -1
	while k >= 0 and k < pts.size():
		if k != idx:
			s += v2(pts[k]).distance_to(v2(pts[k - passo]))
		if s > alcance:
			break
		if not na_ponte(pts[k]):
			pts[k].y += delta * (1.0 - smoothstep(0.0, alcance, s))
		k += passo
	est.pts = pts

func _puxar_meio(est: Dictionary, a: int, delta: float, alcance: float) -> void:
	var pts: PackedVector3Array = est.pts
	var alc_frente := _ate_agua(pts, a, 1, alcance)
	var alc_tras := _ate_agua(pts, a, -1, alcance)
	for k in pts.size():
		var s := comprimento(pts, k, a) if absi(k - a) < 30 else INF
		var alc := alc_frente if k >= a else alc_tras
		if s > alc or na_ponte(pts[k]):
			continue
		pts[k].y += delta * (1.0 - smoothstep(0.0, alc, s))
	est.pts = pts

## Prioridade de desenho: onde duas estradas se encostam, a principal fica 2-3 cm acima
## (sem cintilação entre as duas malhas).
func _niveis() -> void:
	var chega := {}
	for jc in juncoes:
		chega[jc[0]] = true
	for i in estradas.size():
		var est: Dictionary = estradas[i]
		est["nivel"] = float(est.width) * 0.003 + (0.01 if est.kind == "asfalto" else 0.0) - (0.012 if chega.has(i) else 0.0)

# ------------------------------------------------------------ prévia
func _previa() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("user://auditoria_ruas.png")) if FileAccess.file_exists("user://auditoria_ruas.png") else Image.create(3000, 3000, false, Image.FORMAT_RGB8)
	img.convert(Image.FORMAT_RGB8)
	for i in estradas.size():
		var est: Dictionary = estradas[i]
		var pts: PackedVector3Array = est.pts
		for k in pts.size() - 1:
			var a := v2(pts[k]) + Vector2(1500, 1500)
			var b := v2(pts[k + 1]) + Vector2(1500, 1500)
			var passos := int(a.distance_to(b) * 2) + 1
			for s in passos:
				var q := a.lerp(b, float(s) / passos)
				for dx in [-1, 0, 1]:
					for dz in [-1, 0, 1]:
						var x: int = int(q.x) + dx
						var z: int = int(q.y) + dz
						if x >= 0 and z >= 0 and x < 3000 and z < 3000:
							img.set_pixel(x, z, Color(0.2, 0.9, 1.0) if est.kind == "asfalto" else Color(1.0, 0.7, 0.3))
	img.save_png("user://ruas_novas.png")
	var total := 0
	for est in estradas:
		total += (est.pts as PackedVector3Array).size()
	print("estradas=%d pontos=%d junções=%d" % [estradas.size(), total, juncoes.size()])

# ------------------------------------------------------------ 3) relevo
func _terreno() -> void:
	var alvo := PackedFloat32Array()
	alvo.resize(n * n)
	var peso := PackedFloat32Array()
	peso.resize(n * n)
	var dist := PackedFloat32Array()
	dist.resize(n * n)
	dist.fill(INF)
	for est in estradas:
		var pts: PackedVector3Array = est.pts
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			# só o trecho debaixo do tabuleiro fica de fora; o que chega à cabeceira, rente
			# ao rio, também é aplainado (o leito é protegido vértice a vértice abaixo)
			if a.y < -20.0 or b.y < -20.0 or (na_agua(a.x, a.z) and na_agua(b.x, b.z)):
				continue
			var half := maxf(largura_em(est, k), largura_em(est, k + 1)) * 0.5
			var alc := half + PLANO + TALUDE
			var mn := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2.ONE * alc
			var mx := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2.ONE * alc
			var i0 := maxi(int((mn.x + L.MAP_SIZE * 0.5) / L.CELL), 0)
			var i1 := mini(int((mx.x + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
			var j0 := maxi(int((mn.y + L.MAP_SIZE * 0.5) / L.CELL), 0)
			var j1 := mini(int((mx.y + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
			var a2 := v2(a)
			var b2 := v2(b)
			for iz in range(j0, j1 + 1):
				for ix in range(i0, i1 + 1):
					var p := Vector2(-L.MAP_SIZE * 0.5 + ix * L.CELL, -L.MAP_SIZE * 0.5 + iz * L.CELL)
					var q := Geometry2D.get_closest_point_to_segment(p, a2, b2)
					var d := p.distance_to(q)
					if d > alc:
						continue
					var kk := iz * n + ix
					var t := 0.0 if a2.distance_squared_to(b2) < 0.01 else clampf((q - a2).dot(b2 - a2) / a2.distance_squared_to(b2), 0.0, 1.0)
					var w := 1.0 - smoothstep(half + PLANO, alc, d)
					if w > peso[kk] or (w >= 1.0 and d < dist[kk]):
						peso[kk] = w
						alvo[kk] = lerpf(a.y, b.y, t) - 0.06
						dist[kk] = d
	var mudados := 0
	var maior := 0.0
	var onde_maior := Vector2.ZERO
	var grandes := 0
	var perto_obra := 0
	for iz in n:
		for ix in n:
			var kk := iz * n + ix
			if peso[kk] <= 0.0:
				continue
			var x := -L.MAP_SIZE * 0.5 + ix * L.CELL
			var z := -L.MAP_SIZE * 0.5 + iz * L.CELL
			if na_agua(x, z):
				continue
			var w := peso[kk]
			var p := Vector2(x, z)
			var no_lote := false
			for lt: Rect2 in locais:
				if lt.has_point(p):
					no_lote = true
			if no_lote:
				continue
			# piso de cidade/praça e construções: só a própria pista mexe no chão delas
			if r.pavimento(x, z) > -INF and w < 1.0:
				continue
			if w < 1.0 and r.parede_perto(x, z, 2.0, h0[kk] - 1.0, h0[kk] + 3.0):
				perto_obra += 1
				continue
			var novo := lerpf(h0[kk], alvo[kk], w)
			if absf(novo - h0[kk]) > 0.01:
				mudados += 1
				if absf(novo - h0[kk]) > maior:
					maior = absf(novo - h0[kk])
					onde_maior = p
				if absf(novo - h0[kk]) > 4.0:
					grandes += 1
			h[kk] = novo
	_terreno_sob_pontes()
	print("RELEVO vértices mudados=%d maior corte/aterro=%.2f m em %s, acima de 4 m=%d, vizinhos de construção poupados=%d" % [mudados, maior, str(onde_maior.round()), grandes, perto_obra])

# ------------------------------------------------------------ pontes
## Altura do tabuleiro (topo do asfalto) da ponte no ponto, como refazer_pontes._montar:
## reta de a até b, com o mesmo piso mínimo sobre a água.
func _deck_y(p: Dictionary, s: float) -> float:
	var a: Vector3 = p.a
	var b: Vector3 = p.b
	var comp := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	return lerpf(a.y, b.y, clampf(s / maxf(comp, 0.1), 0.0, 1.0)) + 0.03

## A estrada chega à cabeceira exatamente na altura do tabuleiro e sobe/desce para o
## perfil dela em 30 m (antes o terreno da margem ficava acima do tabuleiro e a grama
## cobria os últimos metros da ponte).
func _cabeceiras() -> void:
	for ei in estradas.size():
		var pts: PackedVector3Array = estradas[ei].pts
		for k in pts.size():
			if pts[k].y < -20.0:
				continue
			var antes := k > 0 and pts[k - 1].y < -20.0
			var depois := k < pts.size() - 1 and pts[k + 1].y < -20.0
			if not antes and not depois:
				continue
			var melhor := INF
			var alvo := 0.0
			for p in pontes:
				for ponta in [p.a, p.b]:
					var d := v2(pts[k]).distance_to(Vector2(ponta.x, ponta.z))
					if d < melhor:
						melhor = d
						alvo = (ponta as Vector3).y + 0.03
			if melhor > 3.0:
				continue
			var delta := alvo - pts[k].y
			var passo := 1 if antes else -1
			var j := k
			var dist := 0.0
			while j >= 0 and j < pts.size() and pts[j].y > -20.0 and dist < 30.0:
				pts[j].y += delta * (1.0 - smoothstep(0.0, 30.0, dist))
				if j + passo >= 0 and j + passo < pts.size():
					dist += v2(pts[j]).distance_to(v2(pts[j + passo]))
				j += passo
			log_txt.append("CABECEIRA estrada %d ponto %d: %.2f m até o tabuleiro" % [ei, k, delta])
		estradas[ei].pts = pts

## Debaixo do tabuleiro (e 1,5 m além das pontas) o chão fica pelo menos 12 cm abaixo dele
## (mais que isso, a pista que encosta na cabeceira ficaria com degrau).
func _terreno_sob_pontes() -> void:
	var baixados := 0
	for p in pontes:
		var a := Vector2(p.a.x, p.a.z)
		var b := Vector2(p.b.x, p.b.z)
		var comp := a.distance_to(b)
		if comp < 1.0:
			continue
		var u := (b - a) / comp
		var meia := float(p.width) * 0.5 + 1.3 + 0.6
		var mn := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (meia + 3.0)
		var mx := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (meia + 3.0)
		for iz in range(maxi(int((mn.y + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((mx.y + L.MAP_SIZE * 0.5) / L.CELL) + 2, n)):
			for ix in range(maxi(int((mn.x + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((mx.x + L.MAP_SIZE * 0.5) / L.CELL) + 2, n)):
				var q := Vector2(-L.MAP_SIZE * 0.5 + ix * L.CELL, -L.MAP_SIZE * 0.5 + iz * L.CELL) - a
				var sv := q.dot(u)
				if sv < -1.5 or sv > comp + 1.5 or absf(q.dot(u.orthogonal())) > meia + L.CELL:
					continue
				var teto := _deck_y(p, sv) - 0.12
				var kk := iz * n + ix
				if h[kk] > teto:
					h[kk] = teto
					baixados += 1
	print("PONTES chão rebaixado sob o tabuleiro: %d vértices" % baixados)

# ------------------------------------------------------------ máscara e terra
func _mascara() -> PackedByteArray:
	var m := PackedByteArray()
	m.resize(n * n)
	for est in estradas:
		var pts: PackedVector3Array = est.pts
		var asf: bool = est.kind == "asfalto"
		for k in pts.size() - 1:
			var half := largura_em(est, k) * 0.5
			var a2 := v2(pts[k])
			var b2 := v2(pts[k + 1])
			var alc := half + 3.0
			var i0 := maxi(int((minf(a2.x, b2.x) - alc + L.MAP_SIZE * 0.5) / L.CELL), 0)
			var i1 := mini(int((maxf(a2.x, b2.x) + alc + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
			var j0 := maxi(int((minf(a2.y, b2.y) - alc + L.MAP_SIZE * 0.5) / L.CELL), 0)
			var j1 := mini(int((maxf(a2.y, b2.y) + alc + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
			for iz in range(j0, j1 + 1):
				for ix in range(i0, i1 + 1):
					var p := Vector2(-L.MAP_SIZE * 0.5 + ix * L.CELL, -L.MAP_SIZE * 0.5 + iz * L.CELL)
					var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a2, b2))
					var v := int(clampf(1.0 - smoothstep(half - 1.0, half + 2.5, d), 0.0, 1.0) * (255 if asf else 128))
					m[iz * n + ix] = maxi(m[iz * n + ix], v)
	return m

## Terra pintada do acostamento/estrada de terra (canal 3 do splat) só onde a máscara mudou.
func _splat(nova: PackedByteArray) -> void:
	var velha := FileAccess.get_file_as_bytes(DIR + "estrada_mascara.bin")
	var sp := FileAccess.get_file_as_bytes(DIR + "splat.bin")
	var rel = Relevo.new()
	var mudou := 0
	for iz in n:
		for ix in n:
			var k := iz * n + ix
			if velha[k] == nova[k]:
				continue
			var x := -L.MAP_SIZE * 0.5 + ix * L.CELL
			var z := -L.MAP_SIZE * 0.5 + iz * L.CELL
			var nz: float = rel.detail.get_noise_2d(x * 2.0, z * 2.0)
			var wb := L.pesos_bioma(x, z)
			var dirt := smoothstep(0.5, 0.9, wb[L.B_PANTANO] + nz * 0.3) * 0.5
			if nova[k] > 0 and nova[k] < 200:
				dirt = maxf(dirt, nova[k] / 128.0)
			sp[k * 4 + 3] = int(clampf(dirt, 0, 1) * 255)
			mudou += 1
	FileAccess.open(DIR + "splat.bin", FileAccess.WRITE).store_buffer(sp)
	print("SPLAT vértices repintados=%d" % mudou)

# ------------------------------------------------------------ vegetação, enfeites, loot
var _grade := {}

func _montar_grade() -> void:
	_grade.clear()
	for est in estradas:
		var pts: PackedVector3Array = est.pts
		for k in pts.size() - 1:
			var a := v2(pts[k])
			var b := v2(pts[k + 1])
			var half := largura_em(est, k) * 0.5
			var c0 := Vector2i(floori((minf(a.x, b.x) - half - 4.0) / 32.0), floori((minf(a.y, b.y) - half - 4.0) / 32.0))
			var c1 := Vector2i(floori((maxf(a.x, b.x) + half + 4.0) / 32.0), floori((maxf(a.y, b.y) + half + 4.0) / 32.0))
			for cz in range(c0.y, c1.y + 1):
				for cx in range(c0.x, c1.x + 1):
					var ch := Vector2i(cx, cz)
					if not _grade.has(ch):
						_grade[ch] = []
					_grade[ch].append([a, b, half])

func _na_pista(p: Vector2, folga: float) -> bool:
	for t in _grade.get(Vector2i(floori(p.x / 32.0), floori(p.y / 32.0)), []):
		if Geometry2D.get_closest_point_to_segment(p, t[0], t[1]).distance_to(p) < float(t[2]) + folga:
			return true
	return false

func _vegetacao_e_enfeites(d: Dictionary) -> void:
	_montar_grade()
	var veg: Dictionary = FileAccess.open(DIR + "vegetacao.dat", FileAccess.READ).get_var()
	var tirados := 0
	var ajustados := 0
	for esp in veg:
		var arr: PackedFloat32Array = veg[esp]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 6):
			var p := Vector2(arr[i], arr[i + 2])
			if _na_pista(p, 2.0):
				tirados += 1
				continue
			# árvore nascendo em calçada/pátio (piso rente ao chão) não existe
			var pv: float = r.pavimento(p.x, p.y)
			if pv > -INF and absf(pv - altura(p.x, p.y, h0)) < 1.0 and not esp in ["flores"]:
				tirados += 1
				continue
			var dy := altura(p.x, p.y) - altura(p.x, p.y, h0)
			var item := arr.slice(i, i + 6)
			if absf(dy) > 0.01:
				item[1] += dy
				ajustados += 1
			out.append_array(item)
		veg[esp] = out
	FileAccess.open(DIR + "vegetacao.dat", FileAccess.WRITE).store_var(veg)
	var dec_t := 0
	for esp in d.decor:
		var arr: PackedFloat32Array = d.decor[esp]
		var out := PackedFloat32Array()
		for i in range(0, arr.size(), 6):
			var p := Vector2(arr[i], arr[i + 2])
			if _na_pista(p, 0.3) and absf(arr[i + 1] - altura(p.x, p.y, h0)) < 1.5:
				dec_t += 1
				continue
			var item := arr.slice(i, i + 6)
			var dy := altura(p.x, p.y) - altura(p.x, p.y, h0)
			if absf(item[1] - altura(p.x, p.y, h0)) < 1.5:
				item[1] += dy
			out.append_array(item)
		d.decor[esp] = out
	var carros: PackedFloat32Array = d.get("carros", PackedFloat32Array())
	for i in range(0, carros.size(), 7):
		var dy := altura(carros[i], carros[i + 2]) - altura(carros[i], carros[i + 2], h0)
		if absf(carros[i + 1] - altura(carros[i], carros[i + 2], h0)) < 1.5:
			carros[i + 1] += dy
	d["carros"] = carros
	var loot = d.loot
	for i in loot.size():
		var p: Vector3 = loot[i]
		if absf(p.y - altura(p.x, p.z, h0)) < 1.2:
			p.y += altura(p.x, p.z) - altura(p.x, p.z, h0)
			loot[i] = p
	d.loot = loot
	print("VEGETAÇÃO tirada da pista=%d reassentada=%d enfeites tirados da pista=%d" % [tirados, ajustados, dec_t])

# ------------------------------------------------------------ gravar
func _salvar(mascara: PackedByteArray, d: Dictionary) -> void:
	var limpas: Array = []
	for est in estradas:
		var e2 := {"pts": est.pts, "width": est.width, "kind": est.kind, "nivel": est.nivel}
		if est.has("larguras"):
			e2["larguras"] = est.larguras
		limpas.append(e2)
	estradas = limpas
	FileAccess.open(DIR + "estradas.dat", FileAccess.WRITE).store_var({"estradas": estradas, "pontes": pontes})
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.WRITE)
	f.store_32(n)
	f.store_buffer(h.to_byte_array())
	f.close()
	FileAccess.open(DIR + "estrada_mascara.bin", FileAccess.WRITE).store_buffer(mascara)
	FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE).store_var(d)

func _malhas(mascara: PackedByteArray) -> void:
	var rel = Relevo.new()
	rel.h = h
	rel.river_level = r.rio
	rel.splat = FileAccess.get_file_as_bytes(DIR + "splat.bin")
	rel.road_mask = mascara
	rel.road_profiles = estradas
	rel.bridges = pontes
	load("res://tools/yamato/gerar_malhas.gd").new().gerar(rel, DIR)

## Colisão do asfalto: todas as faces da superfície "estrada" de cada setor.
func _colisao_asfalto() -> void:
	var total := 0
	for cz in L.CHUNKS:
		for cx in L.CHUNKS:
			var caminho := DIR + "terreno/c_%02d_%02d.res" % [cx, cz]
			var saida := DIR + "colisao/e_%02d_%02d.res" % [cx, cz]
			var faces := PackedVector3Array()
			if FileAccess.file_exists(caminho):
				var m: ArrayMesh = load(caminho)
				for s in m.get_surface_count():
					if m.surface_get_name(s) != "estrada":
						continue
					var a := m.surface_get_arrays(s)
					var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
					var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
					for k in idx:
						faces.append(vs[k])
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

# ------------------------------------------------------------ passagens em cercas
## Tira dos ladrilhos (perto/longe) e da colisão as faces da cerca/mureta que fica na pista.
func _abrir_passagens() -> void:
	if passagens.is_empty():
		return
	var volumes: Array = []   # [a 2D, b 2D, meia largura, y0, y1]
	for ps in passagens:
		var pts: PackedVector3Array = ps[0]
		for k in pts.size() - 1:
			var y := minf(altura(pts[k].x, pts[k].z), altura(pts[k + 1].x, pts[k + 1].z))
			volumes.append([v2(pts[k]), v2(pts[k + 1]), float(ps[1]), y + 0.15, y + 8.0])
	var total := 0
	for arq in DirAccess.get_files_at(DIR + "construcoes"):
		if not arq.ends_with(".res"):
			continue
		var m: ArrayMesh = load(DIR + "construcoes/" + arq)
		if not _toca(m.get_aabb(), volumes):
			continue
		var res := _filtrar(m, volumes)
		if res[1] > 0:
			ResourceSaver.save(res[0], DIR + "construcoes/" + arq, ResourceSaver.FLAG_COMPRESS)
			total += res[1]
	var col := 0
	for arq in DirAccess.get_files_at(DIR + "colisao"):
		if not arq.begins_with("s_") or not arq.ends_with(".res"):
			continue
		var forma: ConcavePolygonShape3D = load(DIR + "colisao/" + arq)
		var f := forma.get_faces()
		var ok := PackedVector3Array()
		var tirou := 0
		for k in range(0, f.size(), 3):
			if _na_passagem((f[k] + f[k + 1] + f[k + 2]) / 3.0, volumes):
				tirou += 1
				continue
			ok.append(f[k])
			ok.append(f[k + 1])
			ok.append(f[k + 2])
		if tirou > 0:
			forma.set_faces(ok)
			ResourceSaver.save(forma, DIR + "colisao/" + arq, ResourceSaver.FLAG_COMPRESS)
			col += tirou
	print("PASSAGENS faces visuais tiradas=%d faces de colisão tiradas=%d" % [total, col])

func _toca(ab: AABB, volumes: Array) -> bool:
	for v in volumes:
		var a: Vector2 = v[0]
		var b: Vector2 = v[1]
		var rr: float = v[2]
		var caixa := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * rr, (a - b).abs() + Vector2.ONE * rr * 2.0)
		if caixa.intersects(Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z)):
			return true
	return false

func _na_passagem(c: Vector3, volumes: Array) -> bool:
	for v in volumes:
		if c.y < float(v[3]) or c.y > float(v[4]):
			continue
		var p := Vector2(c.x, c.z)
		if Geometry2D.get_closest_point_to_segment(p, v[0], v[1]).distance_to(p) < float(v[2]):
			return true
	return false

func _filtrar(m: ArrayMesh, volumes: Array) -> Array:
	var nova := ArrayMesh.new()
	var removidos := 0
	for s in m.get_surface_count():
		var arrays := m.surface_get_arrays(s)
		var fmt := m.surface_get_format(s)
		var vtx: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ind: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ind.is_empty():
			ind.resize(vtx.size())
			for i in vtx.size():
				ind[i] = i
		var ok := PackedInt32Array()
		for i in range(0, ind.size(), 3):
			if _na_passagem((vtx[ind[i]] + vtx[ind[i + 1]] + vtx[ind[i + 2]]) / 3.0, volumes):
				removidos += 1
				continue
			ok.append(ind[i])
			ok.append(ind[i + 1])
			ok.append(ind[i + 2])
		if ok.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = ok
		var flags := fmt & ~(Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_INDEX)
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		nova.surface_set_name(nova.get_surface_count() - 1, m.surface_get_name(s))
	return [nova, removidos]

# ------------------------------------------------------------ pátios de concreto
## Pátios em placas de 20 m (gerar_construcoes.patio): uma correção antiga tirou as placas
## que ficavam em cima da estrada e sobraram buracos de grama. Com a estrada fora do pátio,
## as placas que faltam voltam (mesma grade, mesmo tom alternado, topo no nível das vizinhas).
var _placas_novas: Array = []   # [centro 3D (topo), giro, cor]

func _patios() -> void:
	var pois := {"base": [L.poi_position("base"), Vector2(180, 180), Color("9d9e92"), -1.0],
		"tanaka": [L.poi_position("tanaka") + Vector2(0, 5), Vector2(240, 200), Color("a3a39d"), 0.0]}
	for id in pois:
		var c: Vector2 = pois[id][0]
		var tam: Vector2 = pois[id][1]
		var cor: Color = pois[id][2]
		var giro: float = pois[id][3]
		if giro < 0.0:
			# giro discreto (direção do mar em 24 passos): o que mais casa com as placas existentes
			var melhor := -1.0
			var nota := -1
			for k in 24:
				var d := Vector2(cos(TAU * k / 24.0), sin(TAU * k / 24.0))
				var g := deg_to_rad(rad_to_deg(atan2(d.x, d.y)))
				var cont := 0
				for placa in _grade_patio(c, tam, g):
					if _tem_placa(placa[0]):
						cont += 1
				if cont > nota:
					nota = cont
					melhor = g
			giro = melhor
		var faltam := 0
		var placas := _grade_patio(c, tam, giro)
		for placa in placas:
			var p: Vector2 = placa[0]
			if _tem_placa(p) or r.contar_paredes(p.x, p.y, 8.0) > 0:
				continue
			# topo = mediana das vizinhas existentes
			var tops: Array = []
			for o in [Vector2(20, 0), Vector2(-20, 0), Vector2(0, 20), Vector2(0, -20)]:
				var q: Vector2 = p + (o as Vector2).rotated(-giro)
				var t := _topo_placa(q)
				if t > -INF:
					tops.append(t)
			if tops.size() < 2:
				continue
			tops.sort()
			var topo: float = tops[tops.size() / 2]
			var tom := cor.darkened(0.025) if placa[1] else cor
			_placas_novas.append([Vector3(p.x, topo, p.y), giro, tom])
			faltam += 1
			# o raster passa a ver o piso (a ponta da estrada para na borda dele)
			for dz in range(-10, 11):
				for dx in range(-10, 11):
					var q: Vector2 = p + Vector2(dx, dz).rotated(-giro)
					var i: int = r.celula(q.x, q.y)
					r.c_max[i] = maxf(r.c_max[i], topo)
					r.c_min[i] = minf(r.c_min[i], topo)
					r.c_tipo[i] |= 4
		log_txt.append("PÁTIO %s: giro %.0f°, %d placas, %d buracos preenchidos" % [id, rad_to_deg(giro), placas.size(), faltam])

## Centros das placas (como gerar_construcoes.patio) e o tom alternado.
func _grade_patio(c: Vector2, tam: Vector2, giro: float) -> Array:
	var b := Vector2(cos(giro), -sin(giro))
	var f := Vector2(sin(giro), cos(giro))
	var nx := int(ceil(tam.x / 20.0))
	var nz := int(ceil(tam.y / 20.0))
	var out: Array = []
	for i in nx:
		for j in nz:
			out.append([c + b * (i - (nx - 1) * 0.5) * 20.0 + f * (j - (nz - 1) * 0.5) * 20.0, (i + j) % 2 == 1])
	return out

func _tem_placa(p: Vector2) -> bool:
	var achou := 0
	for o in [Vector2.ZERO, Vector2(5, 5), Vector2(-5, 5), Vector2(5, -5), Vector2(-5, -5)]:
		var i: int = r.celula(p.x + o.x, p.y + o.y)
		if r.c_tipo[i] & 4 and absf(r.c_max[i] - altura(p.x + o.x, p.y + o.y)) < 3.0:
			achou += 1
	return achou >= 2

func _topo_placa(p: Vector2) -> float:
	var vals: Array = []
	for o in [Vector2.ZERO, Vector2(4, 4), Vector2(-4, 4), Vector2(4, -4), Vector2(-4, -4)]:
		var i: int = r.celula(p.x + o.x, p.y + o.y)
		if r.c_tipo[i] & 4 and absf(r.c_max[i] - altura(p.x + o.x, p.y + o.y)) < 3.0:
			vals.append(r.c_max[i])
	if vals.size() < 2:
		return -INF
	vals.sort()
	return vals[vals.size() / 2]

## Acrescenta as placas aos ladrilhos (perto e longe) e à colisão das construções.
func _gravar_patios() -> void:
	if _placas_novas.is_empty():
		return
	const TILE := 125.0
	var usados: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var por_tile := {}
	for pl in _placas_novas:
		var c: Vector3 = pl[0]
		var t := Vector2i(clampi(int((c.x + L.MAP_SIZE * 0.5) / TILE), 0, 23), clampi(int((c.z + L.MAP_SIZE * 0.5) / TILE), 0, 23))
		if not por_tile.has(t):
			por_tile[t] = []
		por_tile[t].append(pl)
	for t in por_tile:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var faces := PackedVector3Array()
		for pl in por_tile[t]:
			var topo: Vector3 = pl[0]
			var b := Basis(Vector3.UP, float(pl[1]))
			var centro := topo - Vector3(0, 0.6, 0)
			var e := [b.x * 10.025, b.y * 0.6, b.z * 10.025]
			for i in 3:
				var u: Vector3 = e[(i + 1) % 3]
				var v: Vector3 = e[(i + 2) % 3]
				for sg in [1.0, -1.0]:
					var q: Vector3 = centro + e[i] * sg
					var nrm: Vector3 = (e[i] as Vector3).normalized() * sg
					var pts := [q - u - v, q + u - v, q + u + v, q - u + v] if sg < 0 else [q - u - v, q - u + v, q + u + v, q + u - v]
					for k in [0, 1, 2, 0, 2, 3]:
						st.set_normal(nrm)
						st.set_color((pl[2] as Color).darkened(0.12) if nrm.y < -0.5 else pl[2])
						st.add_vertex(pts[k])
						faces.append(pts[k])
		st.index()
		var extra := st.commit_to_arrays()
		for prefixo in ["n_", "f_"]:
			var caminho := DIR + "construcoes/%s%02d_%02d.res" % [prefixo, t.x, t.y]
			# só ladrilho que faz parte do mapa: na pasta há arquivos do mapa antigo de 4 km
			if not t in (usados.tiles if prefixo == "n_" else usados.far) or not FileAccess.file_exists(caminho):
				continue
			var m: ArrayMesh = load(caminho)
			var nome := "fosco"
			if prefixo == "f_":
				nome = m.surface_get_name(0)
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, extra)
			m.surface_set_name(m.get_surface_count() - 1, nome)
			ResourceSaver.save(m, caminho, ResourceSaver.FLAG_COMPRESS)
		var col := DIR + "colisao/s_%02d_%02d.res" % [t.x, t.y]
		var forma: ConcavePolygonShape3D = load(col) if FileAccess.file_exists(col) else ConcavePolygonShape3D.new()
		forma.backface_collision = true
		var todas := forma.get_faces()
		todas.append_array(faces)
		forma.set_faces(todas)
		ResourceSaver.save(forma, col, ResourceSaver.FLAG_COMPRESS)
	print("PÁTIOS placas recolocadas=%d em %d ladrilhos" % [_placas_novas.size(), por_tile.size()])
