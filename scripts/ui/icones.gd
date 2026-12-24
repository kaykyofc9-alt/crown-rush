class_name Icones
extends RefCounted
## Ícones vetoriais simples desenhados com as primitivas do CanvasItem (sem imagens).
## desenhar(ci, nome, centro, raio, cor): o ícone cabe num círculo de raio "r".

static func desenhar(ci: CanvasItem, nome: String, c: Vector2, r: float, cor: Color) -> void:
	var w := maxf(r * 0.14, 1.5)
	match nome:
		"deslizar":   # boneco deslizando com a perna esticada e linhas de velocidade
			var q := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * r
			var g := w * 1.6
			ci.draw_circle(q.call(-0.2, -0.5), r * 0.17, cor)
			ci.draw_line(q.call(-0.16, -0.3), q.call(0.08, 0.14), cor, g * 1.3)
			ci.draw_polyline(PackedVector2Array([q.call(0.08, 0.14), q.call(0.4, 0.3), q.call(0.78, 0.36)]), cor, g)
			ci.draw_polyline(PackedVector2Array([q.call(0.08, 0.14), q.call(-0.1, 0.42), q.call(0.24, 0.5)]), cor, g)
			ci.draw_polyline(PackedVector2Array([q.call(-0.1, -0.16), q.call(-0.34, 0.12), q.call(-0.48, 0.42)]), cor, g * 0.9)
			ci.draw_polyline(PackedVector2Array([q.call(-0.06, -0.18), q.call(0.24, -0.1), q.call(0.36, -0.3)]), cor, g * 0.9)
			ci.draw_line(q.call(-0.85, 0.56), q.call(0.85, 0.56), cor, w)
			for k in 3:
				var y := -0.25 + k * 0.22
				ci.draw_line(q.call(-0.92, y), q.call(-0.6 + k * 0.05, y), cor, w * 0.8)
		"fogo":   # projétil com faíscas
			var d := Vector2(1, -1).normalized()
			var n := Vector2(-d.y, d.x)
			var base := c - d * r * 0.55
			var ponta := c + d * r * 0.75
			var corpo := PackedVector2Array([base + n * r * 0.22, ponta - d * r * 0.3 + n * r * 0.22, ponta, ponta - d * r * 0.3 - n * r * 0.22, base - n * r * 0.22])
			ci.draw_colored_polygon(corpo, cor)
			ci.draw_line(base - d * r * 0.08 + n * r * 0.26, base - d * r * 0.08 - n * r * 0.26, cor, w)
			for a in [-0.9, -0.3, 0.3]:
				var dir := (-d).rotated(a + 0.6)
				ci.draw_line(base - d * r * 0.2 + dir * r * 0.15, base - d * r * 0.2 + dir * r * 0.5, cor, w * 0.8)
		"mira":
			ci.draw_arc(c, r * 0.62, 0, TAU, 32, cor, w)
			for i in 4:
				var d := Vector2.RIGHT.rotated(TAU * i / 4.0)
				ci.draw_line(c + d * r * 0.35, c + d * r * 0.95, cor, w)
			ci.draw_circle(c, w * 0.9, cor)
		"recarregar", "trocar":   # duas setas em círculo
			for k in 2:
				var a0 := PI * k + 0.35
				ci.draw_arc(c, r * 0.6, a0, a0 + PI - 0.7, 16, cor, w)
				var p := c + Vector2.from_angle(a0 + PI - 0.7) * r * 0.6
				var t := Vector2.from_angle(a0 + PI - 0.7 + PI * 0.5)
				var n := Vector2.from_angle(a0 + PI - 0.7)
				ci.draw_colored_polygon(PackedVector2Array([p + t * r * 0.3, p + n * r * 0.22, p - n * r * 0.22]), cor)
			if nome == "trocar":
				ci.draw_line(c + Vector2(-r * 0.22, -r * 0.1), c + Vector2(r * 0.22, -r * 0.1), cor, w * 0.8)
				ci.draw_line(c + Vector2(-r * 0.22, r * 0.12), c + Vector2(r * 0.22, r * 0.12), cor, w * 0.8)
		"picareta":
			var cabo_a := c + Vector2(-r * 0.6, r * 0.7)
			var cabo_b := c + Vector2(r * 0.35, -r * 0.35)
			ci.draw_line(cabo_a, cabo_b, cor, w * 1.3)
			var pts := PackedVector2Array()
			for i in 13:
				var t := float(i) / 12.0
				var ang := lerpf(-2.55, 0.95, t)
				pts.append(cabo_b + Vector2(r * 0.1, -r * 0.1) + Vector2.from_angle(ang) * r * 0.62 * Vector2(1.0, 0.55).rotated(-0.785).length())
			ci.draw_polyline(pts, cor, w * 1.6)
		"correr":
			_boneco(ci, c, r, cor, w, [Vector2(0.1, -0.55), Vector2(0.0, -0.2), Vector2(-0.15, 0.25)],
				[[Vector2(0.0, -0.2), Vector2(0.4, -0.05), Vector2(0.55, 0.1)], [Vector2(0.0, -0.2), Vector2(-0.35, -0.3), Vector2(-0.55, -0.05)],
				[Vector2(-0.15, 0.25), Vector2(0.3, 0.35), Vector2(0.25, 0.75)], [Vector2(-0.15, 0.25), Vector2(-0.4, 0.5), Vector2(-0.75, 0.4)]])
		"pular":
			_boneco(ci, c, r, cor, w, [Vector2(0.0, -0.6), Vector2(0.0, -0.25), Vector2(0.0, 0.15)],
				[[Vector2(0.0, -0.25), Vector2(0.35, -0.55), Vector2(0.4, -0.85)], [Vector2(0.0, -0.25), Vector2(-0.35, -0.55), Vector2(-0.4, -0.85)],
				[Vector2(0.0, 0.15), Vector2(0.35, 0.3), Vector2(0.2, 0.6)], [Vector2(0.0, 0.15), Vector2(-0.35, 0.35), Vector2(-0.3, 0.65)]])
			ci.draw_line(c + Vector2(-r * 0.7, r * 0.85), c + Vector2(r * 0.7, r * 0.85), cor, w)
		"agachar":
			_boneco(ci, c, r, cor, w, [Vector2(-0.1, -0.45), Vector2(-0.05, -0.1), Vector2(-0.15, 0.25)],
				[[Vector2(-0.05, -0.1), Vector2(0.35, -0.1), Vector2(0.75, -0.15)], [Vector2(-0.05, -0.1), Vector2(0.25, 0.05), Vector2(0.55, -0.12)],
				[Vector2(-0.15, 0.25), Vector2(0.3, 0.3), Vector2(0.3, 0.75)], [Vector2(-0.15, 0.25), Vector2(-0.35, 0.75), Vector2(-0.7, 0.75)]])
		"deitar":
			_boneco(ci, c, r, cor, w, [Vector2(0.55, 0.1), Vector2(0.2, 0.25), Vector2(-0.3, 0.35)],
				[[Vector2(0.2, 0.25), Vector2(0.45, 0.45), Vector2(0.9, 0.3)], [Vector2(0.2, 0.25), Vector2(0.35, 0.5), Vector2(0.7, 0.45)],
				[Vector2(-0.3, 0.35), Vector2(-0.6, 0.45), Vector2(-0.9, 0.45)], [Vector2(-0.3, 0.35), Vector2(-0.6, 0.35), Vector2(-0.85, 0.3)]])
		"ombro":   # câmera trocando de ombro
			ci.draw_rect(Rect2(c + Vector2(-r * 0.6, -r * 0.35), Vector2(r * 0.9, r * 0.7)), cor, false, w)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.3, -r * 0.1), c + Vector2(r * 0.7, -r * 0.35), c + Vector2(r * 0.7, r * 0.35), c + Vector2(r * 0.3, r * 0.1)]), cor)
		"olho":   # olho livre
			var pts := PackedVector2Array()
			for i in 17:
				var a := PI * float(i) / 16.0
				pts.append(c + Vector2(-cos(a) * r * 0.8, -sin(a) * r * 0.42))
			for i in 17:
				var a := PI * float(i) / 16.0
				pts.append(c + Vector2(cos(a) * r * 0.8, sin(a) * r * 0.42))
			ci.draw_polyline(pts, cor, w)
			ci.draw_circle(c, r * 0.24, cor)
		"retrovisor":   # olhar para trás: seta fazendo a volta
			ci.draw_arc(c + Vector2(0, r * 0.05), r * 0.5, PI * 1.05, PI * 2.1, 14, cor, w * 1.3)
			var p := c + Vector2(-r * 0.5, r * 0.12)
			ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.22, -r * 0.05), p + Vector2(r * 0.22, -r * 0.05), p + Vector2(0, r * 0.3)]), cor)
		"subir", "descer":   # seta sobre a linha d'água
			var s := -1.0 if nome == "subir" else 1.0
			var y0 := c.y - s * r * 0.45
			ci.draw_line(Vector2(c.x, y0), Vector2(c.x, c.y + s * r * 0.5), cor, w * 1.6)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(c.x - r * 0.42, c.y + s * r * 0.3), Vector2(c.x + r * 0.42, c.y + s * r * 0.3), Vector2(c.x, c.y + s * r * 0.85)]), cor)
			var ond := PackedVector2Array()
			for i in 13:
				ond.append(Vector2(c.x + (i / 6.0 - 1.0) * r * 0.85, y0 - s * r * 0.2 + sin(i * 1.05) * r * 0.1))
			ci.draw_polyline(ond, cor, w)
		"folego":   # bolhas de ar
			for b: Vector3 in [Vector3(-0.2, 0.25, 0.5), Vector3(0.45, -0.15, 0.32), Vector3(0.05, -0.62, 0.22)]:
				var bc := c + Vector2(b.x, b.y) * r
				ci.draw_arc(bc, b.z * r, 0, TAU, 20, cor, w)
				ci.draw_arc(bc, b.z * r * 0.6, PI, PI * 1.5, 6, cor, w * 0.8)
		"engrenagem":
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				ci.draw_line(c + d * r * 0.45, c + d * r * 0.85, cor, w * 2.2)
			ci.draw_circle(c, r * 0.6, cor)
			ci.draw_circle(c, r * 0.25, Color(0.35, 0.36, 0.38))
		"som", "mudo":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.75, -r * 0.25), c + Vector2(-r * 0.4, -r * 0.25), c + Vector2(0, -r * 0.6),
				c + Vector2(0, r * 0.6), c + Vector2(-r * 0.4, r * 0.25), c + Vector2(-r * 0.75, r * 0.25)]), cor)
			if nome == "som":
				ci.draw_arc(c + Vector2(r * 0.05, 0), r * 0.35, -0.9, 0.9, 10, cor, w)
				ci.draw_arc(c + Vector2(r * 0.05, 0), r * 0.65, -0.9, 0.9, 12, cor, w)
			else:
				ci.draw_line(c + Vector2(r * 0.2, -r * 0.3), c + Vector2(r * 0.8, r * 0.3), cor, w)
				ci.draw_line(c + Vector2(r * 0.2, r * 0.3), c + Vector2(r * 0.8, -r * 0.3), cor, w)
		"pessoa":
			ci.draw_circle(c + Vector2(0, -r * 0.35), r * 0.32, cor)
			ci.draw_colored_polygon(_semicirculo(c + Vector2(0, r * 0.75), r * 0.62), cor)
		"caveira":
			ci.draw_circle(c + Vector2(0, -r * 0.1), r * 0.62, cor)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.35, r * 0.25), Vector2(r * 0.7, r * 0.45)), cor)
			var fundo := Color(0.12, 0.12, 0.14)
			ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.1), r * 0.17, fundo)
			ci.draw_circle(c + Vector2(r * 0.25, -r * 0.1), r * 0.17, fundo)
			ci.draw_line(c + Vector2(0, r * 0.35), c + Vector2(0, r * 0.7), fundo, w * 0.7)
		"tempestade":
			ci.draw_circle(c, r, Color(0.75, 0.25, 0.95))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.15, -r * 0.65), c + Vector2(-r * 0.35, r * 0.1), c + Vector2(0, r * 0.1),
				c + Vector2(-r * 0.15, r * 0.65), c + Vector2(r * 0.35, -r * 0.1), c + Vector2(0, -r * 0.1)]), Color.WHITE)
		"escudo":
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 0.8), c + Vector2(r * 0.7, -r * 0.5), c + Vector2(r * 0.6, r * 0.2),
				c + Vector2(0, r * 0.85), c + Vector2(-r * 0.6, r * 0.2), c + Vector2(-r * 0.7, -r * 0.5), c + Vector2(0, -r * 0.8)]), cor, w)
		"cruz":
			ci.draw_rect(Rect2(c - Vector2(r * 0.75, r * 0.25), Vector2(r * 1.5, r * 0.5)), cor)
			ci.draw_rect(Rect2(c - Vector2(r * 0.25, r * 0.75), Vector2(r * 0.5, r * 1.5)), cor)
		"balas":
			for i in 3:
				var x := c.x + (i - 1) * r * 0.42
				ci.draw_rect(Rect2(Vector2(x - r * 0.13, c.y - r * 0.25), Vector2(r * 0.26, r * 0.85)), cor)
				ci.draw_colored_polygon(_semicirculo(Vector2(x, c.y - r * 0.25), r * 0.13, true), cor)
		"kit":   # maleta vermelha com cruz branca
			ci.draw_rect(Rect2(c - Vector2(r * 0.8, r * 0.5), Vector2(r * 1.6, r * 1.1)), Color(0.85, 0.12, 0.12))
			ci.draw_rect(Rect2(c - Vector2(r * 0.8, r * 0.5), Vector2(r * 1.6, r * 0.25)), Color(0.95, 0.95, 0.95))
			ci.draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 0.75), Vector2(r * 0.6, r * 0.25)), Color(0.3, 0.3, 0.32), false, w)
			desenhar(ci, "cruz", c + Vector2(0, r * 0.2), r * 0.4, Color.WHITE)
		"moeda":
			ci.draw_circle(c, r * 0.85, Color(0.95, 0.7, 0.1))
			ci.draw_circle(c, r * 0.62, Color(1.0, 0.85, 0.25))
			ci.draw_arc(c, r * 0.62, 0, TAU, 20, Color(0.8, 0.55, 0.05), w * 0.7)
		"diamante":
			var pts := PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.2), c + Vector2(-r * 0.45, -r * 0.65), c + Vector2(r * 0.45, -r * 0.65), c + Vector2(r * 0.8, -r * 0.2), c + Vector2(0, r * 0.8)])
			ci.draw_colored_polygon(pts, Color(0.3, 0.75, 1.0))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.45, -r * 0.65), c + Vector2(r * 0.45, -r * 0.65), c + Vector2(0, -r * 0.2)]), Color(0.75, 0.95, 1.0))
			ci.draw_line(c + Vector2(-r * 0.8, -r * 0.2), c + Vector2(r * 0.8, -r * 0.2), Color(0.15, 0.5, 0.9), w * 0.6)
		"mais":
			ci.draw_line(c - Vector2(r * 0.6, 0), c + Vector2(r * 0.6, 0), cor, w * 1.4)
			ci.draw_line(c - Vector2(0, r * 0.6), c + Vector2(0, r * 0.6), cor, w * 1.4)
		"carta":
			ci.draw_rect(Rect2(c - Vector2(r * 0.85, r * 0.55), Vector2(r * 1.7, r * 1.1)), cor, false, w)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.85, -r * 0.55), c + Vector2(0, r * 0.1), c + Vector2(r * 0.85, -r * 0.55)]), cor, w)
		"amigos":
			desenhar(ci, "pessoa", c + Vector2(r * 0.3, 0), r * 0.75, cor)
			desenhar(ci, "pessoa", c + Vector2(-r * 0.35, r * 0.1), r * 0.65, cor)
		"wifi":
			for i in 3:
				ci.draw_arc(c + Vector2(0, r * 0.6), r * (0.4 + i * 0.4), -PI * 0.75, -PI * 0.25, 12, Color(0.3, 0.95, 0.4), w)
			ci.draw_circle(c + Vector2(0, r * 0.55), w, Color(0.3, 0.95, 0.4))
		"carrinho":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.9, -r * 0.6), c + Vector2(-r * 0.6, -r * 0.6), c + Vector2(-r * 0.35, r * 0.3), c + Vector2(r * 0.7, r * 0.3), c + Vector2(r * 0.85, -r * 0.35), c + Vector2(-r * 0.5, -r * 0.35)]), cor, w)
			ci.draw_circle(c + Vector2(-r * 0.25, r * 0.65), r * 0.15, cor)
			ci.draw_circle(c + Vector2(r * 0.55, r * 0.65), r * 0.15, cor)
		"mochila":
			ci.draw_rect(Rect2(c - Vector2(r * 0.6, r * 0.5), Vector2(r * 1.2, r * 1.3)), cor, false, w)
			ci.draw_arc(c + Vector2(0, -r * 0.5), r * 0.3, PI, TAU, 10, cor, w)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.35, r * 0.15), Vector2(r * 0.7, r * 0.4)), cor, false, w * 0.8)
		"ingresso":
			ci.draw_rect(Rect2(c - Vector2(r * 0.85, r * 0.5), Vector2(r * 1.7, r)), cor, false, w)
			ci.draw_line(c + Vector2(r * 0.3, -r * 0.5), c + Vector2(r * 0.3, r * 0.5), cor, w * 0.6)
			ci.draw_circle(c + Vector2(-r * 0.25, 0), r * 0.2, cor)
		"calendario":
			ci.draw_rect(Rect2(c - Vector2(r * 0.75, r * 0.6), Vector2(r * 1.5, r * 1.4)), cor, false, w)
			ci.draw_rect(Rect2(c - Vector2(r * 0.75, r * 0.6), Vector2(r * 1.5, r * 0.4)), cor)
			for i in 3:
				ci.draw_rect(Rect2(c + Vector2(-r * 0.5 + i * r * 0.38, r * 0.15), Vector2(r * 0.22, r * 0.22)), cor)
		"trofeu":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.7), c + Vector2(r * 0.55, -r * 0.7), c + Vector2(r * 0.4, r * 0.1), c + Vector2(0, r * 0.3), c + Vector2(-r * 0.4, r * 0.1)]), cor)
			ci.draw_arc(c + Vector2(-r * 0.55, -r * 0.35), r * 0.25, PI * 0.5, PI * 1.5, 8, cor, w)
			ci.draw_arc(c + Vector2(r * 0.55, -r * 0.35), r * 0.25, -PI * 0.5, PI * 0.5, 8, cor, w)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.12, r * 0.25), Vector2(r * 0.24, r * 0.35)), cor)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.45, r * 0.6), Vector2(r * 0.9, r * 0.2)), cor)
		"check":
			ci.draw_rect(Rect2(c - Vector2(r * 0.75, r * 0.75), Vector2(r * 1.5, r * 1.5)), cor, false, w)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.1, r * 0.35), c + Vector2(r * 0.5, -r * 0.4)]), cor, w * 1.3)
		"visto":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.6, 0), c + Vector2(-r * 0.15, r * 0.45), c + Vector2(r * 0.65, -r * 0.5)]), cor, w * 1.8)
		"estrela":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI * 0.5 + TAU * i / 10.0) * r * (0.9 if i % 2 == 0 else 0.4))
			ci.draw_colored_polygon(pts, cor)
		"espada":
			ci.draw_line(c + Vector2(-r * 0.7, r * 0.7), c + Vector2(r * 0.7, -r * 0.7), cor, w * 1.4)
			ci.draw_line(c + Vector2(-r * 0.55, r * 0.15), c + Vector2(-r * 0.15, r * 0.55), cor, w * 1.4)
			ci.draw_line(c + Vector2(r * 0.7, r * 0.7), c + Vector2(-r * 0.7, -r * 0.7), cor, w * 1.4)
			ci.draw_line(c + Vector2(r * 0.55, r * 0.15), c + Vector2(r * 0.15, r * 0.55), cor, w * 1.4)
		"suporte":
			ci.draw_circle(c, r * 0.85, cor)
			desenhar(ci, "cruz", c, r * 0.5, Color(0.1, 0.1, 0.15))
		"cadeado":
			ci.draw_rect(Rect2(c - Vector2(r * 0.55, r * 0.05), Vector2(r * 1.1, r * 0.85)), cor)
			ci.draw_arc(c + Vector2(0, -r * 0.05), r * 0.38, PI, TAU, 12, cor, w * 1.2)
		"arma":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.9, -r * 0.25), Vector2(r * 1.7, r * 0.3)), cor)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.4, 0), c + Vector2(-r * 0.1, 0), c + Vector2(-r * 0.25, r * 0.7), c + Vector2(-r * 0.55, r * 0.7)]), cor)
			ci.draw_rect(Rect2(c + Vector2(r * 0.1, r * 0.05), Vector2(r * 0.2, r * 0.45)), cor)
		"paraquedas":
			ci.draw_colored_polygon(_semicirculo(c + Vector2(0, -r * 0.1), r * 0.85), cor)
			for x in [-0.85, -0.3, 0.3, 0.85]:
				ci.draw_line(c + Vector2(x * r, -r * 0.1), c + Vector2(0, r * 0.75), cor, w * 0.6)
		"prancha":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.9, r * 0.2), c + Vector2(-r * 0.6, -r * 0.15), c + Vector2(r * 0.9, -r * 0.3), c + Vector2(r * 0.6, r * 0.25)]), cor)
		"emote":
			desenhar(ci, "pular", c, r, cor)
		"bandeira":
			ci.draw_line(c + Vector2(-r * 0.6, -r * 0.8), c + Vector2(-r * 0.6, r * 0.85), cor, w * 1.2)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.6, -r * 0.8), c + Vector2(r * 0.8, -r * 0.5), c + Vector2(-r * 0.6, -r * 0.1)]), cor)
		"seta_baixo":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.2), c + Vector2(0, r * 0.3), c + Vector2(r * 0.5, -r * 0.2)]), cor, w * 1.2)
		"fechar":
			ci.draw_line(c - Vector2(r * 0.6, r * 0.6), c + Vector2(r * 0.6, r * 0.6), cor, w * 1.4)
			ci.draw_line(c + Vector2(-r * 0.6, r * 0.6), c + Vector2(r * 0.6, -r * 0.6), cor, w * 1.4)
		"controle":
			ci.draw_rect(Rect2(c - Vector2(r * 0.85, r * 0.45), Vector2(r * 1.7, r * 0.9)), cor, false, w)
			desenhar(ci, "mais", c + Vector2(-r * 0.4, 0), r * 0.35, cor)
			ci.draw_circle(c + Vector2(r * 0.4, -r * 0.1), r * 0.1, cor)
			ci.draw_circle(c + Vector2(r * 0.55, r * 0.1), r * 0.1, cor)
		"monitor":
			ci.draw_rect(Rect2(c - Vector2(r * 0.85, r * 0.6), Vector2(r * 1.7, r * 1.05)), cor, false, w)
			ci.draw_line(c + Vector2(0, r * 0.45), c + Vector2(0, r * 0.75), cor, w)
			ci.draw_line(c + Vector2(-r * 0.4, r * 0.75), c + Vector2(r * 0.4, r * 0.75), cor, w)
		"hud":
			ci.draw_rect(Rect2(c - Vector2(r * 0.85, r * 0.6), Vector2(r * 1.7, r * 1.2)), cor, false, w)
			ci.draw_circle(c + Vector2(-r * 0.45, r * 0.25), r * 0.18, cor)
			ci.draw_circle(c + Vector2(r * 0.45, r * 0.2), r * 0.22, cor)
		"construir":   # martelo cruzado com tábua
			ci.draw_rect(Rect2(c + Vector2(-r * 0.7, r * 0.15), Vector2(r * 1.4, r * 0.35)), Color(0.75, 0.52, 0.28))
			ci.draw_line(c + Vector2(-r * 0.45, -r * 0.6), c + Vector2(r * 0.35, r * 0.2), cor, w * 1.6)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.85), Vector2(r * 0.6, r * 0.32)), cor)
		"parede":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.6), Vector2(r * 1.4, r * 1.2)), cor, false, w * 1.4)
			ci.draw_line(c + Vector2(-r * 0.7, 0), c + Vector2(r * 0.7, 0), cor, w)
			ci.draw_line(c + Vector2(0, -r * 0.6), c + Vector2(0, 0), cor, w)
		"rampa":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.75, r * 0.55), c + Vector2(r * 0.75, r * 0.55), c + Vector2(r * 0.75, -r * 0.6)]), Color(cor, 0.85))
		"piso":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.8, r * 0.1), c + Vector2(-r * 0.2, -r * 0.35), c + Vector2(r * 0.8, -r * 0.35), c + Vector2(r * 0.2, r * 0.1)]), Color(cor, 0.85))
			ci.draw_line(c + Vector2(-r * 0.8, r * 0.1), c + Vector2(-r * 0.8, r * 0.3), cor, w)
			ci.draw_line(c + Vector2(r * 0.2, r * 0.1), c + Vector2(r * 0.2, r * 0.3), cor, w)
		"material":   # três cubinhos (madeira, pedra, metal)
			for i in 3:
				var cc: Color = [Color(0.72, 0.5, 0.27), Color(0.62, 0.62, 0.66), Color(0.55, 0.65, 0.8)][i]
				ci.draw_rect(Rect2(c + Vector2(-r * 0.75 + i * r * 0.52, -r * 0.2 - (r * 0.25 if i == 1 else 0.0)), Vector2(r * 0.45, r * 0.45)), cc)
		"granada":   # granada verde com faixa amarela, alça e argola
			ci.draw_circle(c + Vector2(0, r * 0.15), r * 0.6, Color(0.36, 0.5, 0.22))
			ci.draw_rect(Rect2(c + Vector2(-r * 0.6, r * 0.05), Vector2(r * 1.2, r * 0.2)), Color(1.0, 0.8, 0.15))
			ci.draw_rect(Rect2(c + Vector2(-r * 0.18, -r * 0.7), Vector2(r * 0.36, r * 0.3)), Color(0.3, 0.3, 0.32))
			ci.draw_line(c + Vector2(r * 0.15, -r * 0.6), c + Vector2(r * 0.55, -r * 0.05), Color(0.3, 0.3, 0.32), w * 1.3)
			ci.draw_arc(c + Vector2(-r * 0.32, -r * 0.72), r * 0.17, 0, TAU, 12, Color(0.8, 0.8, 0.82), w)
			ci.draw_circle(c + Vector2(-r * 0.2, -r * 0.05), r * 0.13, Color(1, 1, 1, 0.35))
		"drone":   # drone visto de cima: corpo, 4 braços e hélices
			var amarelo := Color(1.0, 0.78, 0.15)
			for k in 4:
				var a := PI * 0.25 + PI * 0.5 * k
				var p := c + Vector2.from_angle(a) * r * 0.62
				ci.draw_line(c, p, cor, w * 1.6)
				ci.draw_arc(p, r * 0.3, 0, TAU, 14, Color(cor, 0.8), w)
				ci.draw_circle(p, r * 0.1, amarelo)
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.26, Vector2(r, r) * 0.52), Color(0.16, 0.17, 0.22))
			ci.draw_circle(c, r * 0.13, Color(0.3, 0.85, 1.0))
		"escudo_guard", "escudo_bastion", "escudo_dome":   # silhueta azul do formato do escudo
			var az := Color(0.4, 0.85, 1.0, cor.a)
			ci.draw_circle(c + Vector2(0, -r * 0.42), r * 0.16, cor)
			ci.draw_line(c + Vector2(0, -r * 0.25), c + Vector2(0, r * 0.3), cor, w * 1.6)
			ci.draw_line(c + Vector2(0, r * 0.3), c + Vector2(-r * 0.2, r * 0.75), cor, w * 1.4)
			ci.draw_line(c + Vector2(0, r * 0.3), c + Vector2(r * 0.2, r * 0.75), cor, w * 1.4)
			if nome == "escudo_dome":
				ci.draw_arc(c + Vector2(0, r * 0.05), r * 0.85, 0, TAU, 32, az, w * 1.6)
			elif nome == "escudo_bastion":
				ci.draw_arc(c + Vector2(0, r * 0.75), r * 0.85, PI, TAU, 24, az, w * 1.8)
				ci.draw_line(c + Vector2(-r * 0.85, r * 0.75), c + Vector2(r * 0.85, r * 0.75), Color(az, 0.5), w)
			else:
				ci.draw_arc(c + Vector2(-r * 0.9, 0), r * 1.2, -0.55, 0.55, 12, az, w * 2.2)
		"pocao":   # cápsula de escudo: vidro azul com tampas escuras e filetes de ouro
			var az := Color(0.2, 0.72, 1.0)
			var esc := Color(0.16, 0.21, 0.32)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.4, -r * 0.6), Vector2(r * 0.8, r * 1.2)), az)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.28, -r * 0.45), Vector2(r * 0.16, r * 0.9)), Color(1, 1, 1, 0.65))
			for lado in [-1.0, 1.0]:
				ci.draw_rect(Rect2(c + Vector2(-r * 0.5, lado * r * 0.65 - r * 0.2), Vector2(r, r * 0.4)), esc)
				ci.draw_rect(Rect2(c + Vector2(-r * 0.5, lado * r * 0.62 - r * 0.05), Vector2(r, r * 0.1)), Color(1.0, 0.78, 0.25))
			ci.draw_rect(Rect2(c + Vector2(-r * 0.17, -r * 1.0), Vector2(r * 0.34, r * 0.18)), Color(0.8, 0.83, 0.88))

