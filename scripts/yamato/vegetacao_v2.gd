extends RefCounted
## Vegetação V2 do Yamatō: árvores estilizadas semirrealistas (originais), geradas por código.
## Independente da V1 (vegetacao_yamato.gd, maps/yamato/veg/): grava em maps/yamato/veg_v2/.
##
## Cada malha tem até duas superfícies, cada uma com um material compartilhado por TODAS as
## espécies (2 materiais no jogo inteiro):
##   "casca"  — troncos, galhos e raízes: opaco, textura de casca 256² que repete + normal map leve.
##   "folhas" — cartões de folhagem com recorte (alpha scissor) num atlas 512² de 4 regiões e
##              miolos opacos da copa (UV.x < 0 = sólido, sem textura): o miolo tapa a copa por
##              dentro, então poucos cartões bastam para a silhueta recortada (pouco overdraw).
## COLOR.rgb = cor (linear), COLOR.a = peso do vento (0 na base do tronco, 1 nas folhas).
## INSTANCE_CUSTOM = tom da instância (rgb ~0,5) + fase (a), igual à V1.
## LOD 0 (perto) … 3 (silhueta distante). Variantes por semente determinística.

const DIR := "res://maps/yamato/veg_v2/"
const LODS := 4
## Espécies com modelo V2 (as demais continuam com a malha V1).
const ESPECIES := ["folhosa", "sakura", "pinheiro", "conifera", "palmeira", "pinheiro_neve", "arvore_morta", "outono"]
const VARIANTES := 3
## Regiões do atlas de folhas (UV): ampla, sakura, pinho, folha de palmeira.
const REG := [Rect2(0, 0, 0.5, 0.5), Rect2(0.5, 0, 0.5, 0.5), Rect2(0, 0.5, 0.5, 0.5), Rect2(0.5, 0.5, 0.5, 0.5)]
const AMPLA := 0
const FLOR := 1
const PINHO := 2
const PALMA := 3

static func malha(especie: String, lod: int, variante := 0) -> ArrayMesh:
	var c := Arvore.new(lod)
	c.rng.seed = hash(especie) * 31 + variante * 7919 + 17
	match especie:
		"folhosa": c.copa_larga(Paleta.temperada(), false)
		"outono": c.copa_larga(Paleta.outono(), true)
		"sakura": c.sakura()
		"pinheiro": c.pinheiro(false, 1.0)
		"conifera": c.pinheiro(false, 1.12)
		"pinheiro_neve": c.pinheiro(true, 1.12)
		"palmeira": c.palmeira()
		"arvore_morta": c.queimada()
	return c.fechar()

## Materiais compartilhados (um de casca, um de folhas). vento: 0 desliga (qualidade Baixo).
## Silhueta leve (~90 triângulos) das copas largas, para o "longe" no Baixo/Médio: a LOD3
## tem ~255 e o mapa mostra milhares delas (no celular fraco isso pesava 100–330 mil
## triângulos). Mesma paleta e proporção da LOD3; feita de 4 miolos lisos.
const LEVES := ["folhosa", "outono", "sakura"]

static func silhueta_leve(especie: String) -> ArrayMesh:
	var c := Arvore.new(3)
	c.rng.seed = hash(especie) * 31 + 17
	match especie:
		"folhosa": c.copa_leve(Paleta.temperada(), 4.0, 1.9, Vector3(3.0, 2.1, 3.0))
		"outono": c.copa_leve(Paleta.outono(), 4.0, 1.9, Vector3(3.0, 2.1, 3.0))
		"sakura": c.copa_leve(Paleta.sakura(), 2.7, 1.6, Vector3(3.5, 1.6, 3.5))
	return c.fechar()

static func materiais(vento: float) -> Dictionary:
	var casca := ShaderMaterial.new()
	casca.shader = preload("res://scripts/yamato/veg_v2_casca.gdshader")
	casca.set_shader_parameter("casca", load(DIR + "casca.res"))
	casca.set_shader_parameter("casca_n", load(DIR + "casca_n.res"))
	casca.set_shader_parameter("vento", vento)
	var folhas := ShaderMaterial.new()
	folhas.shader = preload("res://scripts/yamato/veg_v2_folhas.gdshader")
	folhas.set_shader_parameter("folhas", load(DIR + "folhas.res"))
	folhas.set_shader_parameter("vento", vento)
	return {"casca": casca, "folhas": folhas}

static func aplicar(m: Mesh, mats: Dictionary) -> void:
	for s in m.get_surface_count():
		var nome := (m as ArrayMesh).surface_get_name(s)
		if mats.has(nome):
			m.surface_set_material(s, mats[nome])

class Paleta:
	var casca_a: Color
	var casca_b: Color
	var base: Color
	var topo: Color
	var escuro: Color
	var regiao := AMPLA
	static func temperada() -> Paleta:
		var p := Paleta.new()
		p.casca_a = Color("4e3726"); p.casca_b = Color("7b5a40")
		p.base = Color("3f8a2e"); p.topo = Color("b5dc55"); p.escuro = Color("1f4a22")
		return p
	static func outono() -> Paleta:
		var p := Paleta.new()
		p.casca_a = Color("5b4532"); p.casca_b = Color("9a8061")
		p.base = Color("e0731c"); p.topo = Color("ffc23a"); p.escuro = Color("8a3410")
		return p
	static func sakura() -> Paleta:
		var p := Paleta.new()
		p.casca_a = Color("3e2622"); p.casca_b = Color("6e4740")
		p.base = Color("e88db5"); p.topo = Color("ffe0ee"); p.escuro = Color("a94f7d")
		p.regiao = FLOR
		return p

