extends RefCounted
## Biblioteca de vegetação cartoon do Yamatō (copas "fofas" estilo cartoon 3D).
## Truque principal: a normal das folhas aponta para fora do CENTRO DA COPA (não de cada
## bolha), então a luz desliza macia pela copa inteira, mesmo com poucos triângulos.
## Cada espécie gera duas malhas: "perto" (~600–900 triângulos) e "longe" (~40–80).
## Uma superfície por espécie. O alfa do vértice marca folhas (1) ou partes rígidas (0).

const ESPECIES := ["folhosa", "sakura", "pinheiro", "conifera", "bambu", "arbusto", "pedra",
	"pinheiro_neve", "cacto", "arbusto_seco", "palmeira", "arvore_mistica", "cogumelo", "arvore_morta",
	"salgueiro", "flores", "rocha_media", "rocha_grande", "rocha_colossal", "sakura_colossal"]
## Espécies marco (gigantes): indestrutíveis.
const INDESTRUTIVEIS := ["rocha_colossal", "sakura_colossal"]



static func malha(especie: String, longe: bool) -> ArrayMesh:
	var v := Construtor.new()
	v.rng.seed = hash(especie)
	match especie:
		"folhosa": v.folhosa(longe, false)
		"sakura": v.folhosa(longe, true)
		"pinheiro": v.pinheiro(longe)
		"conifera": v.conifera(longe)
		"bambu": v.bambu(longe)
		"arbusto": v.arbusto(longe)
		"pedra": v.pedra(longe)
		"pinheiro_neve": v.conifera(longe, true)
		"cacto": v.cacto(longe)
		"arbusto_seco": v.arbusto_seco(longe)
		"palmeira": v.palmeira(longe)
		"arvore_mistica": v.mistica(longe)
		"cogumelo": v.cogumelo(longe)
		"arvore_morta": v.arvore_morta(longe)
		"salgueiro": v.salgueiro(longe)
		"flores": v.flores(longe)
		"rocha_media": v.rocha(longe, 1.0, 1)
		"rocha_grande": v.rocha(longe, 2.4, 2)
		"rocha_colossal": v.rocha_colossal(longe)
		"sakura_colossal": v.sakura_colossal(longe)
	return v.fechar()

## Colisão por espécie (escala 1): [tipo (0 nada, 1 cilindro, 2 esfera), raio, altura/alto do centro].
static func colisao(especie: String) -> Vector3:
	match especie:
		"pedra": return Vector3(2, 1.3, 0.4)
		"rocha_media": return Vector3(2, 1.5, 0.5)
		"rocha_grande": return Vector3(2, 3.1, 1.0)
		"rocha_colossal": return Vector3(1, 5.5, 20.0)
		"sakura_colossal": return Vector3(1, 1.9, 14.0)
		"cogumelo": return Vector3(1, 0.5, 4.0)
		"cacto": return Vector3(1, 0.35, 4.0)
		"flores", "arbusto", "arbusto_seco": return Vector3.ZERO
	var r := raio_tronco(especie)
	return Vector3(1, r, 4.0) if r > 0.0 else Vector3.ZERO

## Raio do tronco para colisão (m, escala 1).
static func raio_tronco(especie: String) -> float:
	match especie:
		"folhosa", "sakura": return 0.35
		"pinheiro": return 0.3
		"conifera", "pinheiro_neve": return 0.32
		"palmeira", "arvore_mistica", "arvore_morta", "salgueiro": return 0.32
		"bambu": return 0.9
		"pedra": return 1.3
	return 0.0