static func _semicirculo(c: Vector2, r: float, cima := true) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0 if cima else PI * i / 12.0
		pts.append(c + Vector2.from_angle(a) * r)
	return pts

## Boneco de palitos: corpo = [cabeça, peito, quadril]; membros = listas de 3 pontos (unidades de r).
static func _boneco(ci: CanvasItem, c: Vector2, r: float, cor: Color, w: float, corpo: Array, membros: Array) -> void:
	ci.draw_circle(c + corpo[0] * r, r * 0.17, cor)
	ci.draw_line(c + corpo[1] * r, c + corpo[2] * r, cor, w * 1.5)
	for m in membros:
		ci.draw_polyline(PackedVector2Array([c + m[0] * r, c + m[1] * r, c + m[2] * r]), cor, w * 1.2)

## Silhueta da arma (vista de lado, cano para a direita) para os slots da barra. É 2D puro:
## sempre aparece (antes era um modelo 3D renderizado uma vez numa SubViewport, que no
## celular podia sair vazio). Unidades: x 0..1 na largura do retângulo, y 0..0.5.
const _ARMAS := {
	0: [   # fuzil
		[[0.0, 0.2], [0.2, 0.17], [0.2, 0.33], [0.03, 0.38]],
		[[0.18, 0.16], [0.62, 0.16], [0.62, 0.31], [0.18, 0.31]],
		[[0.55, 0.18], [0.8, 0.18], [0.8, 0.29], [0.55, 0.29]],
		[[0.8, 0.21], [0.97, 0.21], [0.97, 0.255], [0.8, 0.255]],
		[[0.42, 0.31], [0.5, 0.31], [0.47, 0.47], [0.4, 0.45]],
		[[0.28, 0.31], [0.35, 0.31], [0.31, 0.45], [0.25, 0.44]],
		[[0.38, 0.1], [0.52, 0.1], [0.52, 0.16], [0.38, 0.16]],
	],
	1: [   # submetralhadora
		[[0.06, 0.19], [0.26, 0.19], [0.26, 0.23], [0.06, 0.23]],
		[[0.04, 0.19], [0.08, 0.19], [0.08, 0.33], [0.04, 0.33]],
		[[0.24, 0.15], [0.66, 0.15], [0.66, 0.31], [0.24, 0.31]],
		[[0.66, 0.2], [0.86, 0.2], [0.86, 0.25], [0.66, 0.25]],
		[[0.45, 0.31], [0.53, 0.31], [0.53, 0.52], [0.45, 0.52]],
		[[0.3, 0.31], [0.37, 0.31], [0.34, 0.45], [0.27, 0.44]],
	],
	2: [   # escopeta
		[[0.0, 0.21], [0.3, 0.18], [0.3, 0.31], [0.02, 0.4]],
		[[0.28, 0.17], [0.5, 0.17], [0.5, 0.29], [0.28, 0.29]],
		[[0.5, 0.18], [0.98, 0.18], [0.98, 0.235], [0.5, 0.235]],
		[[0.5, 0.245], [0.9, 0.245], [0.9, 0.285], [0.5, 0.285]],
		[[0.56, 0.23], [0.74, 0.23], [0.74, 0.32], [0.56, 0.32]],
		[[0.33, 0.29], [0.4, 0.29], [0.36, 0.42], [0.3, 0.41]],
	],
	3: [   # sniper
		[[0.0, 0.19], [0.22, 0.18], [0.22, 0.31], [0.0, 0.39]],
		[[0.2, 0.18], [0.56, 0.18], [0.56, 0.29], [0.2, 0.29]],
		[[0.56, 0.215], [1.0, 0.215], [1.0, 0.245], [0.56, 0.245]],
		[[0.27, 0.06], [0.55, 0.06], [0.55, 0.125], [0.27, 0.125]],
		[[0.24, 0.07], [0.28, 0.05], [0.28, 0.135], [0.24, 0.115]],
		[[0.34, 0.125], [0.37, 0.125], [0.37, 0.18], [0.34, 0.18]],
		[[0.46, 0.125], [0.49, 0.125], [0.49, 0.18], [0.46, 0.18]],
		[[0.38, 0.29], [0.45, 0.29], [0.45, 0.4], [0.38, 0.4]],
		[[0.26, 0.29], [0.32, 0.29], [0.29, 0.42], [0.23, 0.41]],
	],
	4: [   # pistola
		[[0.22, 0.14], [0.78, 0.14], [0.78, 0.28], [0.22, 0.28]],
		[[0.24, 0.28], [0.4, 0.28], [0.36, 0.52], [0.18, 0.5]],
		[[0.4, 0.28], [0.52, 0.28], [0.52, 0.34], [0.4, 0.34]],
		[[0.72, 0.11], [0.76, 0.11], [0.76, 0.14], [0.72, 0.14]],
	],
}