class Arvore:
	var lod := 0
	var rng := RandomNumberGenerator.new()
	var casca := SurfaceTool.new()
	var folhas := SurfaceTool.new()
	var _tem_casca := false
	var _tem_folhas := false
	static var _ico := {}

	func _init(p_lod: int) -> void:
		lod = p_lod
		casca.begin(Mesh.PRIMITIVE_TRIANGLES)
		folhas.begin(Mesh.PRIMITIVE_TRIANGLES)

	func fechar() -> ArrayMesh:
		var m := ArrayMesh.new()
		if _tem_casca:
			casca.index()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, casca.commit_to_arrays())
			m.surface_set_name(m.get_surface_count() - 1, "casca")
		if _tem_folhas:
			folhas.index()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, folhas.commit_to_arrays())
			m.surface_set_name(m.get_surface_count() - 1, "folhas")
		return m

	# ------------------------------------------------------------ geometria base
	func _v(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, cor: Color) -> void:
		st.set_normal(n)
		st.set_uv(uv)
		st.set_color(cor)
		st.add_vertex(p)

	## Curva orgânica de a na direção dir: arco (dobra) + ruído lateral crescente.
	func curva(a: Vector3, dir: Vector3, comp: float, n: int, dobra: Vector3, ruido: float) -> Array[Vector3]:
		var pts: Array[Vector3] = []
		var lado := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		var lado2 := dir.cross(lado).normalized()
		var f1 := rng.randf() * TAU
		var f2 := rng.randf() * TAU
		for k in n + 1:
			var t := float(k) / n
			var desvio := (lado * sin(t * 3.1 + f1) + lado2 * sin(t * 2.3 + f2)) * ruido * t * comp
			pts.append(a + dir * comp * t + dobra * sin(t * PI * 0.5) * t + desvio)
		return pts

	## Tubo por transporte paralelo. raios por ponto. peso do vento de w0 a w1.
	## flare > 0: base com raízes de contraforte (lóbulos), que somem até 25% do tubo.
	func tubo(pts: Array[Vector3], raios: Array[float], lados: int, cor0: Color, cor1: Color, w0: float, w1: float, flare := 0.0, tampa := true) -> void:
		_tem_casca = true
		var n := pts.size()
		cor0 = cor0.srgb_to_linear()
		cor1 = cor1.srgb_to_linear()
		var tang: Array[Vector3] = []
		for s in n:
			var d := pts[mini(s + 1, n - 1)] - pts[maxi(s - 1, 0)]
			tang.append(d.normalized() if d.length_squared() > 1e-8 else Vector3.UP)
		var x := tang[0].cross(Vector3.FORWARD if absf(tang[0].y) > 0.9 else Vector3.UP).normalized()
		var aneis: Array = []
		var v_acc := 0.0
		var fase := rng.randf() * TAU
		var lobos := 3 + rng.randi() % 2
		for s in n:
			if s > 0:
				x = (x - tang[s] * x.dot(tang[s])).normalized()
				v_acc += pts[s].distance_to(pts[s - 1]) / maxf(TAU * raios[s] * 0.5, 0.05)
			var z := x.cross(tang[s]).normalized()
			var t := float(s) / (n - 1)
			var anel: Array = []
			for i in lados + 1:
				var ang := TAU * i / lados
				var nrm := x * cos(ang) + z * sin(ang)
				var r := raios[s]
				if flare > 0.0:
					var k := clampf(1.0 - t / 0.25, 0.0, 1.0)
					var l := 0.5 + 0.5 * sin(ang * lobos + fase)
					r *= 1.0 + flare * k * k * l * l
				# irregularidade suave (tronco não é cilindro perfeito)
				r *= 1.0 + 0.06 * sin(ang * 3.0 + t * 7.0 + fase)
				anel.append([pts[s] + nrm * r, nrm, Vector2(float(i) / lados * maxf(round(raios[s] * 6.0), 1.0), v_acc)])
			aneis.append([anel, cor0.lerp(cor1, t), lerpf(w0, w1, t)])
		for s in n - 1:
			for i in lados:
				var q := []
				for par in [[s, i], [s, i + 1], [s + 1, i], [s + 1, i + 1]]:
					var a: Array = aneis[par[0]]
					var vtx: Array = a[0][par[1]]
					# oclusão: mais escuro perto do chão
					var ao := clampf(0.55 + (vtx[0] as Vector3).y * 0.25, 0.55, 1.0)
					q.append([vtx[0], vtx[1], vtx[2], Color((a[1] as Color) * ao, a[2])])
				for k in [0, 2, 1, 1, 2, 3]:
					_v(casca, q[k][0], q[k][1], q[k][2], q[k][3])
		if tampa:
			var ult: Array = aneis[n - 1]
			var centro := pts[n - 1] + tang[n - 1] * raios[n - 1] * 0.3
			for i in lados:
				var a: Array = ult[0][i]
				var b: Array = ult[0][i + 1]
				for vv in [[centro, Vector2(0.5, 0.5)], [b[0], b[2]], [a[0], a[2]]]:
					_v(casca, vv[0], tang[n - 1], vv[1], Color(ult[1], ult[2]))

	func ico(sub: int) -> Array:
		if _ico.has(sub):
			return _ico[sub]
		var t := (1.0 + sqrt(5.0)) / 2.0
		var vs: Array[Vector3] = []
		for p in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t],
				[t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
			vs.append(Vector3(p[0], p[1], p[2]).normalized())
		var fs := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
			[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11],
			[6, 2, 10], [8, 6, 7], [9, 8, 1]]
		for s in sub:
			var novas := []
			var meio := {}
			for f in fs:
				var m := []
				for k in 3:
					var a: int = f[k]
					var b: int = f[(k + 1) % 3]
					var chave := Vector2i(mini(a, b), maxi(a, b))
					if not meio.has(chave):
						vs.append(((vs[a] + vs[b]) * 0.5).normalized())
						meio[chave] = vs.size() - 1
					m.append(meio[chave])
				novas.append([f[0], m[0], m[2]])
				novas.append([f[1], m[1], m[0]])
				novas.append([f[2], m[2], m[1]])
				novas.append([m[0], m[1], m[2]])
			fs = novas
		_ico[sub] = [vs, fs]
		return _ico[sub]

	## Cor da folhagem num ponto: degradê baixo→alto da copa e oclusão para dentro.
	func _cor_folha(p: Vector3, centro: Vector3, faixa: Vector2, pal: Paleta, fora: float) -> Color:
		var t := clampf((p.y - faixa.x) / maxf(faixa.y - faixa.x, 0.1), 0.0, 1.0)
		var c := pal.base.lerp(pal.topo, smoothstep(0.2, 1.0, t))
		c = pal.escuro.lerp(c, clampf(0.35 + fora * 0.65 + t * 0.2, 0.0, 1.0))
		return c.srgb_to_linear()

	## Miolo opaco irregular (tapa a copa por dentro e dá volume na distância).
	func miolo(c: Vector3, raio: Vector3, sub: int, centro: Vector3, faixa: Vector2, pal: Paleta, escurecer := 0.0) -> void:
		_tem_folhas = true
		var d := ico(sub)
		var vs: Array = d[0]
		var fase := rng.randf() * 10.0
		for f in d[1]:
			for k in [0, 2, 1]:
				var u: Vector3 = vs[f[k]]
				var bump := 1.0 + sin(u.x * 5.1 + fase) * cos(u.z * 4.3 + fase) * 0.1 + sin(u.y * 6.7 + fase) * 0.06
				var p := c + Vector3(u.x * raio.x, u.y * raio.y, u.z * raio.z) * bump
				var nc := (p - centro).normalized()
				var nrm := u.lerp(nc, 0.7).normalized().lerp(Vector3.UP, 0.2).normalized()
				var cor := _cor_folha(p, centro, faixa, pal, clampf(0.5 + u.dot(nc) * 0.5, 0.0, 1.0)).darkened(escurecer)
				_v(folhas, p, nrm, Vector2(-1, -1), Color(cor, 0.85))

	## Cartão de folhagem (quad) no atlas, normal "da copa" para luz macia.
	func cartao(p: Vector3, normal: Vector3, giro: float, tam: Vector2, regiao: int, cor: Color, centro: Vector3, peso := 1.0) -> void:
		_tem_folhas = true
		var t1 := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
		var t2 := normal.cross(t1).normalized()
		var r1 := t1 * cos(giro) + t2 * sin(giro)
		var r2 := normal.cross(r1).normalized()
		var reg: Rect2 = REG[regiao]
		var cantos := [p - r1 * tam.x * 0.5 - r2 * tam.y * 0.5, p + r1 * tam.x * 0.5 - r2 * tam.y * 0.5,
			p + r1 * tam.x * 0.5 + r2 * tam.y * 0.5, p - r1 * tam.x * 0.5 + r2 * tam.y * 0.5]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		if rng.randf() < 0.5:
			uvs = [Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			var q: Vector3 = cantos[k]
			var nrm := ((q - centro).normalized() * 0.75 + normal * 0.25 + Vector3.UP * 0.2).normalized()
			_v(folhas, q, nrm, reg.position + (uvs[k] as Vector2) * reg.size, Color(cor, peso))

	## Tufo ("cacho" de folhagem): casca de cartões virados para fora em volta de um miolo
	## pequeno e escuro. Os cartões fazem a silhueta recortada; o miolo só tapa o fundo.
	func tufo(c: Vector3, r: float, centro: Vector3, faixa: Vector2, pal: Paleta, achatado := 0.8) -> void:
		var n_cart: int = [11, 6, 3, 0][lod]
		if lod >= 2:
			miolo(c, Vector3(r * 0.95, r * 0.75 * achatado / 0.8, r * 0.95), 0, centro, faixa, pal, 0.02)
		else:
			miolo(c - Vector3(0, r * 0.1, 0), Vector3(r * 0.62, r * 0.48 * achatado / 0.8, r * 0.62), 0, centro, faixa, pal, 0.22)
		# pontos espalhados na meia esfera de cima (Fibonacci com ruído): cobertura sem buracos
		for k in n_cart:
			var y := 1.0 - (k + 0.5) / n_cart * 1.35
			var rr := sqrt(maxf(1.0 - y * y, 0.0))
			var th := k * 2.39996 + rng.randf_range(-0.3, 0.3)
			var u := Vector3(cos(th) * rr, y, sin(th) * rr).normalized()
			var p := c + Vector3(u.x * r, u.y * r * achatado, u.z * r) * rng.randf_range(0.7, 0.92)
			var fora := clampf(0.55 + (p - centro).normalized().dot(u) * 0.45, 0.0, 1.0)
			var cor := _cor_folha(p, centro, faixa, pal, fora).lightened(rng.randf_range(-0.04, 0.06))
			var nrm := (u * 0.8 + Vector3(rng.randf_range(-0.3, 0.3), 0.35, rng.randf_range(-0.3, 0.3))).normalized()
			var t := r * rng.randf_range(1.05, 1.3)
			cartao(p, nrm, rng.randf() * TAU, Vector2(t, t), pal.regiao, cor, centro)

	## Pontos de tufo na superfície de um elipsoide de copa (sem os de baixo), com ruído.
	func pontos_copa(centro: Vector3, raio: Vector3, n: int) -> Array:
		var out: Array = []
		for k in n:
			var y := 1.0 - (k + 0.5) / n * 1.55
			var rr := sqrt(maxf(1.0 - y * y, 0.0))
			var th := k * 2.39996 + rng.randf_range(-0.35, 0.35)
			var u := Vector3(cos(th) * rr, y, sin(th) * rr)
			out.append(centro + Vector3(u.x * raio.x, u.y * raio.y, u.z * raio.z) * rng.randf_range(0.8, 1.0))
		return out

	## Galho recursivo. Devolve as pontas em "pontas" ([posição, direção]).
	func ramo(a: Vector3, dir: Vector3, comp: float, r0: float, nivel: int, max_nivel: int, pal: Paleta, w0: float, pontas: Array, sobe := 0.35) -> void:
		var segs: int = [6, 4, 3, 2][lod] if nivel == 0 else [4, 3, 2, 2][lod]
		var lados: int = maxi([7, 5, 4, 3][lod] - nivel * 2, 3)
		var pts := curva(a, dir, comp, segs, Vector3.UP * comp * sobe, 0.12)
		var raios: Array[float] = []
		for k in segs + 1:
			raios.append(lerpf(r0, r0 * 0.3, float(k) / segs))
		tubo(pts, raios, lados, pal.casca_a.lerp(pal.casca_b, 0.4), pal.casca_b, w0, minf(w0 + 0.35, 0.9))
		var fim := pts[segs]
		var dir_fim := (pts[segs] - pts[segs - 1]).normalized()
		if nivel < max_nivel:
			var filhos := 2 + (rng.randi() % 2 if nivel == 0 else 0)
			for f in filhos:
				var t := rng.randf_range(0.5, 0.85) if f < filhos - 1 else 1.0
				var k := clampi(int(t * segs), 1, segs)
				var giro := rng.randf() * TAU
				var lat := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.95 else Vector3.RIGHT
				lat = lat.rotated(dir.normalized(), giro)
				var nd := (dir_fim * 0.7 + lat * 0.6 + Vector3.UP * 0.25).normalized()
				ramo(pts[k], nd, comp * rng.randf_range(0.5, 0.7), raios[k] * 0.8, nivel + 1, max_nivel, pal, minf(w0 + 0.3, 0.9), pontas, sobe)
		else:
			pontas.append([fim, dir_fim])

	# ------------------------------------------------------------ espécies
	## Árvore de copa larga (temperada / outono): tronco curvo com raízes, galhos em 2–3 níveis,
	## copa em tufos sobre as pontas. Dimensões da V1 (altura ~9,5 m, copa ~8 m).
	func copa_larga(pal: Paleta, retorcida: bool) -> void:
		var altura := rng.randf_range(3.6, 4.4)
		var lados: int = [10, 7, 5, 4][lod]
		var segs: int = [9, 6, 4, 2][lod]
		var incl := Vector3(rng.randf_range(-0.25, 0.25), 1.0, rng.randf_range(-0.25, 0.25)).normalized()
		var dobra := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * (1.6 if retorcida else 0.6)
		var pts := curva(Vector3(0, -0.25, 0), incl, altura + 0.6, segs, dobra, 0.06 if not retorcida else 0.16)
		if retorcida:
			# S suave: volta para o eixo no alto
			for k in pts.size():
				var t := float(k) / (pts.size() - 1)
				pts[k] += dobra * (sin(t * TAU) * 0.5)
		var raios: Array[float] = []
		for k in segs + 1:
			var t := float(k) / segs
			raios.append(lerpf(0.52, 0.24, pow(t, 0.8)))
		tubo(pts, raios, lados, pal.casca_a, pal.casca_b, 0.0, 0.25, 0.55 if lod < 2 else 0.25)
		if lod == 0:
			for i in 5:
				var a := TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
				var d := Vector3(cos(a), -0.55, sin(a)).normalized()
				var rp := curva(Vector3(cos(a) * 0.25, 0.45, sin(a) * 0.25), d, rng.randf_range(1.0, 1.5), 4, Vector3(0, -0.2, 0), 0.15)
				var rr: Array[float] = []
				for k in rp.size():
					rr.append(lerpf(0.22, 0.05, float(k) / (rp.size() - 1)))
				tubo(rp, rr, 5, pal.casca_a.darkened(0.15), pal.casca_a, 0.0, 0.0)
		var topo := pts[segs]
		var centro := topo + Vector3(0, 1.9, 0)
		var faixa := Vector2(topo.y - 0.6, topo.y + 4.6)
		var pontas: Array = []
		var nb := 5
		for i in nb:
			var a := TAU * i / nb + rng.randf_range(-0.4, 0.4)
			var k := clampi(segs - 1 - (i % 3), 2, segs)
			var dir := Vector3(cos(a), rng.randf_range(0.45, 0.9), sin(a)).normalized()
			ramo(pts[k], dir, rng.randf_range(2.3, 3.1), raios[k] * 0.62, 0, [1, 1, 0, 0][lod], pal, 0.3, pontas)
		# copa: miolo central pequeno e escuro + tufos na casca da copa e nas pontas dos galhos
		var raio_copa := Vector3(3.0, 2.1, 3.0) * rng.randf_range(0.92, 1.08)
		miolo(centro, raio_copa * 0.62, [1, 1, 0, 0][lod], centro, faixa, pal, 0.3)
		var n_tufos: int = [14, 10, 6, 4][lod]
		var tufos := pontos_copa(centro + Vector3(0, 0.2, 0), raio_copa, n_tufos)
		var passo := 2 if lod >= 1 else 1
		for j in range(0, pontas.size(), passo):
			tufos.append(pontas[j][0] + Vector3(0, 0.3, 0))
		for p: Vector3 in tufos:
			tufo(p, rng.randf_range(1.25, 1.65) * (1.3 if lod >= 2 else 1.0), centro, faixa, pal)

	## Copa leve: tronco de 3 lados e a copa em 4 miolos (um central e três lóbulos).
	func copa_leve(pal: Paleta, altura: float, sobe: float, raio_copa: Vector3) -> void:
		var pts := curva(Vector3(0, -0.25, 0), Vector3.UP, altura + 0.6, 1, Vector3.ZERO, 0.0)
		var raios: Array[float] = [0.5, 0.26]
		tubo(pts, raios, 3, pal.casca_a, pal.casca_b, 0.0, 0.25, 0.0, false)
		var topo := pts[1]
		var centro := topo + Vector3(0, sobe, 0)
		var faixa := Vector2(topo.y - 0.6, topo.y + raio_copa.y * 2.2)
		miolo(centro + Vector3(0, 0.3, 0), raio_copa * Vector3(1.15, 1.25, 1.15), 0, centro, faixa, pal, 0.0)
		var giro := rng.randf() * TAU
		for i in 3:
			var a := giro + TAU * i / 3.0
			var off := Vector3(cos(a) * raio_copa.x * 0.85, -raio_copa.y * 0.1, sin(a) * raio_copa.z * 0.85)
			miolo(centro + off, raio_copa * Vector3(0.62, 0.7, 0.62), 0, centro, faixa, pal, 0.05)

	## Cerejeira: tronco curto e curvo, galhos largos e visíveis, copa larga e baixa, rosada.
	func sakura() -> void:
		var pal := Paleta.sakura()
		var altura := rng.randf_range(2.4, 3.0)
		var lados: int = [10, 7, 5, 4][lod]
		var segs: int = [7, 5, 3, 2][lod]
		var dobra := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 0.9
		var pts := curva(Vector3(0, -0.25, 0), Vector3.UP, altura, segs, dobra, 0.1)
		var raios: Array[float] = []
		for k in segs + 1:
			raios.append(lerpf(0.5, 0.3, float(k) / segs))
		tubo(pts, raios, lados, pal.casca_a, pal.casca_b, 0.0, 0.2, 0.6 if lod < 2 else 0.2)
		var topo := pts[segs]
		var centro := topo + Vector3(0, 1.6, 0)
		var faixa := Vector2(topo.y, topo.y + 3.6)
		var pontas: Array = []
		var nb := 6
		for i in nb:
			var a := TAU * i / nb + rng.randf_range(-0.3, 0.3)
			var dir := Vector3(cos(a), rng.randf_range(0.25, 0.5), sin(a)).normalized()
			ramo(topo - Vector3(0, rng.randf_range(0.0, 0.5), 0), dir, rng.randf_range(2.6, 3.4), 0.21, 0, [1, 1, 0, 0][lod], pal, 0.25, pontas, 0.2)
		var raio_copa := Vector3(3.5, 1.6, 3.5)
		miolo(centro, raio_copa * 0.6, [1, 1, 0, 0][lod], centro, faixa, pal, 0.25)
		var tufos := pontos_copa(centro + Vector3(0, 0.1, 0), raio_copa, [14, 10, 6, 4][lod])
		var passo := 2 if lod >= 1 else 1
		for j in range(0, pontas.size(), passo):
			tufos.append(pontas[j][0] + Vector3(0, 0.25, 0))
		for p: Vector3 in tufos:
			tufo(p, rng.randf_range(1.15, 1.5) * (1.3 if lod >= 2 else 1.0), centro, faixa, pal, 0.62)

	## Pinheiro / abeto: tronco reto afinando e camadas em saia cônica: cartões de ramo de agulhas
	## inclinados para baixo em volta de um cone escuro. Com neve: o lado de cima de cada ramo
	## (perto do tronco) clareia para branco e o cone ganha topo nevado.
	func pinheiro(neve: bool, escala: float) -> void:
		var casca_a := Color("3f2b20")
		var casca_b := Color("6a4a35")
		var verde := Color("2b6338") if not neve else Color("24533f")
		var verde_c := Color("63a64e") if not neve else Color("4f8a66")
		var escuro := Color("13301d")
		var branco := Color("eef5ff").srgb_to_linear()
		var altura := rng.randf_range(9.0, 10.5) * escala
		var lados: int = [9, 6, 5, 4][lod]
		var segs: int = [8, 5, 3, 2][lod]
		var pts := curva(Vector3(0, -0.25, 0), Vector3.UP, altura, segs, Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)), 0.02)
		var raios: Array[float] = []
		for k in segs + 1:
			raios.append(lerpf(0.42 * escala, 0.06, float(k) / segs))
		tubo(pts, raios, lados, casca_a, casca_b, 0.0, 0.35, 0.35 if lod < 2 else 0.15)
		var camadas: int = [8, 6, 4, 3][lod]
		var base_y := altura * 0.2
		var topo_eixo := pts[segs]
		for c in camadas:
			var t := float(c) / (camadas - 1)
			var y := lerpf(base_y, altura * 0.86, t)
			var raio := lerpf(3.3, 0.75, pow(t, 0.85)) * escala * rng.randf_range(0.92, 1.08)
			var queda := raio * 0.55
			var eixo := Vector3(topo_eixo.x * t, y, topo_eixo.z * t)
			var cor_c := verde.lerp(verde_c, t * 0.6).srgb_to_linear()
			# cone escuro: tapa o interior e dá a silhueta à distância
			_cone(eixo + Vector3(0, -queda, 0), raio * (0.82 if lod < 3 else 1.0), queda + raio * 0.35, [10, 8, 6, 6][lod],
				escuro.lerp(verde, 0.35).srgb_to_linear(), cor_c, branco if neve else Color(-1, 0, 0))
			if lod == 3:
				continue
			var ramos: int = [10, 8, 6, 0][lod]
			var giro0 := rng.randf() * TAU
			for r in ramos:
				var a := giro0 + TAU * r / ramos + rng.randf_range(-0.15, 0.15)
				var d := Vector3(cos(a), 0, sin(a))
				var comp := raio * rng.randf_range(0.9, 1.08)
				if lod == 0 and r % 2 == 0:
					var bp: Array[Vector3] = [eixo, eixo + d * comp * 0.5 + Vector3(0, -queda * 0.3, 0), eixo + d * comp * 0.9 + Vector3(0, -queda * 0.85, 0)]
					var br: Array[float] = [0.06 * escala, 0.04, 0.015]
					tubo(bp, br, 3, casca_a, casca_b, 0.3, 0.8, 0.0, false)
				# cartão do ramo: do tronco até a ponta, inclinado como a saia
				var meio := eixo + d * comp * 0.52 + Vector3(0, -queda * 0.5, 0)
				var desce := (d * comp - Vector3(0, queda, 0)).normalized()
				var nrm := desce.cross(d.cross(Vector3.UP)).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
				var larg := TAU * comp * 0.5 / ramos * 1.9
				var cc := cor_c.lightened(rng.randf_range(-0.05, 0.05))
				_ramo_agulhas(meio, desce, nrm, Vector2(larg, comp * 1.08), cc, branco if neve else Color(-1, 0, 0))
		# ponta
		var pal_p := Paleta.new()
		pal_p.base = verde; pal_p.topo = verde_c; pal_p.escuro = escuro
		_cone(topo_eixo + Vector3(0, -0.6, 0), 0.55, 1.9, 6, verde.srgb_to_linear(), verde_c.srgb_to_linear(), branco if neve else Color(-1, 0, 0))

	## Cone de folhagem opaco (UV sólido). neve.r >= 0: o topo clareia para branco.
	func _cone(base: Vector3, r: float, alt: float, lados: int, cor_base: Color, cor_topo: Color, neve: Color) -> void:
		_tem_folhas = true
		var ponta := base + Vector3(0, alt, 0)
		var fase := rng.randf() * TAU
		for i in lados:
			var a0 := TAU * i / lados + fase
			var a1 := TAU * (i + 1) / lados + fase
			var p0 := base + Vector3(cos(a0), 0, sin(a0)) * r * (1.0 + 0.08 * sin(a0 * 3.0))
			var p1 := base + Vector3(cos(a1), 0, sin(a1)) * r * (1.0 + 0.08 * sin(a1 * 3.0))
			var n0 := (Vector3(cos(a0), r / alt, sin(a0))).normalized()
			var n1 := (Vector3(cos(a1), r / alt, sin(a1))).normalized()
			var ct := cor_topo if neve.r < 0.0 else neve
			_v(folhas, ponta, Vector3.UP, Vector2(-1, -1), Color(ct, 0.7))
			var cb := cor_base if neve.r < 0.0 else cor_base.lerp(neve, 0.25)
			_v(folhas, p1, n1, Vector2(-1, -1), Color(cb, 0.8))
			_v(folhas, p0, n0, Vector2(-1, -1), Color(cb, 0.8))

	## Cartão de ramo de agulhas ao longo de "ao_longo" (v do atlas), com neve no lado do tronco.
	func _ramo_agulhas(meio: Vector3, ao_longo: Vector3, nrm: Vector3, tam: Vector2, cor: Color, neve: Color) -> void:
		_tem_folhas = true
		var lat := nrm.cross(ao_longo).normalized()
		var reg: Rect2 = REG[PINHO]
		var cantos := [meio - lat * tam.x * 0.5 - ao_longo * tam.y * 0.5, meio + lat * tam.x * 0.5 - ao_longo * tam.y * 0.5,
			meio + lat * tam.x * 0.5 + ao_longo * tam.y * 0.5, meio - lat * tam.x * 0.5 + ao_longo * tam.y * 0.5]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			var v: Vector2 = uvs[k]
			var c := cor.darkened(0.25 * (1.0 - v.y))
			if neve.r >= 0.0:
				# neve acumulada só na parte de cima/interna do ramo; a ponta continua verde
				c = c.lerp(neve, 0.9 * (1.0 - smoothstep(0.35, 0.75, v.y)))
			var q: Vector3 = cantos[k]
			var n := (nrm * 0.7 + (q - meio).normalized() * 0.15 + Vector3.UP * 0.25).normalized()
			_v(folhas, cantos[k], n, reg.position + v * reg.size, Color(c, 0.55 + v.y * 0.45))

	## Palmeira: tronco curvo com anéis, coroa de folhas arqueadas (tiras com o atlas de palma).
	func palmeira() -> void:
		var casca_a := Color("6f5233")
		var casca_b := Color("b08a5c")
		var altura := rng.randf_range(7.0, 8.2)
		var lados: int = [9, 6, 5, 4][lod]
		var segs: int = [10, 6, 4, 2][lod]
		var dobra := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 1.6
		var pts := curva(Vector3(0, -0.25, 0), Vector3.UP, altura, segs, dobra, 0.02)
		var raios: Array[float] = []
		for k in segs + 1:
			raios.append(lerpf(0.36, 0.22, float(k) / segs) * (1.0 + (0.08 if k % 2 == 0 else 0.0)))
		tubo(pts, raios, lados, casca_a, casca_b, 0.0, 0.3, 0.3 if lod < 2 else 0.0)
		var topo := pts[segs]
		var n_folhas: int = [11, 8, 6, 5][lod]
		var segs_f: int = [6, 4, 3, 2][lod]
		var verde := Color("3d8a2c")
		var verde_c := Color("9fd24a")
		for f in n_folhas:
			var a := TAU * f / n_folhas + rng.randf_range(-0.2, 0.2)
			var d := Vector3(cos(a), 0, sin(a))
			var comp := rng.randf_range(3.2, 4.0)
			var larg := rng.randf_range(1.0, 1.3)
			var sobe := rng.randf_range(0.5, 1.1)
			var lat := d.cross(Vector3.UP).normalized()
			var cor := verde.lerp(verde_c, rng.randf_range(0.2, 0.7)).srgb_to_linear()
			var ant_l := Vector3.ZERO
			var ant_r := Vector3.ZERO
			for k in segs_f + 1:
				var t := float(k) / segs_f
				# arco: sobe e cai na ponta
				var p := topo + d * comp * t + Vector3(0, sobe * sin(t * PI * 0.8) - t * t * 1.6, 0)
				var w := larg * sin(clampf(t * 1.1 + 0.08, 0.0, 1.0) * PI) * 0.5
				# a folha dobra em V ao longo da nervura
				var l := p - lat * w + Vector3(0, -w * 0.25, 0)
				var r := p + lat * w + Vector3(0, -w * 0.25, 0)
				if k > 0:
					_tem_folhas = true
					var reg: Rect2 = REG[PALMA]
					var v0 := float(k - 1) / segs_f
					var v1 := t
					var nrm := (Vector3.UP + d * 0.2).normalized()
					var c0 := cor.darkened(0.15 * (1.0 - v0))
					var c1 := cor.darkened(0.15 * (1.0 - v1))
					var quad := [[ant_l, Vector2(0, v0), c0], [ant_r, Vector2(1, v0), c0], [r, Vector2(1, v1), c1], [l, Vector2(0, v1), c1]]
					for kk in [0, 1, 2, 0, 2, 3]:
						var q: Array = quad[kk]
						_v(folhas, q[0], nrm, reg.position + (q[1] as Vector2) * reg.size, Color(q[2], 0.5 + (q[1] as Vector2).y * 0.5))
				ant_l = l
				ant_r = r
		if lod <= 1:
			var palc := Paleta.new()
			palc.base = Color("5a3d1e"); palc.topo = Color("8a6232"); palc.escuro = Color("3a2610")
			for k in 4:
				var a := TAU * k / 4.0 + 0.4
				var pc := topo + Vector3(cos(a) * 0.3, -0.35, sin(a) * 0.3)
				miolo(pc, Vector3(0.22, 0.25, 0.22), 0, pc, Vector2(pc.y - 0.3, pc.y + 0.3), palc)

	## Árvore queimada (vulcão): tronco carbonizado retorcido, galhos secos sem folhas,
	## brasas nas rachaduras (cor quente nas faces de baixo dos galhos).
	func queimada() -> void:
		var pal := Paleta.new()
		pal.casca_a = Color("1c1716"); pal.casca_b = Color("3a302c")
		var altura := rng.randf_range(4.0, 5.0)
		var lados: int = [9, 6, 5, 4][lod]
		var segs: int = [8, 5, 3, 2][lod]
		var dobra := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 1.0
		var pts := curva(Vector3(0, -0.25, 0), Vector3.UP, altura, segs, dobra, 0.2)
		var raios: Array[float] = []
		for k in segs + 1:
			raios.append(lerpf(0.42, 0.12, float(k) / segs))
		tubo(pts, raios, lados, pal.casca_a, pal.casca_b, 0.0, 0.1, 0.7 if lod < 2 else 0.2)
		var pontas: Array = []
		for i in 4:
			var a := TAU * i / 4.0 + rng.randf_range(-0.5, 0.5)
			var k := clampi(segs - 1 - i % 3, 1, segs)
			var dir := Vector3(cos(a), rng.randf_range(0.3, 0.8), sin(a)).normalized()
			ramo(pts[k], dir, rng.randf_range(1.8, 2.6), raios[k] * 0.6, 0, [2, 1, 1, 0][lod], pal, 0.15, pontas, 0.15)
		if lod <= 1:
			# brasas: poucas lascas incandescentes na base
			var palb := Paleta.new()
			palb.base = Color("ff6a1a"); palb.topo = Color("ffb13d"); palb.escuro = Color("b83a0a")
			for k in 3:
				var a := TAU * k / 3.0 + 0.3
				var pb := Vector3(cos(a) * 0.45, 0.25 + k * 0.4, sin(a) * 0.45)
				miolo(pb, Vector3(0.08, 0.22, 0.08), 0, pb, Vector2(0, 1), palb)