class Construtor:
	static var _ico_cache := {}
	var rng := RandomNumberGenerator.new()
	var superficie := SurfaceTool.new()

	func _init() -> void:
		superficie.begin(Mesh.PRIMITIVE_TRIANGLES)

	func fechar() -> ArrayMesh:
		superficie.index()
		return superficie.commit()

	# ------------------------------------------------------------ primitivas
	## Icosfera unitária subdividida (cache por nível).
	func ico(sub: int) -> Array:
		if _ico_cache.has(sub):
			return _ico_cache[sub]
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
		var r := [vs, fs]
		_ico_cache[sub] = r
		return r

	## Bolha de folhas: elipsoide irregular. "centro_copa" orienta a normal (copa macia).
	func bolha(c: Vector3, raio: Vector3, sub: int, centro_copa: Vector3, base: Color, topo: Color,
			escuro: Color, altura_copa: Vector2, mistura := 0.75) -> void:
		base = base.lerp(base.srgb_to_linear(), 0.45)
		topo = topo.lerp(topo.srgb_to_linear(), 0.3)
		escuro = escuro.lerp(escuro.srgb_to_linear(), 0.5)
		var d := ico(sub)
		var vs: Array = d[0]
		var fs: Array = d[1]
		var fase := rng.randf() * 10.0
		for f in fs:
			var tri := []
			for k in [0, 2, 1]:
				var u: Vector3 = vs[f[k]]
				var bump := 1.0 + sin(u.x * 5.1 + fase) * cos(u.z * 4.3 + fase) * 0.09 + sin(u.y * 6.7) * 0.05
				if sub == 0:
					bump += sin(u.x * 11.0 + u.z * 7.0 + fase * 2.0) * 0.07   # borda irregular de folhagem
				var p := c + Vector3(u.x * raio.x, u.y * raio.y, u.z * raio.z) * bump
				var n_copa := (p - centro_copa).normalized()
				var n := u.lerp(n_copa, mistura).normalized().lerp(Vector3.UP, 0.25).normalized()
				# cor: degradê de altura na copa + oclusão nas partes de dentro/baixo
				var t := clampf((p.y - altura_copa.x) / maxf(altura_copa.y - altura_copa.x, 0.1), 0.0, 1.0)
				var cor := base.lerp(topo, smoothstep(0.25, 1.0, t))
				var oclusao := clampf(0.55 + 0.45 * n_copa.dot((p - centro_copa).normalized()) * 0.5 + u.y * 0.25, 0.0, 1.0)
				cor = escuro.lerp(cor, clampf(oclusao + t * 0.3, 0.0, 1.0))
				tri.append([p, n, cor])
			for v in tri:
				superficie.set_normal(v[1])
				superficie.set_color(v[2])
				superficie.add_vertex(v[0])

	## Cilindro afunilado entre a e b (tronco/galho), com leve curvatura.
	## Os anéis são compartilhados entre os segmentos e orientados por transporte paralelo
	## (cada anel herda a orientação do anterior): antes cada segmento girava o próprio anel
	## e abria frestas na emenda ("cortes" no tronco). As duas pontas são tampadas.
	## sulcos > 0: casca com sulcos em espiral (raio e cor alternados entre os lados).
	## As cores da casca vão em linear (o shader usa COLOR como albedo linear: sem isso o
	## marrom saía cinza-lilás). Só nas partes rígidas (alfa 0): as folhas não mudam.
	func galho(a: Vector3, b: Vector3, ra: float, rb: float, lados: int, cor_a: Color, cor_b: Color, curva := Vector3.ZERO, segs := 3, sulcos := 0.0) -> void:
		cor_a = cor_a.srgb_to_linear()
		cor_b = cor_b.srgb_to_linear()
		var pts: Array[Vector3] = []
		for s in segs + 1:
			var t := float(s) / segs
			pts.append(a.lerp(b, t) + curva * sin(t * PI))
		# tangente em cada ponto (média dos segmentos vizinhos) e quadro transportado
		var tang: Array[Vector3] = []
		for s in segs + 1:
			var d := pts[mini(s + 1, segs)] - pts[maxi(s - 1, 0)]
			tang.append(d.normalized() if d.length_squared() > 1e-8 else Vector3.UP)
		var x := tang[0].cross(Vector3.FORWARD if absf(tang[0].y) > 0.9 else Vector3.UP).normalized()
		var aneis: Array = []
		for s in segs + 1:
			if s > 0:
				x = (x - tang[s] * x.dot(tang[s])).normalized()
			var z := x.cross(tang[s]).normalized()
			var r := lerpf(ra, rb, float(s) / segs)
			var anel: Array = []
			for i in lados:
				var ang := TAU * i / lados + (float(s) * 0.22 if sulcos > 0.0 else 0.0)
				var nrm := x * cos(ang) + z * sin(ang)
				var f := 1.0
				if sulcos > 0.0:
					f = 1.0 + sulcos * (1.0 if i % 2 == 0 else -0.8)
				anel.append([pts[s] + nrm * r * f, nrm, 1.0 if f >= 1.0 else 0.62])
			aneis.append(anel)
		for s in segs:
			var c0 := cor_a.lerp(cor_b, float(s) / segs)
			var c1 := cor_a.lerp(cor_b, float(s + 1) / segs)
			for i in lados:
				var j := (i + 1) % lados
				var q := [[aneis[s][i][0], aneis[s][i][1], c0 * aneis[s][i][2]], [aneis[s][j][0], aneis[s][j][1], c0 * aneis[s][j][2]],
					[aneis[s + 1][i][0], aneis[s + 1][i][1], c1 * aneis[s + 1][i][2]], [aneis[s + 1][j][0], aneis[s + 1][j][1], c1 * aneis[s + 1][j][2]]]
				for k in [0, 2, 1, 1, 2, 3]:
					superficie.set_normal(q[k][1])
					superficie.set_color(Color(q[k][2], 0.0))
					superficie.add_vertex(q[k][0])
		# tampas: ponta de cima (galho saindo da copa) e base
		for ponta in [[segs, tang[segs], cor_b], [0, -tang[0], cor_a]]:
			var anel: Array = aneis[ponta[0]]
			var centro: Vector3 = pts[ponta[0]] + (ponta[1] as Vector3) * lerpf(ra, rb, float(ponta[0]) / segs) * 0.35
			var cor_t: Color = (ponta[2] as Color).darkened(0.08)
			for i in lados:
				var j := (i + 1) % lados
				var tri := [centro, anel[i][0], anel[j][0]] if ponta[0] == 0 else [centro, anel[j][0], anel[i][0]]
				for v in tri:
					superficie.set_normal(((v as Vector3) - pts[ponta[0]]).normalized().lerp(ponta[1], 0.5).normalized())
					superficie.set_color(Color(cor_t, 0.0))
					superficie.add_vertex(v)

	## Cone de conífera (saia) com borda caída; normais "infladas" para fora.
	func cone(base_y: float, topo_y: float, raio: float, lados: int, eixo_c: Vector3, cor_b: Color, cor_t: Color) -> void:
		var fase := rng.randf() * TAU
		for i in lados:
			var a0 := TAU * i / lados + fase
			var a1 := TAU * (i + 1) / lados + fase
			var r0 := raio * (1.0 + sin(a0 * 3.0) * 0.08)
			var r1 := raio * (1.0 + sin(a1 * 3.0) * 0.08)
			var p0 := Vector3(cos(a0) * r0, base_y - 0.25, sin(a0) * r0)
			var p1 := Vector3(cos(a1) * r1, base_y - 0.25, sin(a1) * r1)
			var top := Vector3(0, topo_y, 0)
			var dentro0 := Vector3(cos(a0) * r0 * 0.55, base_y + 0.15, sin(a0) * r0 * 0.55)
			var dentro1 := Vector3(cos(a1) * r1 * 0.55, base_y + 0.15, sin(a1) * r1 * 0.55)
			for tri in [[p0, top, p1], [p0, p1, dentro1], [p0, dentro1, dentro0]]:
				for k in [0, 2, 1]:
					var p: Vector3 = tri[k]
					var n := (p - eixo_c).normalized().lerp(Vector3(p.x, raio * 0.6, p.z).normalized(), 0.4).normalized()
					var t := clampf((p.y - base_y) / maxf(topo_y - base_y, 0.1), 0.0, 1.0)
					var cor := cor_b.lerp(cor_t, t)
					if p.y < base_y:
						cor = cor.darkened(0.25)
					superficie.set_normal(n)
					superficie.set_color(cor)
					superficie.add_vertex(p)

	# ------------------------------------------------------------ espécies
	func folhosa(longe: bool, sakura: bool) -> void:
		var casca_a := Color("6b4a35") if not sakura else Color("74493f")
		var casca_b := Color("8a6448") if not sakura else Color("946659")
		var base := Color("3a8f2c") if not sakura else Color("e48fb3")
		var topo := Color("a8dc4c") if not sakura else Color("ffd3e4")
		var escuro := Color("24552a") if not sakura else Color("b55f86")
		var altura := 4.2 if not sakura else 3.2
		var largura := 1.0 if not sakura else 1.3
		var copa_c := Vector3(0, altura + 2.4, 0)
		var faixa := Vector2(altura + 0.4, altura + 5.0)
		if longe:
			galho(Vector3.ZERO, Vector3(0, altura + 0.6, 0), 0.32, 0.18, 4, casca_a, casca_b, Vector3.ZERO, 1)
			bolha(copa_c, Vector3(2.9 * largura, 2.3, 2.9 * largura), 0, copa_c, base, topo, escuro, faixa, 1.0)
			bolha(copa_c + Vector3(1.6 * largura, 1.0, 0.4), Vector3(1.5, 1.2, 1.5), 0, copa_c, base, topo, escuro, faixa, 1.0)
			bolha(copa_c + Vector3(-1.2 * largura, 1.3, -1.0), Vector3(1.4, 1.1, 1.4), 0, copa_c, base, topo, escuro, faixa, 1.0)
			return
		# tronco com base alargada, um pouco torto
		# uma peça só (duas peças empilhadas deixavam um degrau na emenda)
		galho(Vector3(0, -0.3, 0), Vector3(0.3, altura + 0.4, 0.12), 0.5, 0.21, 12, casca_a.darkened(0.15), casca_b, Vector3(0.3, 0, 0.12), 6, 0.1)
		# raízes: saem grossas do tronco e mergulham curvando no chão
		for i in 5:
			var a := TAU * i / 5.0 + 0.4 + rng.randf_range(-0.2, 0.2)
			var comp := rng.randf_range(0.9, 1.25)
			galho(Vector3(cos(a) * 0.2, 0.7, sin(a) * 0.2), Vector3(cos(a) * comp, -0.3, sin(a) * comp), 0.27, 0.06, 6,
				casca_a, casca_a.darkened(0.15), Vector3(cos(a) * -0.05, -0.18, sin(a) * -0.05), 3, 0.06)
		# galhos principais que se dividem em dois (copa com estrutura de verdade)
		var nb := 4 if not sakura else 5
		var pontas: Array[Vector3] = []
		for i in nb:
			var a := TAU * i / nb + rng.randf_range(-0.35, 0.35)
			var r := rng.randf_range(1.5, 2.3) * largura
			var nasce := Vector3(0.22, altura - 0.6 + rng.randf() * 0.8, 0.08)
			var meio := Vector3(cos(a) * r * 0.55, altura + rng.randf_range(0.6, 1.3), sin(a) * r * 0.55)
			galho(nasce, meio, 0.19, 0.11, 7, casca_a, casca_b, Vector3(0, 0.25, 0), 3, 0.05)
			for lado in [-1.0, 1.0]:
				var a2: float = a + lado * rng.randf_range(0.3, 0.6)
				var fim := Vector3(cos(a2) * r, meio.y + rng.randf_range(0.6, 1.5), sin(a2) * r)
				galho(meio, fim, 0.1, 0.04, 4, casca_b, casca_b, Vector3(0, 0.2, 0), 1)
				pontas.append(fim)
		# miolo da copa (preenche por dentro, mais escuro)
		bolha(copa_c + Vector3(0, 0.9, 0), Vector3(2.0, 1.7, 2.0) * Vector3(largura, 1, largura), 1, copa_c, base.darkened(0.12), topo.darkened(0.1), escuro, faixa)
		# tufos de folhas nas pontas e no alto: muitos e menores = silhueta recortada
		var tufos: Array[Vector3] = []
		for pt in pontas:
			tufos.append(pt + Vector3(0, 0.2, 0))
		for i in (5 if not sakura else 4):
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.4, 1.6) * largura
			tufos.append(copa_c + Vector3(cos(a) * r, rng.randf_range(1.4, 2.7), sin(a) * r))
		for c in tufos:
			var r := rng.randf_range(1.0, 1.45) * (1.0 if not sakura else 1.1)
			# cada tufo com um tom: mais claro/amarelado no alto (sol), mais frio embaixo
			var alto := clampf((c.y - faixa.x) / (faixa.y - faixa.x), 0.0, 1.0)
			var var_cor := rng.randf_range(-0.06, 0.06)
			var b2 := base.lightened(var_cor + alto * 0.05)
			var t2 := topo.lerp(Color(1.0, 0.95, 0.6) if not sakura else Color(1, 0.95, 0.97), alto * 0.12)
			bolha(c, Vector3(r * largura * 0.95, r * 0.8, r * largura * 0.95), 1 if alto > 0.35 else 0, copa_c, b2, t2, escuro, faixa, 0.82)

	func pinheiro(longe: bool) -> void:
		var casca := Color("5b4334")
		var casca_b := Color("7d5a42")
		var base := Color("2c5d34")
		var topo := Color("74ad55")
		var escuro := Color("1b3b25")
		# tronco em "S" inclinado (pinheiro japonês)
		var pts := [Vector3(0, 0, 0), Vector3(0.6, 2.0, 0.2), Vector3(0.2, 4.0, -0.2), Vector3(1.0, 5.8, 0.1)]
		var copa_c := Vector3(0.6, 5.4, 0)
		if longe:
			galho(pts[0], pts[3], 0.3, 0.16, 4, casca, casca_b, Vector3.ZERO, 1)
			bolha(Vector3(1.0, 6.0, 0), Vector3(2.4, 0.9, 2.2), 0, copa_c, base, topo, escuro, Vector2(4.5, 7.0), 1.0)
			bolha(Vector3(-1.2, 4.3, 0.4), Vector3(1.7, 0.7, 1.6), 0, copa_c, base, topo, escuro, Vector2(3.5, 5.5), 1.0)
			return
		for i in 3:
			galho(pts[i], pts[i + 1], 0.34 - i * 0.06, 0.28 - i * 0.06, 7, casca, casca_b, Vector3.ZERO, 2)
		# braços horizontais terminando em "nuvens" achatadas
		var bracos := [[pts[1] + Vector3(0, 0.6, 0), Vector3(-2.2, 3.2, 0.6), 1.5],
			[pts[2], Vector3(2.4, 4.3, -0.8), 1.7], [pts[2] + Vector3(0, 0.7, 0), Vector3(-1.6, 5.2, -0.9), 1.4],
			[pts[3], Vector3(1.3, 6.4, 0.3), 2.0]]
		for b in bracos:
			galho(b[0], b[1], 0.14, 0.07, 5, casca, casca_b, Vector3(0, 0.35, 0), 2)
			var r: float = b[2]
			bolha(b[1] + Vector3(0, 0.25, 0), Vector3(r * 1.25, r * 0.45, r * 1.1), 1, b[1] - Vector3(0, 0.6, 0), base, topo, escuro,
				Vector2(b[1].y - 0.6, b[1].y + 0.6), 0.6)
			bolha(b[1] + Vector3(r * 0.5, 0.55, 0.2), Vector3(r * 0.7, r * 0.35, r * 0.65), 1, b[1] - Vector3(0, 0.6, 0), base, topo, escuro,
				Vector2(b[1].y - 0.6, b[1].y + 0.9), 0.6)

	func conifera(longe: bool, neve := false) -> void:
		var casca := Color("5a3f2f")
		var base := Color("214d32")
		var topo := Color("5f9a50") if not neve else Color("f2f7ff")
		var h := 9.0
		galho(Vector3.ZERO, Vector3(0, 2.2, 0), 0.32, 0.26, 4 if longe else 7, casca, casca, Vector3.ZERO, 1)
		var andares := 2 if longe else 4
		var c := Vector3(0, h * 0.5, 0)
		for i in andares:
			var t := float(i) / andares
			var b := lerpf(1.6, h * 0.72, t)
			var topo_y := b + lerpf(3.6, 2.6, t) * (1.6 if longe else 1.0)
			if neve:
				# saia verde com o topo de cada andar coberto de neve
				cone(b, topo_y, lerpf(2.6, 1.1, t), 6 if longe else 10, c, base, topo)
			else:
				cone(b, topo_y, lerpf(2.6, 1.1, t), 6 if longe else 10, c, base.lerp(topo, t * 0.6), topo.lerp(Color("8cc76a"), t * 0.5))

	func bambu(longe: bool) -> void:
		var verde := Color("7fae45")
		var verde_b := Color("a6cc5c")
		var folha_b := Color("4f8f37")
		var folha_t := Color("a8dc6a")
		var escuro := Color("2f5f2a")
		var copa_c := Vector3(0, 6.5, 0)
		var varas := 4 if longe else 11
		for i in varas:
			var a := TAU * i / varas + rng.randf_range(-0.3, 0.3)
			var r := rng.randf_range(0.2, 0.9)
			var base := Vector3(cos(a) * r, 0, sin(a) * r)
			var topo := base * 2.2 + Vector3(0, rng.randf_range(7.5, 10.0), 0)
			if longe:
				galho(base, topo, 0.07, 0.05, 3, verde, verde_b, Vector3.ZERO, 1)
				continue
			# gomos: segmentos com anel mais escuro
			var segs := 7
			for s in segs:
				var p0 := base.lerp(topo, float(s) / segs)
				var p1 := base.lerp(topo, float(s + 1) / segs)
				galho(p0, p1, 0.075, 0.065, 5, verde.darkened(0.15), verde_b, Vector3.ZERO, 1)
		var nuvens := 3 if longe else 7
		for i in nuvens:
			var a := TAU * i / nuvens + rng.randf() * 0.5
			var r := rng.randf_range(0.6, 1.6)
			var y := rng.randf_range(5.0, 8.8)
			bolha(Vector3(cos(a) * r, y, sin(a) * r), Vector3(1.4, 0.75, 1.0) * rng.randf_range(0.8, 1.2), 0 if longe else 1,
				copa_c, folha_b, folha_t, escuro, Vector2(4.5, 9.5), 0.55)

	func arbusto(longe: bool) -> void:
		var base := Color("3e7f33")
		var topo := Color("8fcd55")
		var escuro := Color("244f26")
		var c := Vector3(0, 0.5, 0)
		if longe:
			bolha(Vector3(0, 0.55, 0), Vector3(1.3, 0.8, 1.2), 0, c, base, topo, escuro, Vector2(0, 1.4), 1.0)
			return
		for i in 4:
			var a := TAU * i / 4.0 + rng.randf() * 0.6
			var p := Vector3(cos(a) * 0.6, 0.55 + rng.randf() * 0.25, sin(a) * 0.6)
			var r := rng.randf_range(0.6, 0.85)
			bolha(p, Vector3(r, r * 0.8, r), 1, c, base, topo, escuro, Vector2(0, 1.5))
		bolha(Vector3(0, 0.95, 0), Vector3(0.75, 0.6, 0.75), 1, c, base, topo, escuro, Vector2(0, 1.5))

	## Pedra cartoon: facetas largas, topo com musgo.
	func pedra(longe: bool) -> void:
		var d := ico(0 if longe else 1)
		var vs: Array = d[0]
		var fs: Array = d[1]
		var cinza := Color("8d8b88")
		var claro := Color("b3b0aa")
		var musgo := Color("6c9a45")
		for f in fs:
			var pts := []
			for k in [0, 2, 1]:
				var u: Vector3 = vs[f[k]]
				var bump := 1.0 + sin(u.x * 3.3 + 1.0) * 0.12 + cos(u.z * 2.7) * 0.1
				var p := Vector3(u.x * 1.6, maxf(u.y, -0.3) * 1.05, u.z * 1.3) * bump
				pts.append(p)
			var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized() * -1.0
			for p in pts:
				var cor := cinza.lerp(claro, clampf(n.y * 0.5 + 0.4, 0.0, 1.0))
				if n.y > 0.75 and p.y > 0.4:
					cor = musgo
				superficie.set_normal(n.lerp(p.normalized(), 0.3).normalized())
				superficie.set_color(Color(cor, 0.0))
				superficie.add_vertex(p)

	# ------------------------------------------------------------ espécies dos biomas
	## Cacto de braços (deserto): tronco com gomos e dois braços em "L".
	func cacto(longe: bool) -> void:
		var v1 := Color("3f8a45")
		var v2 := Color("6fbf5a")
		var lados := 5 if longe else 8
		galho(Vector3.ZERO, Vector3(0, 4.2, 0), 0.42, 0.36, lados, v1, v2, Vector3.ZERO, 1 if longe else 3)
		bolha(Vector3(0, 4.2, 0), Vector3(0.37, 0.3, 0.37), 0, Vector3(0, 4.2, 0), v2, v2, v1, Vector2(3.8, 4.6), 0.3)
		if longe:
			return
		for lado in [-1.0, 1.0]:
			var y0 := 1.6 if lado < 0 else 2.3
			var cotovelo := Vector3(lado * 1.0, y0 + 0.2, 0)
			galho(Vector3(lado * 0.3, y0, 0), cotovelo, 0.26, 0.24, 6, v1, v2, Vector3(0, -0.15, 0), 2)
			var topo := cotovelo + Vector3(0, 1.5, 0)
			galho(cotovelo, topo, 0.24, 0.21, 6, v1, v2, Vector3.ZERO, 2)
			bolha(topo, Vector3(0.22, 0.18, 0.22), 0, topo, v2, v2, v1, Vector2(topo.y - 0.3, topo.y + 0.3), 0.3)

	## Moita seca (deserto): galhos finos alaranjados em bola.
	func arbusto_seco(longe: bool) -> void:
		var a := Color("b88a4c")
		var b := Color("e0b46a")
		var e := Color("7a5230")
		bolha(Vector3(0, 0.45, 0), Vector3(0.9, 0.55, 0.85), 0 if longe else 1, Vector3(0, 0.3, 0), a, b, e, Vector2(0, 1.0), 0.8)
		if not longe:
			for i in 5:
				var ang := TAU * i / 5.0
				galho(Vector3(0, 0.1, 0), Vector3(cos(ang) * 1.1, 0.9, sin(ang) * 1.1), 0.05, 0.02, 3, e, a, Vector3.ZERO, 1)

	## Palmeira do oásis: tronco curvo em gomos e folhas compridas caídas.
	func palmeira(longe: bool) -> void:
		var c1 := Color("8a6a45")
		var c2 := Color("b08b5c")
		var f1 := Color("2f8a3a")
		var f2 := Color("8fd15a")
		var topo := Vector3(1.4, 7.5, 0.3)
		galho(Vector3.ZERO, topo, 0.32, 0.2, 4 if longe else 7, c1, c2, Vector3(0.5, 0, 0), 1 if longe else 5)
		var folhas := 4 if longe else 7
		for i in folhas:
			var ang := TAU * i / folhas + rng.randf() * 0.3
			var dir := Vector3(cos(ang), 0, sin(ang))
			var meio := topo + dir * 1.8 + Vector3(0, 0.35, 0)
			bolha(meio, Vector3(1.9, 0.22, 0.55) if absf(dir.x) > 0.5 else Vector3(0.55, 0.22, 1.9), 0 if longe else 1,
				topo, f1, f2, f1.darkened(0.3), Vector2(topo.y - 1.0, topo.y + 0.5), 0.5)
			if not longe:
				bolha(topo + dir * 3.3 - Vector3(0, 0.5, 0), Vector3(0.7, 0.18, 0.7), 1, topo, f1, f2, f1.darkened(0.3), Vector2(topo.y - 1.5, topo.y), 0.5)

	## Árvore do bosque místico: copa violeta com pontas ciano (leve brilho do shader).
	func mistica(longe: bool) -> void:
		var casca_a := Color("3d2f52")
		var casca_b := Color("6a5590")
		var base := Color("7a3fc0")
		var topo := Color("c9a2ff")
		var escuro := Color("3a1f66")
		var copa_c := Vector3(0, 7.0, 0)
		galho(Vector3.ZERO, Vector3(0.4, 5.0, 0.2), 0.45, 0.22, 4 if longe else 7, casca_a, casca_b, Vector3(0.6, 0, -0.3), 1 if longe else 4)
		if longe:
			bolha(copa_c, Vector3(3.4, 2.6, 3.4), 0, copa_c, base, topo, escuro, Vector2(4.5, 9.5), 1.0)
			return
		for i in 3:
			var ang := TAU * i / 3.0 + 0.6
			galho(Vector3(0, 0.6, 0), Vector3(cos(ang) * 1.0, -0.05, sin(ang) * 1.0), 0.2, 0.07, 4, casca_a, casca_a, Vector3.ZERO, 1)
		for i in 5:
			var ang := TAU * i / 5.0 + rng.randf() * 0.4
			var p := Vector3(cos(ang) * 2.2, 6.2 + rng.randf() * 1.6, sin(ang) * 2.2)
			galho(Vector3(0.3, 4.6, 0.1), p, 0.15, 0.07, 4, casca_a, casca_b, Vector3(0, 0.5, 0), 2)
			bolha(p + Vector3(0, 0.4, 0), Vector3(1.8, 1.4, 1.8), 1, copa_c, base, topo, escuro, Vector2(4.5, 9.5))
		bolha(copa_c + Vector3(0, 1.2, 0), Vector3(2.3, 1.8, 2.3), 1, copa_c, base, Color("8ff0ff"), escuro, Vector2(4.5, 10.0))

	## Cogumelo gigante: pé claro e chapéu achatado com bolinhas.
	func cogumelo(longe: bool) -> void:
		var pe_a := Color("e9e1d0")
		var pe_b := Color("fff8ea")
		var chapeu := Color("d0417a")
		var chapeu_t := Color("ff7fb0")
		galho(Vector3.ZERO, Vector3(0.2, 4.0, 0), 0.5, 0.38, 5 if longe else 9, pe_a, pe_b, Vector3(0.3, 0, 0), 1 if longe else 3)
		var c := Vector3(0.2, 4.3, 0)
		bolha(c, Vector3(2.4, 1.0, 2.4), 0 if longe else 2, c - Vector3(0, 1.0, 0), chapeu.darkened(0.2), chapeu_t, chapeu.darkened(0.45), Vector2(3.6, 5.3), 0.6)
		if longe:
			return
		for i in 7:
			var ang := TAU * i / 7.0 + rng.randf() * 0.4
			var rr := rng.randf_range(0.6, 1.7)
			var pp := c + Vector3(cos(ang) * rr, 0.85 - rr * 0.28, sin(ang) * rr)
			bolha(pp, Vector3(0.28, 0.1, 0.28), 0, pp, Color("fff3f8"), Color.WHITE, Color("e8d8e0"), Vector2(pp.y - 0.2, pp.y + 0.2), 0.2)

	## Árvore morta torcida (pântano e vulcão): só galhos, tom acinzentado.
	func arvore_morta(longe: bool) -> void:
		var a := Color("4a4038")
		var b := Color("7a6d60")
		var topo := Vector3(0.8, 5.5, -0.4)
		galho(Vector3.ZERO, topo, 0.36, 0.14, 4 if longe else 7, a, b, Vector3(-0.8, 0, 0.5), 1 if longe else 5)
		var n_gal := 3 if longe else 7
		for i in n_gal:
			var ang := TAU * i / n_gal + rng.randf() * 0.5
			var y := rng.randf_range(2.6, 5.2)
			var base := Vector3(0, y, 0).lerp(topo, y / 5.5)
			var ponta := base + Vector3(cos(ang) * rng.randf_range(1.5, 2.6), rng.randf_range(0.6, 1.8), sin(ang) * rng.randf_range(1.5, 2.6))
			galho(base, ponta, 0.12, 0.03, 3 if longe else 5, a, b, Vector3(0, 0.5, 0), 1 if longe else 2)
		if not longe:
			for i in 4:
				var ang := TAU * i / 4.0 + 0.3
				galho(Vector3(0, 0.7, 0), Vector3(cos(ang) * 1.2, -0.05, sin(ang) * 1.2), 0.18, 0.05, 4, a, a, Vector3(0, 0.3, 0), 2)

	## Salgueiro do brejo: copa oliva que cai em cortinas, raízes aéreas.
	func salgueiro(longe: bool) -> void:
		var casca_a := Color("4b3d2c")
		var casca_b := Color("6b5a40")
		var base := Color("5c7a2e")
		var topo := Color("a8c25a")
		var escuro := Color("2f4220")
		var copa_c := Vector3(0, 5.5, 0)
		galho(Vector3.ZERO, Vector3(0.2, 4.6, 0), 0.4, 0.22, 4 if longe else 7, casca_a, casca_b, Vector3(0.3, 0, 0.2), 1 if longe else 3)
		if longe:
			bolha(copa_c, Vector3(3.0, 2.6, 3.0), 0, copa_c, base, topo, escuro, Vector2(2.5, 8.0), 1.0)
			return
		for i in 5:
			var ang := TAU * i / 5.0
			galho(Vector3(0, 1.2, 0), Vector3(cos(ang) * 1.4, -0.1, sin(ang) * 1.4), 0.12, 0.05, 4, casca_a, casca_a, Vector3(0, 0.4, 0), 2)
		bolha(copa_c + Vector3(0, 0.8, 0), Vector3(2.6, 1.4, 2.6), 1, copa_c, base, topo, escuro, Vector2(2.5, 8.0))
		for i in 7:
			var ang := TAU * i / 7.0 + rng.randf() * 0.3
			var p := Vector3(cos(ang) * 2.4, 4.0, sin(ang) * 2.4)
			bolha(p, Vector3(0.9, 2.0, 0.9), 1, copa_c, base, topo, escuro, Vector2(2.0, 8.0), 0.5)

	## Canteiro de flores (campos floridos): tufos baixos coloridos, sem colisão.
	func flores(longe: bool) -> void:
		var cores := [Color("ff7fb3"), Color("ffd84a"), Color("ffffff"), Color("ff5a5a"), Color("b48cff")]
		var verde := Color("4f9a3a")
		var n_t := 5 if longe else 16
		var cor_canteiro: Color = cores[rng.randi() % cores.size()]
		for i in n_t:
			var ang := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * 2.6
			var c := Vector3(cos(ang) * rr, 0.45, sin(ang) * rr)
			# canteiro de uma cor dominante com algumas de outra (mancha de cor de longe)
			var cor: Color = cor_canteiro if rng.randf() < 0.7 else cores[i % cores.size()]
			bolha(c - Vector3(0, 0.25, 0), Vector3(0.45, 0.3, 0.45), 0, c, verde, verde.lightened(0.2), verde.darkened(0.3), Vector2(0, 0.7), 0.5)
			bolha(c + Vector3(0, 0.12, 0), Vector3(0.38, 0.16, 0.38), 0, c, cor, cor.lightened(0.3), cor.darkened(0.15), Vector2(0.2, 0.7), 0.5)

	## Pedra estilizada facetada (escala base, subdivisão): cartoon com quinas largas.
	func rocha(longe: bool, tam: float, sub: int) -> void:
		var d := ico(0 if longe else mini(sub, 1))
		var vs: Array = d[0]
		var fs: Array = d[1]
		var cinza := Color("8f8b86")
		var claro := Color("c2bdb5")
		var escuro := Color("5f5b58")
		var fase := rng.randf() * 5.0
		for f in fs:
			var pts := []
			for k in [0, 2, 1]:
				var u: Vector3 = vs[f[k]]
				var bump := 1.0 + sin(u.x * 2.1 + fase) * 0.22 + cos(u.z * 1.7 + fase) * 0.18
				var p := Vector3(u.x * 1.5, maxf(u.y, -0.35) * 1.15 + 0.25, u.z * 1.2) * bump * tam
				pts.append(p)
			var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized() * -1.0
			for p in pts:
				var cor := escuro.lerp(cinza, clampf(n.y * 0.6 + 0.5, 0.0, 1.0)).lerp(claro, clampf(n.y - 0.6, 0.0, 1.0) * 1.5)
				superficie.set_normal(n)
				superficie.set_color(Color(cor, 0.0))
				superficie.add_vertex(p)

	## Formação colossal (~22 m): blocos facetados empilhados que afinam, marco do mapa.
	func rocha_colossal(longe: bool) -> void:
		# base larga + corpo maciço + coroa saliente (blocos bem sobrepostos)
		var blocos := [[Vector3(0, -1.0, 0), Vector3(9.5, 5.0, 8.0)], [Vector3(0.6, 4.0, 0.3), Vector3(7.6, 6.0, 6.8)],
			[Vector3(-0.5, 10.5, -0.4), Vector3(6.6, 5.0, 6.0)], [Vector3(0.8, 15.5, 0.4), Vector3(7.4, 3.2, 6.4)],
			[Vector3(-1.5, 3.0, 4.5), Vector3(4.0, 4.0, 3.6)]]
		# facetas largas (icosaedro sem subdividir) e blocos girados: rocha talhada, não bolas
		var d := ico(0)
		var vs: Array = d[0]
		var fs: Array = d[1]
		var escuro := Color("5d5955")
		var cinza := Color("948f88")
		var claro := Color("cfc9c0")
		for b in blocos:
			var c: Vector3 = b[0]
			var e: Vector3 = b[1] * Vector3(1.15, 1.0, 1.15)
			var fase := rng.randf() * 6.0
			var giro := Basis(Vector3.UP, rng.randf() * TAU)
			for f in fs:
				var pts := []
				for k in [0, 2, 1]:
					var u: Vector3 = vs[f[k]]
					var bump := 1.0 + sin(u.x * 2.3 + fase) * 0.22 + cos(u.z * 2.0 + fase) * 0.2
					var y := clampf(u.y * 1.35, -1.0, 1.0) * 0.5 + 0.5   # topo e base achatados
					pts.append(c + giro * (Vector3(u.x * e.x, 0, u.z * e.z) * bump) + Vector3(0, y * e.y * 1.6, 0))
				var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized() * -1.0
				for p in pts:
					var cor := escuro.lerp(cinza, clampf(n.y * 0.6 + 0.5, 0.0, 1.0)).lerp(claro, clampf(n.y - 0.55, 0.0, 1.0) * 1.6)
					superficie.set_normal(n)
					superficie.set_color(Color(cor, 0.0))
					superficie.add_vertex(p)

	## Sakura colossal (~26 m): tronco grosso torcido em espiral, raízes à mostra,
	## galhos tortos e copa em camadas fofas.
	func sakura_colossal(longe: bool) -> void:
		var casca_a := Color("4e3a38")
		var casca_b := Color("7d6262")
		var base := Color("e48fb3")
		var topo := Color("ffe0ec")
		var escuro := Color("a9557d")
		var copa_c := Vector3(0, 19.0, 0)
		var faixa := Vector2(13.0, 27.0)
		# tronco: 3 cordões que giram um em volta do outro
		var cordoes := 1 if longe else 3
		var passos := 2 if longe else 6
		for c in cordoes:
			var fase := TAU * c / 3.0
			var ant := Vector3(cos(fase) * 1.1, 0, sin(fase) * 1.1)
			for s in passos:
				var t := float(s + 1) / passos
				var ang := fase + t * PI * 1.6
				var raio := lerpf(1.1, 0.35, t)
				var p := Vector3(cos(ang) * raio + t * 1.5, t * 14.0, sin(ang) * raio)
				var esp := (1.9 if longe else 1.0) * lerpf(1.0, 0.55, t)
				galho(ant, p, esp * 1.0, esp * 0.85, 5 if longe else 8, casca_a, casca_b, Vector3.ZERO, 1)
				ant = p
		if not longe:
			for i in 6:
				var ang := TAU * i / 6.0 + 0.3
				galho(Vector3(cos(ang) * 0.8, 1.6, sin(ang) * 0.8), Vector3(cos(ang) * 4.2, -0.3, sin(ang) * 4.2), 0.55, 0.15, 6, casca_a, casca_a, Vector3(0, 0.9, 0), 3)
		var tops: Array[Vector3] = []
		var n_g := 3 if longe else 7
		for i in n_g:
			var ang := TAU * i / n_g + rng.randf_range(-0.25, 0.25)
			var y0 := rng.randf_range(9.0, 13.0)
			var ponta := Vector3(cos(ang) * rng.randf_range(6.0, 9.0) + 1.5, y0 + rng.randf_range(4.0, 7.0), sin(ang) * rng.randf_range(6.0, 9.0))
			galho(Vector3(1.2, y0, 0), ponta, 0.5, 0.18, 4 if longe else 6, casca_a, casca_b, Vector3(0, 1.6, 0) + Vector3(cos(ang + 1.0), 0, sin(ang + 1.0)) * 1.2, 1 if longe else 3)
			tops.append(ponta)
		bolha(copa_c + Vector3(1.5, 2.5, 0), Vector3(8.0, 5.0, 8.0), 0 if longe else 1, copa_c, base, topo, escuro, faixa)
		for p in tops:
			var rr := rng.randf_range(4.0, 5.5)
			bolha(p + Vector3(0, 0.8, 0), Vector3(rr, rr * 0.7, rr), 0 if longe else 1, copa_c, base, topo, escuro, faixa)
