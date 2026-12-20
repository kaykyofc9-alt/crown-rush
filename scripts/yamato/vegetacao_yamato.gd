extends RefCounted
## Biblioteca de vegetação cartoon do Yamatō (copas "fofas" estilo cartoon 3D).
## Truque principal: a normal das folhas aponta para fora do CENTRO DA COPA (não de cada
## bolha), então a luz desliza macia pela copa inteira, mesmo com poucos triângulos.
## Cada espécie gera duas malhas: "perto" (~600–900 triângulos) e "longe" (~40–80).
## Superfície 0 = tronco (material "tronco"), superfície 1 = folhas (material "folhas").

const ESPECIES := ["folhosa", "sakura", "pinheiro", "conifera", "bambu", "arbusto", "pedra"]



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
	return v.fechar()

## Raio do tronco para colisão (m, escala 1).
static func raio_tronco(especie: String) -> float:
	match especie:
		"folhosa", "sakura": return 0.35
		"pinheiro": return 0.3
		"conifera": return 0.32
		"bambu": return 0.9
		"pedra": return 1.3
	return 0.0

class Construtor:
	static var _ico_cache := {}
	var rng := RandomNumberGenerator.new()
	var tronco := SurfaceTool.new()
	var folhas := SurfaceTool.new()
	var tem_tronco := false
	var tem_folhas := false

	func _init() -> void:
		tronco.begin(Mesh.PRIMITIVE_TRIANGLES)
		folhas.begin(Mesh.PRIMITIVE_TRIANGLES)

	func fechar() -> ArrayMesh:
		var m := ArrayMesh.new()
		if tem_tronco:
			tronco.index()
			tronco.commit(m)
			m.surface_set_name(m.get_surface_count() - 1, "tronco")
		if tem_folhas:
			folhas.index()
			folhas.commit(m)
			m.surface_set_name(m.get_surface_count() - 1, "folhas")
		return m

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
		tem_folhas = true
		var d := ico(sub)
		var vs: Array = d[0]
		var fs: Array = d[1]
		var fase := rng.randf() * 10.0
		for f in fs:
			var tri := []
			for k in [0, 2, 1]:
				var u: Vector3 = vs[f[k]]
				var bump := 1.0 + sin(u.x * 5.1 + fase) * cos(u.z * 4.3 + fase) * 0.09 + sin(u.y * 6.7) * 0.05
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
				folhas.set_normal(v[1])
				folhas.set_color(v[2])
				folhas.add_vertex(v[0])

	## Cilindro afunilado entre a e b (tronco/galho), com leve curvatura.
	func galho(a: Vector3, b: Vector3, ra: float, rb: float, lados: int, cor_a: Color, cor_b: Color, curva := Vector3.ZERO, segs := 3) -> void:
		tem_tronco = true
		var pts: Array[Vector3] = []
		for s in segs + 1:
			var t := float(s) / segs
			pts.append(a.lerp(b, t) + curva * sin(t * PI))
		for s in segs:
			var p0 := pts[s]
			var p1 := pts[s + 1]
			var r0 := lerpf(ra, rb, float(s) / segs)
			var r1 := lerpf(ra, rb, float(s + 1) / segs)
			var eixo := (p1 - p0).normalized()
			var x := eixo.cross(Vector3.FORWARD if absf(eixo.y) > 0.9 else Vector3.UP).normalized()
			var z := x.cross(eixo).normalized()
			var c0 := cor_a.lerp(cor_b, float(s) / segs)
			var c1 := cor_a.lerp(cor_b, float(s + 1) / segs)
			for i in lados:
				var a0 := TAU * i / lados
				var a1 := TAU * (i + 1) / lados
				var n0 := x * cos(a0) + z * sin(a0)
				var n1 := x * cos(a1) + z * sin(a1)
				var q := [[p0 + n0 * r0, n0, c0], [p0 + n1 * r0, n1, c0], [p1 + n0 * r1, n0, c1], [p1 + n1 * r1, n1, c1]]
				for k in [0, 2, 1, 1, 2, 3]:
					tronco.set_normal(q[k][1])
					tronco.set_color(q[k][2])
					tronco.add_vertex(q[k][0])

	## Cone de conífera (saia) com borda caída; normais "infladas" para fora.
	func cone(base_y: float, topo_y: float, raio: float, lados: int, eixo_c: Vector3, cor_b: Color, cor_t: Color) -> void:
		tem_folhas = true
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
					folhas.set_normal(n)
					folhas.set_color(cor)
					folhas.add_vertex(p)

	# ------------------------------------------------------------ espécies
	func folhosa(longe: bool, sakura: bool) -> void:
		var casca_a := Color("6b4a35") if not sakura else Color("5d4642")
		var casca_b := Color("8a6448") if not sakura else Color("7b6060")
		var base := Color("3f8a35") if not sakura else Color("e48fb3")
		var topo := Color("9ad456") if not sakura else Color("ffd3e4")
		var escuro := Color("24552a") if not sakura else Color("b55f86")
		var altura := 4.2 if not sakura else 3.2
		var largura := 1.0 if not sakura else 1.3
		var copa_c := Vector3(0, altura + 2.4, 0)
		var faixa := Vector2(altura + 0.4, altura + 5.0)
		if longe:
			galho(Vector3.ZERO, Vector3(0, altura + 0.6, 0), 0.32, 0.18, 4, casca_a, casca_b, Vector3.ZERO, 1)
			bolha(copa_c, Vector3(3.1 * largura, 2.5, 3.1 * largura), 0, copa_c, base, topo, escuro, faixa, 1.0)
			return
		galho(Vector3.ZERO, Vector3(0.25, altura + 0.6, 0.1), 0.38, 0.2, 7, casca_a, casca_b, Vector3(0.25, 0, 0.1), 4)
		# raízes aparentes
		for i in 3:
			var a := TAU * i / 3.0 + 0.4
			galho(Vector3(0, 0.5, 0), Vector3(cos(a) * 0.75, -0.05, sin(a) * 0.75), 0.17, 0.06, 4, casca_a, casca_a, Vector3.ZERO, 1)
		var nb := 4 if not sakura else 5
		var tops: Array[Vector3] = []
		for i in nb:
			var a := TAU * i / nb + rng.randf_range(-0.3, 0.3)
			var r := rng.randf_range(1.4, 2.2) * largura
			var p := Vector3(cos(a) * r, altura + rng.randf_range(1.2, 2.4), sin(a) * r)
			galho(Vector3(0.2, altura - 0.4 + rng.randf() * 0.6, 0.05), p, 0.16, 0.07, 4, casca_a, casca_b, Vector3(0, 0.4, 0), 2)
			tops.append(p)
		bolha(copa_c + Vector3(0, 1.2, 0), Vector3(2.4, 2.0, 2.4) * Vector3(largura, 1, largura), 1, copa_c, base, topo, escuro, faixa)
		for p in tops:
			var r := rng.randf_range(1.5, 2.0)
			bolha(p + Vector3(0, 0.3, 0), Vector3(r * largura, r * 0.85, r * largura), 1, copa_c, base, topo, escuro, faixa)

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

	func conifera(longe: bool) -> void:
		var casca := Color("5a3f2f")
		var base := Color("214d32")
		var topo := Color("5f9a50")
		var h := 9.0
		galho(Vector3.ZERO, Vector3(0, 2.2, 0), 0.32, 0.26, 4 if longe else 7, casca, casca, Vector3.ZERO, 1)
		var andares := 2 if longe else 4
		var c := Vector3(0, h * 0.5, 0)
		for i in andares:
			var t := float(i) / andares
			var b := lerpf(1.6, h * 0.72, t)
			var topo_y := b + lerpf(3.6, 2.6, t) * (1.6 if longe else 1.0)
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
		tem_tronco = true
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
				tronco.set_normal(n.lerp(p.normalized(), 0.3).normalized())
				tronco.set_color(cor)
				tronco.add_vertex(p)