static func arma(ci: CanvasItem, kind: int, r: Rect2, cor: Color) -> void:
	var w := r.size.x
	var oy := r.position.y + (r.size.y - w * 0.5) * 0.5
	var mapa := func(p: Array) -> Vector2: return Vector2(r.position.x + float(p[0]) * w, oy + float(p[1]) * w)
	var polis: Array = []
	if kind == 5:
		# picareta: cabo na diagonal + cabeça curva de duas pontas
		polis = [
			[[0.2, 0.47], [0.25, 0.5], [0.68, 0.1], [0.63, 0.07]],
			[[0.38, 0.03], [0.55, 0.0], [0.72, 0.03], [0.92, 0.17], [0.88, 0.2], [0.7, 0.11], [0.55, 0.09], [0.42, 0.12], [0.36, 0.08]],
			[[0.18, 0.45], [0.27, 0.45], [0.27, 0.5], [0.18, 0.5]],
		]
	else:
		polis = _ARMAS.get(kind, _ARMAS[0])
	for sombra in [true, false]:
		for poli in polis:
			var pts := PackedVector2Array()
			for p in poli:
				pts.append(mapa.call(p) + (Vector2(1.5, 2.0) if sombra else Vector2.ZERO))
			ci.draw_colored_polygon(pts, Color(0, 0, 0, 0.55) if sombra else cor)
