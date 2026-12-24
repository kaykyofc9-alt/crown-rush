@tool
class_name DayNightProfile
extends Resource
## Aparência do dia inteiro. Em todas as faixas, 0 = 00:00 e 1 = 24:00 (0,25 = 06:00,
## 0,5 = 12:00, 0,75 = 18:00). O começo e o fim precisam ser iguais, para não haver salto à
## meia-noite. Para um evento ou temporada: duplique o .tres e troque no gerenciador.

@export_group("Sol e lua")
## Cor da luz principal (sol de dia, lua à noite).
@export var luz_cor: Gradient
## Força da luz principal. Precisa ser quase 0 em "troca_manha" e "troca_noite".
@export var luz_energia: Curve
## Hora em que a luz principal passa da lua para o sol e do sol para a lua (energia ~0).
@export_range(0.0, 24.0, 0.05) var troca_manha := 5.0
@export_range(0.0, 24.0, 0.05) var troca_noite := 19.2
## Altura máxima do sol, em graus.
@export_range(20.0, 85.0, 0.5) var altura_maxima := 48.0
## Direção do sol ao meio-dia (rotação Y da luz, em graus).
@export_range(-180.0, 180.0, 1.0) var azimute := -35.0
## A LUZ nunca fica mais baixa que isto (sombras infinitas são feias e caras); o disco no céu desce até o horizonte.
@export_range(5.0, 40.0, 0.5) var luz_altura_minima := 16.0

@export_group("Céu")
@export var ceu_topo: Gradient
@export var ceu_horizonte: Gradient
@export var ceu_baixo: Gradient
@export var estrelas: Curve
@export var lua: Curve

@export_group("Ambiente")
## Preenchimento de cor nas sombras (soma com o céu).
@export var ambiente_cor: Gradient
@export var ambiente_energia: Curve
## Quanto a luz do céu (radiância fixa) ilumina e reflete: 1 = como ao meio-dia.
@export var ceu_energia: Curve

@export_group("Neblina")
@export var neblina_cor: Gradient
@export var neblina_densidade: Curve

@export_group("Cidade")
## Janelas, postes, letreiros e lanternas: 0 apagado, 1 noite.
@export var cidade: Curve

const _H := [0.0, 4.3, 5.0, 5.7, 6.4, 8.0, 12.0, 15.5, 17.2, 18.1, 18.7, 19.2, 20.0, 24.0]

## Perfil padrão do jogo (gera resources/iluminacao/dia_padrao.tres).
static func padrao() -> DayNightProfile:
	var p := DayNightProfile.new()
	#                    0h        4h18      5h        5h42      6h24      8h        12h       15h30     17h12     18h06     18h42     19h12     20h       24h
	p.luz_cor = _g(["9fbcff", "9fbcff", "c0b0e0", "ffb088", "ffc490", "ffe9cc", "fff2db", "ffeecd", "ffc27c", "ff9a5e", "ff8a70", "a8a6e8", "9fbcff", "9fbcff"])
	p.luz_energia = _c([0.42, 0.36, 0.0, 0.32, 0.85, 1.15, 1.25, 1.22, 1.1, 0.72, 0.25, 0.0, 0.36, 0.42], 1.6)
	p.ceu_topo = _g(["0a1440", "0c1748", "22316f", "3b5aa6", "4b80cc", "3f88de", "3d87eb", "3f86e0", "4a78c8", "4a5cae", "38418e", "1f2a66", "0d184a", "0a1440"])
	p.ceu_horizonte = _g(["2a3d78", "30427e", "8a6a9c", "f0a08a", "ffcf9c", "d4e8f8", "b8deff", "c6e0f6", "ffc98c", "ff9560", "e87272", "7c5a9c", "35487f", "2a3d78"])
	p.ceu_baixo = _g(["1a2750", "1e2b56", "4a4470", "8a6e84", "9a9aa8", "6c92b8", "5f97bf", "6a94b6", "9a8a8c", "94687a", "6e4c74", "3c3a68", "202e5c", "1a2750"])
	p.estrelas = _c([1.0, 0.9, 0.45, 0.08, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.15, 0.5, 0.95, 1.0], 1.0)
	p.lua = _c([1.0, 1.0, 0.7, 0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1, 0.4, 0.8, 1.0, 1.0], 1.0)
	p.ambiente_cor = _g(["6f8ee0", "6f8ee0", "8a86c8", "c09aa8", "d8b8a4", "9ab8f0", "86acf4", "9ab4e8", "e0b48c", "c88c8c", "9a7cb0", "7c80cc", "6f8ee0", "6f8ee0"])
	p.ambiente_energia = _c([1.0, 1.0, 0.95, 0.7, 0.4, 0.2, 0.17, 0.18, 0.32, 0.6, 0.85, 0.95, 1.0, 1.0], 2.0)
	p.ceu_energia = _c([0.3, 0.3, 0.36, 0.5, 0.72, 0.94, 1.0, 0.97, 0.82, 0.62, 0.48, 0.38, 0.31, 0.3], 1.2)
	p.neblina_cor = _g(["26386e", "2b3d74", "6e5c8c", "d49a94", "f0cbaa", "c8dcf0", "b3d6ff", "c0d8f0", "f0c296", "d88a70", "b06a78", "5c4c86", "2e4076", "26386e"])
	p.neblina_densidade = _c([0.00036, 0.0004, 0.00048, 0.0005, 0.00044, 0.00034, 0.00032, 0.00032, 0.00034, 0.00038, 0.0004, 0.0004, 0.00036, 0.00036], 0.002)
	p.cidade = _c([1.0, 1.0, 0.9, 0.4, 0.0, 0.0, 0.0, 0.0, 0.1, 0.6, 0.9, 1.0, 1.0, 1.0], 1.0)
	return p

static func _g(cores: Array) -> Gradient:
	var g := Gradient.new()
	var o := PackedFloat32Array()
	var c := PackedColorArray()
	for i in _H.size():
		o.append(_H[i] / 24.0)
		c.append(Color(cores[i]))
	g.offsets = o
	g.colors = c
	return g

static func _c(v: Array, maximo: float) -> Curve:
	var c := Curve.new()
	c.min_value = 0.0
	c.max_value = maximo
	for i in _H.size():
		c.add_point(Vector2(_H[i] / 24.0, v[i]), 0, 0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	return c