# ------------------------------------------------------------ texturas (geradas, sem arquivos externos)
static func gerar_texturas() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var folhas := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	folhas.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	_atlas_ampla(folhas, Rect2i(0, 0, 256, 256), rng)
	_atlas_flor(folhas, Rect2i(256, 0, 256, 256), rng)
	_atlas_pinho(folhas, Rect2i(0, 256, 256, 256), rng)
	_atlas_palma(folhas, Rect2i(256, 256, 256, 256), rng)
	_sangrar(folhas)
	folhas.generate_mipmaps()
	_salvar_tex(folhas, DIR + "folhas.res")
	folhas.clear_mipmaps()
	folhas.save_png(DIR + "folhas_previa.png")
	var ruido := FastNoiseLite.new()
	ruido.seed = 7
	ruido.frequency = 0.02
	ruido.fractal_octaves = 4
	var casca := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var altura := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			# sulcos verticais tileáveis (frequência inteira em x) deformados por ruído cilíndrico
			var ax := TAU * x / 256.0
			var nz := ruido.get_noise_3d(cos(ax) * 40.0, y * 0.9, sin(ax) * 40.0)
			var sulco := absf(sin(ax * 7.0 + nz * 3.2))
			var h := pow(sulco, 0.45)
			var placa := 0.5 + 0.5 * ruido.get_noise_3d(cos(ax) * 80.0, y * 2.5, sin(ax) * 80.0)
			var v := lerpf(0.5, 1.0, h) * lerpf(0.88, 1.06, placa)
			casca.set_pixel(x, y, Color(v, v * 0.97, v * 0.93))
			altura.set_pixel(x, y, Color(h, h, h))
	casca.generate_mipmaps()
	_salvar_tex(casca, DIR + "casca.res")
	altura.bump_map_to_normal_map(4.0)
	altura.generate_mipmaps()
	_salvar_tex(altura, DIR + "casca_n.res")

