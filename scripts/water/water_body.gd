class_name WaterBody
extends RefCounted
## Uma região de água: onde fica e em que altura. Só geometria analítica (sem Area3D):
## a consulta serve para qualquer posição, a qualquer velocidade, sem depender de colisão.

enum Forma { PLANO, ELIPSE, DISCO, FAIXA }

var perfil: WaterProfile
var forma := Forma.PLANO
var nivel := 0.0                      # altura da superfície (na FAIXA, a do começo)
var centro := Vector2.ZERO
var raio := Vector2.ZERO
var linha := PackedVector2Array()     # FAIXA: eixo do rio
var niveis := PackedFloat32Array()    # FAIXA: altura em cada ponto
var meia_largura := 0.0
var caixa := Rect2()                  # descarte rápido
var nivel_max := 0.0

static func plano(p: WaterProfile, y: float) -> WaterBody:
	var c := WaterBody.new()
	c.perfil = p
	c.nivel = y
	c.nivel_max = y
	c.caixa = Rect2(-1e6, -1e6, 2e6, 2e6)
	return c

static func elipse(p: WaterProfile, c0: Vector2, r: Vector2, y: float) -> WaterBody:
	var c := plano(p, y)
	c.forma = Forma.ELIPSE
	c.centro = c0
	c.raio = r
	c.caixa = Rect2(c0 - r, r * 2.0)
	return c

static func faixa(p: WaterProfile, eixo: PackedVector2Array, alturas: PackedFloat32Array, meia: float) -> WaterBody:
	var c := WaterBody.new()
	c.perfil = p
	c.forma = Forma.FAIXA
	c.linha = eixo
	c.niveis = alturas
	c.meia_largura = meia
	c.caixa = Rect2(eixo[0], Vector2.ZERO)
	c.nivel_max = -INF
	for i in eixo.size():
		c.caixa = c.caixa.expand(eixo[i])
		c.nivel_max = maxf(c.nivel_max, alturas[i])
	c.caixa = c.caixa.grow(meia)
	c.nivel = alturas[0]
	return c

## Altura da superfície nesse ponto, ou -INF fora da região.
func altura(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if not caixa.has_point(p):
		return -INF
	match forma:
		Forma.PLANO:
			return nivel
		Forma.ELIPSE:
			var d := (p - centro) / raio
			return nivel if d.length_squared() < 1.0 else -INF
		Forma.FAIXA:
			var melhor := meia_largura * meia_largura
			var y := -INF
			for i in linha.size() - 1:
				var a := linha[i]
				var ab := linha[i + 1] - a
				var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
				var d2 := p.distance_squared_to(a + ab * t)
				if d2 < melhor:
					melhor = d2
					y = lerpf(niveis[i], niveis[i + 1], t)
			return y
	return -INF