static func _salvar_tex(img: Image, caminho: String) -> void:
	# RGBA8 com mipmaps (512² ≈ 1,4 MB de VRAM): a compressão VRAM fica para o import do export.
	ResourceSaver.save(ImageTexture.create_from_image(img), caminho, ResourceSaver.FLAG_COMPRESS)

## Pixels transparentes herdam a cor do vizinho opaco (sem halo escuro no mipmap).
static func _sangrar(img: Image) -> void:
	var w := img.get_width()
	for passe in 6:
		var copia := img.duplicate() as Image
		for y in w:
			for x in w:
				if copia.get_pixel(x, y).a > 0.0:
					continue
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= w:
						continue
					var c := copia.get_pixel(q.x, q.y)
					if c.a > 0.0:
						img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
						break

static func _pinta(img: Image, x: int, y: int, cor: Color, a: float) -> void:
	if a <= 0.0:
		return
	var atual := img.get_pixel(x, y)
	img.set_pixel(x, y, Color(cor.r, cor.g, cor.b, maxf(atual.a, a)) if a >= atual.a * 0.6 else atual)

## Folha pontuda (elipse afinada) com nervura e borda escura, dentro de reg.
static func _folha(img: Image, reg: Rect2i, c: Vector2, comp: float, larg: float, ang: float, tom: float) -> void:
	var d := Vector2(cos(ang), sin(ang))
	var n := Vector2(-d.y, d.x)
	var r := int(comp) + 2
	for y in range(int(c.y) - r, int(c.y) + r):
		for x in range(int(c.x) - r, int(c.x) + r):
			if x < reg.position.x or y < reg.position.y or x >= reg.end.x or y >= reg.end.y:
				continue
			var p := Vector2(x, y) - c
			var u := p.dot(d) / comp        # -1..1 ao longo
			var v := p.dot(n) / larg
			if u < -1.0 or u > 1.0:
				continue
			var meia := pow(1.0 - u * u, 0.7) * (1.0 - 0.25 * u)
			var dv := absf(v) / maxf(meia, 0.001)
			if dv > 1.0:
				continue
			var borda := smoothstep(0.75, 1.0, dv)
			var nervura := 1.0 - smoothstep(0.0, 0.08, absf(v))
			var veios := 0.5 + 0.5 * sin((u * 6.0 + absf(v) * 4.0) * PI)
			var luz := lerpf(0.78, 1.0, (1.0 - dv) * 0.6 + 0.4 * (u * 0.5 + 0.5)) * tom
			luz *= 1.0 - borda * 0.18 - nervura * 0.12 - veios * 0.04
			var a := 1.0 - smoothstep(0.92, 1.0, dv)
			_pinta(img, x, y, Color(luz, luz, luz * 0.96), a)

static func _atlas_ampla(img: Image, reg: Rect2i, rng: RandomNumberGenerator) -> void:
	var c := Vector2(reg.position) + Vector2(128, 128)
	for k in 46:
		var ang := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * 96.0
		var p := c + Vector2(cos(ang), sin(ang)) * dist
		_folha(img, reg, p, rng.randf_range(24.0, 34.0), rng.randf_range(10.0, 14.0), ang + rng.randf_range(-0.6, 0.6), rng.randf_range(0.8, 1.0))

static func _atlas_flor(img: Image, reg: Rect2i, rng: RandomNumberGenerator) -> void:
	var c := Vector2(reg.position) + Vector2(128, 128)
	# folhinhas por baixo e flores de 5 pétalas por cima
	for k in 10:
		var ang := rng.randf() * TAU
		_folha(img, reg, c + Vector2(cos(ang), sin(ang)) * rng.randf_range(20, 80), 18.0, 8.0, ang, 0.55)
	for k in 34:
		var ang := rng.randf() * TAU
		var p := c + Vector2(cos(ang), sin(ang)) * rng.randf_range(0.0, 92.0)
		var r := rng.randf_range(9.0, 14.0)
		var giro := rng.randf() * TAU
		for y in range(int(p.y - r - 2), int(p.y + r + 2)):
			for x in range(int(p.x - r - 2), int(p.x + r + 2)):
				if x < reg.position.x or y < reg.position.y or x >= reg.end.x or y >= reg.end.y:
					continue
				var q := Vector2(x, y) - p
				var rho := q.length() / r
				var th := atan2(q.y, q.x) + giro
				var petala := 0.62 + 0.38 * absf(cos(th * 2.5))
				if rho > petala:
					continue
				var miolo := 1.0 - smoothstep(0.0, 0.25, rho)
				var luz := lerpf(1.0, 0.86, rho) - miolo * 0.25
				_pinta(img, x, y, Color(luz, luz * 0.97, luz), 1.0 - smoothstep(petala - 0.08, petala, rho))

static func _atlas_pinho(img: Image, reg: Rect2i, rng: RandomNumberGenerator) -> void:
	# ramo de abeto: eixo central ao longo de v (y), raminhos laterais e agulhas densas.
	# O cartão é mapeado com v=0 no tronco e v=1 na ponta.
	var x0 := reg.position.x + 128.0
	var y0 := float(reg.position.y)
	for k in 14:
		var t := (k + 0.5) / 14.0
		var yb := y0 + 8.0 + t * 236.0
		var larg := 118.0 * sin(clampf(0.15 + t * 0.95, 0.0, 1.0) * PI * 0.92)
		for lado in [-1.0, 1.0]:
			# raminho lateral inclinado para a ponta
			var dir := Vector2(lado * 0.82, 0.57).normalized()
			var comp := larg * rng.randf_range(0.85, 1.0)
			for s in int(comp):
				var q := Vector2(x0, yb) + dir * s
				# agulhas dos dois lados do raminho
				if s % 2 == 0:
					for g in [-1.0, 1.0]:
						var nd := dir.rotated(g * rng.randf_range(0.55, 0.8))
						var nl := rng.randf_range(9.0, 15.0) * (1.0 - float(s) / comp * 0.5)
						for u in int(nl):
							var pp := q + nd * u
							var luz := lerpf(0.72, 1.0, float(u) / nl) * rng.randf_range(0.9, 1.05)
							_pinta_seguro(img, reg, int(pp.x), int(pp.y), Color(luz, luz, luz * 0.94), 1.0)
				_pinta_seguro(img, reg, int(q.x), int(q.y), Color(0.45, 0.38, 0.3), 1.0)
	for y in range(reg.position.y, reg.end.y):
		for dx in [-1, 0, 1]:
			_pinta_seguro(img, reg, int(x0) + dx, y, Color(0.42, 0.34, 0.27), 1.0)

static func _pinta_seguro(img: Image, reg: Rect2i, x: int, y: int, cor: Color, a: float) -> void:
	if x >= reg.position.x and y >= reg.position.y and x < reg.end.x and y < reg.end.y:
		_pinta(img, x, y, cor, a)

static func _atlas_palma(img: Image, reg: Rect2i, rng: RandomNumberGenerator) -> void:
	# u (x) através da folha, v (y) ao longo; folíolos diagonais saindo da nervura central
	var cx := reg.position.x + 128
	for y in range(reg.position.y, reg.end.y):
		var t := float(y - reg.position.y) / 256.0
		for x in range(reg.position.x, reg.end.x):
			var u := float(x - cx) / 128.0
			var au := absf(u)
			# folíolos: faixas diagonais com fendas entre eles
			var diag := fposmod(t * 22.0 + au * 3.0, 1.0)
			var fenda := smoothstep(0.82, 0.92, diag) * smoothstep(0.25, 0.4, au)
			var borda := 1.0 - smoothstep(0.88, 1.0, au)
			var a := borda * (1.0 - fenda)
			if a <= 0.02:
				continue
			var nervura := 1.0 - smoothstep(0.0, 0.035, au)
			var luz := lerpf(0.82, 1.0, diag) * (1.0 - nervura * 0.25) * lerpf(0.9, 1.0, au)
			_pinta(img, x, y, Color(luz, luz, luz * 0.92), a)
