extends "res://scripts/yamato/kit/predios_modernos.gd"
## Kit do Bairro Hanami (centro do Yamatō). Reaproveita as ferramentas do kit de prédios
## (paredes com vão, escadas, sacadas, ar-condicionado) e acrescenta:
##  - sobrado_moderno: casa urbana de 2 andares com quintal, muro, portão e sacada (interior)
##  - konbini: loja de conveniência com vitrine, prateleiras e geladeiras (interior)
##  - mobiliário urbano: máquina de bebidas, banco, lixeira, bicicleta, postes, placas
## +Z é a frente; o piso de acesso fica em Y = 0.

const PAREDES := [Color("ebe3d3"), Color("cbd8e1"), Color("eccbb6"), Color("d6ddc7"), Color("e3d0e6"), Color("f0dca8")]
const TELHADOS := [C.telha_escura, C.telha_azulada, C.vermelho_escuro, Color("4f6b5c")]
const ANDAR := 3.3
## Porta do sobrado (x local): na frente do pé da escada interna (x 2,9–4,0).
const PORTA_X := 3.25

static func tipos_bairro() -> Array[String]:
	return ["sobrado_moderno", "konbini", "maquina_bebidas", "banco_praca", "lixeira", "bicicleta",
		"poste_luz", "poste_energia", "placa_transito", "canteiro", "ponto_onibus"]

static func variacoes_bairro(tipo: String) -> int:
	match tipo:
		"sobrado_moderno": return 6
		"maquina_bebidas", "placa_transito", "bicicleta": return 3
	return 1

static func construir_bairro(tipo: String, variacao: int, semente: int) -> Dictionary:
	var obra = new()
	obra._variante = posmod(variacao, variacoes_bairro(tipo))
	obra._estampa = posmod(semente, 12)
	obra._gerar_bairro(tipo)
	var malha: ArrayMesh = obra._finalizar()
	var limites := malha.get_aabb()
	var metade := Vector2(maxf(-limites.position.x, limites.end.x), maxf(-limites.position.z, limites.end.z))
	obra._longe = true
	obra._gerar_bairro(tipo)
	return {"malha": malha, "longe": obra._finalizar(), "colisoes": obra._colisoes,
		"vidros": obra._vidros, "loot": obra._loot, "entrada": obra._entrada,
		"variacoes": variacoes_bairro(tipo), "W": metade.x * 2.0, "D": metade.y * 2.0,
		"H": limites.size.y, "planta": Rect2(-metade, metade * 2.0)}

func _gerar_bairro(tipo: String) -> void:
	match tipo:
		"sobrado_moderno": _sobrado()
		"konbini": _konbini()
		"maquina_bebidas": _maquina()
		"banco_praca": _banco()
		"lixeira": _lixeira()
		"bicicleta": _bicicleta()
		"poste_luz": _poste_luz()
		"poste_energia": _poste_energia()
		"placa_transito": _placa_transito()
		"canteiro": _canteiro()
		"ponto_onibus": _ponto_onibus()

# ================================================================ sobrado moderno
## 9,6 × 8,4 m, dois andares, escada interna, sacada na frente, quintal de 3,2 m com muro.
func _sobrado() -> void:
	var largura := 9.6
	var fundo := 8.4
	var x := largura * 0.5
	var z := fundo * 0.5
	var h := ANDAR - 0.18
	var cor: Color = PAREDES[_variante % PAREDES.size()]
	var telha: Color = TELHADOS[_variante % TELHADOS.size()]
	var madeira: Color = C.madeira_clara if _variante % 2 == 0 else C.madeira
	var plano := _variante % 3 == 1          # telhado plano com platibanda (os outros: uma água)
	var quintal := 3.2
	var topo := ANDAR * 2.0
	_entrada = Vector3(PORTA_X, 0, z + quintal + 0.6)
	if _longe:
		_caixa(Vector3(0, topo * 0.5 - 0.25, 0), Vector3(largura, topo + 0.5, fundo), cor)
		_caixa(Vector3(0, ANDAR - 0.05, z + 0.7), Vector3(largura - 1.0, 0.25, 1.4), CREME)
		if plano:
			_caixa(Vector3(0, topo + 0.45, 0), Vector3(largura + 0.2, 0.9, fundo + 0.2), cor.darkened(0.1))
		else:
			_caixa(Vector3(0, topo + 0.5, 0), Vector3(largura + 0.9, 0.35, fundo + 0.9), telha, "telha", false, Basis(Vector3.RIGHT, -0.16))
		_caixa(Vector3(0, 0.5, z + quintal), Vector3(largura, 1.0, 0.22), cor.darkened(0.15))
		return
	# embasamento (a casa fica 0,25 m acima do quintal) e degrau da porta
	_caixa(Vector3(0, -0.2, 0), Vector3(largura, 0.5, fundo), C.pedra, "fosco", true)
	_caixa(Vector3(PORTA_X, -0.14, z + 0.45), Vector3(1.8, 0.22, 0.9), C.pedra_escura, "fosco", true)
	_caixa(Vector3(0, 0.005, 0), Vector3(largura - 0.4, 0.01, fundo - 0.4), C.madeira_clara.lightened(0.15), "madeira")
	for andar in 2:
		var y := andar * ANDAR
		var parede := cor if andar == 0 else cor.lightened(0.06)
		# frente: janela + porta (térreo) / porta da sacada + janela (andar de cima)
		# térreo: a porta fica alinhada com o pé da escada (entra e sobe em linha reta)
		var porta_x := PORTA_X if andar == 0 else -2.2
		var janela_x := (PORTA_X - x) * 0.5 - 0.875 if andar == 0 else 2.6
		var wp := 2.0 * (x - PORTA_X) if andar == 0 else 5.2
		var wj := largura - wp
		if andar == 1:
			janela_x = 2.6
			wj = 4.4
		else:
			janela_x = -x + wj * 0.5
		_parede(Vector3(porta_x, y, z - 0.1), wp, h, 1.6 if andar == 0 else 1.8, 0.0, 2.25, parede)
		_parede(Vector3(janela_x, y, z - 0.1), wj, h, 1.9, 0.9, 2.2, parede)
		_parede(Vector3(0, y, -z + 0.1), largura, h, 2.2, 0.95, 2.2, parede)
		for s: int in [-1, 1]:
			_parede(Vector3(s * (x - 0.1), y, 0), fundo - 0.4, h, 1.6, 0.95 if andar == 0 else 1.0, 2.2, parede, true)
		# faixa entre andares e beiral da janela
		_caixa(Vector3(0, y + h + 0.09, z + 0.02), Vector3(largura + 0.1, 0.18, 0.28), CREME)
		_caixa(Vector3(janela_x, y + 2.32, z + 0.22), Vector3(2.3, 0.08, 0.45), telha, "telha")
		# persianas laterais na janela da frente
		for s: int in [-1, 1]:
			_caixa(Vector3(janela_x + s * 1.2, y + 1.55, z + 0.13), Vector3(0.45, 1.35, 0.06), madeira, "madeira")
	# lajes: térreo → 1º andar com vão da escada; forro do 1º andar
	_caixa(Vector3(-1.05, ANDAR - 0.09, 0), Vector3(largura - 2.1, 0.18, fundo), CREME, "fosco", true)
	_caixa(Vector3(3.75, ANDAR - 0.09, -3.25), Vector3(2.1, 0.18, 1.9), CREME, "fosco", true)
	_caixa(Vector3(3.75, ANDAR - 0.09, 3.55), Vector3(2.1, 0.18, 1.3), CREME, "fosco", true)
	_caixa(Vector3(0, topo - 0.09, 0), Vector3(largura, 0.18, fundo), CREME, "fosco", true)
	# escada interna (sobe para −Z) e guarda-corpo do vão
	_escada(3.45, 2.9, 0.0, ANDAR, 5.2, 1.1, madeira)
	_caixa(Vector3(2.68, ANDAR + 0.5, 0.3), Vector3(0.06, 1.0, 5.0), ACO, "metal")
	_caixa(Vector3(2.68, ANDAR + 1.0, 0.3), Vector3(0.1, 0.06, 5.2), madeira, "madeira")
	_solido(Vector3(2.68, ANDAR + 0.5, 0.3), Vector3(0.1, 1.0, 5.2))
	# móveis simples (cozinha, sofá, mesa; cama e armário em cima)
	_caixa(Vector3(-3.6, 0.45, -3.55), Vector3(2.2, 0.9, 0.7), CREME, "fosco", true)
	_caixa(Vector3(-3.6, 0.92, -3.55), Vector3(2.25, 0.06, 0.75), Color("6f7782"), "metal")
	_caixa(Vector3(-3.2, 0.35, 1.4), Vector3(0.8, 0.7, 2.2), PAREDES[(_variante + 2) % PAREDES.size()].darkened(0.35), "fosco", true)
	_caixa(Vector3(-1.0, 0.38, -0.8), Vector3(1.4, 0.06, 0.9), madeira, "madeira")
	_caixa(Vector3(-1.0, 0.18, -0.8), Vector3(0.12, 0.36, 0.12), madeira, "madeira")
	_caixa(Vector3(-3.4, ANDAR + 0.28, -2.6), Vector3(1.8, 0.45, 2.1), CREME, "fosco", true)
	_caixa(Vector3(-3.4, ANDAR + 0.55, -2.0), Vector3(1.7, 0.12, 0.8), C.sakura_claro)
	_caixa(Vector3(0.6, ANDAR + 1.0, -3.8), Vector3(1.6, 2.0, 0.55), madeira, "madeira", true)
	# sacada do andar de cima
	_caixa(Vector3(0, ANDAR - 0.09, z + 0.75), Vector3(largura - 0.6, 0.18, 1.5), CREME, "fosco", true)
	_caixa(Vector3(0, ANDAR + 0.5, z + 1.46), Vector3(largura - 0.6, 0.06, 0.06), ACO, "metal")
	_caixa(Vector3(0, ANDAR + 1.0, z + 1.46), Vector3(largura - 0.5, 0.07, 0.1), ACO, "metal")
	for i in 15:
		_caixa(Vector3(-x + 0.5 + i * (largura - 1.0) / 14.0, ANDAR + 0.5, z + 1.46), Vector3(0.04, 1.0, 0.04), ACO, "metal")
	for s: int in [-1, 1]:
		_caixa(Vector3(s * (x - 0.32), ANDAR + 0.5, z + 0.78), Vector3(0.05, 1.0, 1.4), ACO, "metal")
		_solido(Vector3(s * (x - 0.32), ANDAR + 0.55, z + 0.78), Vector3(0.1, 1.1, 1.4))
	_solido(Vector3(0, ANDAR + 0.55, z + 1.46), Vector3(largura - 0.5, 1.1, 0.12))
	# telhado
	if plano:
		for s: int in [-1, 1]:
			_parapeito(Vector3(s * x, topo, 0), fundo, Basis(Vector3.UP, PI * 0.5))
			_parapeito(Vector3(0, topo, s * z), largura + 0.26, Basis.IDENTITY)
		# caixa d'água e placas solares
		var cx := Vector3(-2.6, topo, -2.0)
		_caixa(cx + Vector3.UP * 0.2, Vector3(1.8, 0.4, 1.8), ACO, "metal", true)
		_tubo(cx + Vector3.UP * 0.4, cx + Vector3.UP * 1.7, 0.75, Color("91c3da"), 12)
		for i in 3:
			_caixa(Vector3(1.0 + i * 1.15, topo + 0.45, 0.6), Vector3(1.05, 0.06, 2.0), Color("2c3e66"), "metal", false, Basis(Vector3.RIGHT, -0.35))
			_caixa(Vector3(1.0 + i * 1.15, topo + 0.2, 0.9), Vector3(0.05, 0.4, 0.05), FERRO, "metal")
	else:
		# telhado de uma água (sobe para trás), beiral largo e testeira
		var queda := 0.16
		var meio := Vector3(0, topo + 0.5 + (z + 0.55) * sin(queda) + 0.08, 0)
		var giro := Basis(Vector3.RIGHT, queda)
		_caixa(meio, Vector3(largura + 1.0, 0.16, fundo + 1.1), telha, "telha", false, giro)
		for i in 8:
			var zz := -z - 0.4 + i * (fundo + 0.8) / 7.0
			_caixa(meio + giro * Vector3(0, 0.1, zz), Vector3(largura + 1.0, 0.05, 0.1), telha.lightened(0.12), "telha", false, giro)
		_caixa(Vector3(0, topo + 0.25, 0), Vector3(largura, 0.5, fundo), cor.darkened(0.05))
		_caixa(Vector3(0, topo + 0.5 + fundo * tan(queda) * 0.5, -z + 0.08), Vector3(largura, fundo * tan(queda), 0.16), cor.darkened(0.05))
		for s: int in [-1, 1]:
			# oitão triangular de cada lado, fechando o vão sob a água do telhado
			var a := Vector3(s * (x + 0.02), topo + 0.5, z)
			var b := a + Vector3(0, 0, -fundo)
			var c := b + Vector3(0, fundo * tan(queda), 0)
			if s > 0:
				_face(a, b, c, c, cor.darkened(0.05))
			else:
				_face(a, c, b, b, cor.darkened(0.05))
		# calha na frente e condutor no canto
		_caixa(Vector3(0, topo + 0.32, z + 0.62), Vector3(largura + 1.0, 0.14, 0.16), Color("8a8f96"), "metal")
		_tubo(Vector3(x + 0.35, 0.1, z + 0.6), Vector3(x + 0.35, topo + 0.3, z + 0.6), 0.06, Color("8a8f96"), 6)
	# ar-condicionado, relógio de luz, luminária, número e placa com o nome
	_ar(Vector3(-x - 0.3, 1.1, -1.6))
	_ar(Vector3(-x - 0.3, ANDAR + 2.1, 1.8))
	_tubo(Vector3(-x - 0.12, 1.4, -1.0), Vector3(-x - 0.12, ANDAR + 2.0, -1.0), 0.03, CREME, 5)
	_caixa(Vector3(x + 0.08, 1.4, 2.6), Vector3(0.14, 0.5, 0.4), Color("9aa2ab"), "metal")
	_caixa(Vector3(PORTA_X + 1.1, 2.45, z + 0.12), Vector3(0.22, 0.14, 0.14), Color("ffe7b0"), "luz")
	_caixa(Vector3(1.0, 1.6, z + 0.11), Vector3(0.36, 0.22, 0.04), madeira.darkened(0.3), "madeira")
	_caixa(Vector3(PORTA_X, 2.48, z + 0.25), Vector3(2.1, 0.08, 0.6), telha, "telha")
	# quintal: muro baixo com portão, caminho de pedras e caixa de correio
	var mz := z + quintal
	var muro_cor: Color = [C.pedra, Color("d6cfc2"), Color("b7a99a")][_variante % 3]
	var g0 := PORTA_X - 0.85
	var g1 := PORTA_X + 0.85
	for seg in [[-x, g0], [g1, x]]:
		var a: float = seg[0]
		var b: float = seg[1]
		_caixa(Vector3((a + b) * 0.5, 0.55, mz), Vector3(b - a, 1.1, 0.22), muro_cor, "fosco", true)
		_caixa(Vector3((a + b) * 0.5, 1.13, mz), Vector3(b - a + 0.06, 0.07, 0.3), muro_cor.darkened(0.2))
	for s: int in [-1, 1]:
		_caixa(Vector3(s * (x - 0.11), 0.45, z + quintal * 0.5), Vector3(0.22, 0.9, quintal), muro_cor, "fosco", true)
	for px: float in [g0, g1]:
		_caixa(Vector3(px, 0.7, mz), Vector3(0.32, 1.4, 0.32), muro_cor.darkened(0.12), "fosco", true)
		_caixa(Vector3(px, 1.44, mz), Vector3(0.38, 0.08, 0.38), C.pedra_escura)
	# portão aberto (folha girada para dentro do quintal)
	var folha := Basis(Vector3.UP, -1.2)
	_caixa(Vector3(g0 + 0.2, 0.6, mz - 0.75), Vector3(1.6, 1.0, 0.05), ACO, "metal", false, folha)
	_caixa(Vector3(g1 + 0.45, 1.0, mz + 0.0), Vector3(0.3, 0.35, 0.2), Color("c24d49"))
	for i in 4:
		_caixa(Vector3(PORTA_X + (i % 2) * 0.12 - 0.06, 0.012, mz - 0.5 - i * 0.75), Vector3(0.7, 0.03, 0.55), C.pedra.lightened(0.1))
	_loot.append(Vector3(-2.5, 0, -1.6))
	_loot.append(Vector3(0.6, 0, 1.6))
	_loot.append(Vector3(-2.4, ANDAR, 0.8))
	_loot.append(Vector3(1.4, ANDAR, -2.4))

# ================================================================ konbini
## Loja de conveniência 13 × 10 m: vitrine na frente, porta automática, prateleiras,
## geladeiras no fundo e caixa perto da porta. Faixa colorida própria (sem marca real).
func _konbini() -> void:
	var largura := 13.0
	var fundo := 10.0
	var x := largura * 0.5
	var z := fundo * 0.5
	var h := 3.7
	var faixas := [Color("f08aa8"), CREME, Color("4fb8a8")]
	_entrada = Vector3(3.8, 0, z + 1.5)
	if _longe:
		_caixa(Vector3(0, h * 0.5, 0), Vector3(largura, h, fundo), CREME)
		_caixa(Vector3(0, 1.4, z + 0.02), Vector3(largura - 1.0, 2.4, 0.1), AZUL)
		for i in 3:
			_caixa(Vector3(0, h - 0.25 - i * 0.28, z + 0.08), Vector3(largura, 0.28, 0.1), faixas[i])
		return
	_caixa(Vector3(0, -0.12, 0), Vector3(largura, 0.24, fundo), C.pedra, "fosco", true)
	_caixa(Vector3(0, 0.006, 0), Vector3(largura - 0.4, 0.012, fundo - 0.4), Color("e8e6e0"))
	# frente: vitrine larga e porta de vidro (vão aberto)
	_parede(Vector3(-2.4, 0, z - 0.1), 8.2, h, 7.2, 0.45, 2.85, CREME)
	_parede(Vector3(4.6, 0, z - 0.1), 3.8, h, 1.9, 0.0, 2.6, CREME)
	_caixa(Vector3(4.6, 2.73, z + 0.0), Vector3(1.9, 0.1, 0.06), ESCURO, "metal")
	_parede(Vector3(0, 0, -z + 0.1), largura, h, 1.0, 0.0, 2.2, CREME)
	for s: int in [-1, 1]:
		_parede(Vector3(s * (x - 0.1), 0, 0), fundo - 0.4, h, 2.4, 1.2, 2.4, CREME, true)
	_caixa(Vector3(0, h + 0.09, 0), Vector3(largura, 0.18, fundo), CREME, "fosco", true)
	for s: int in [-1, 1]:
		_parapeito(Vector3(s * x, h + 0.18, 0), fundo, Basis(Vector3.UP, PI * 0.5))
		_parapeito(Vector3(0, h + 0.18, s * z), largura + 0.26, Basis.IDENTITY)
	# faixas da fachada e emblema de flor (5 pétalas)
	for i in 3:
		_caixa(Vector3(0, h - 0.18 - i * 0.26, z + 0.12), Vector3(largura + 0.1, 0.26, 0.08), faixas[i], "neon" if i != 1 else "fosco")
	var flor := Vector3(-4.6, h - 0.44, z + 0.2)
	_caixa(flor, Vector3(1.3, 1.3, 0.1), CREME, "luz")
	for k in 5:
		var a := TAU * k / 5.0
		var c := flor + Vector3(cos(a) * 0.33, sin(a) * 0.33, 0.06)
		_face(c + Vector3(-0.2, -0.2, 0), c + Vector3(0.2, -0.2, 0), c + Vector3(0.2, 0.2, 0), c + Vector3(-0.2, 0.2, 0), faixas[0], "neon")
	# marquise sobre a calçada
	_caixa(Vector3(0, 2.95, z + 0.9), Vector3(largura, 0.12, 1.8), Color("e9e7e2"))
	_caixa(Vector3(0, 2.86, z + 0.9), Vector3(largura - 0.4, 0.04, 1.6), Color("fff1cc"), "luz")
	# interior: geladeiras no fundo, 3 gôndolas, balcão do caixa
	for i in 5:
		var gx := -x + 1.6 + i * 2.1
		_caixa(Vector3(gx, 1.1, -z + 0.65), Vector3(2.0, 2.2, 0.9), Color("d9dde2"), "metal", true)
		_caixa(Vector3(gx, 1.2, -z + 1.11), Vector3(1.8, 1.8, 0.03), Color("e9f6ff"), "luz")
		for j in 4:
			_caixa(Vector3(gx, 0.55 + j * 0.42, -z + 1.0), Vector3(1.7, 0.22, 0.18), CARGAS[(i + j) % 5])
	for g in 3:
		var gz := -1.9 + g * 1.9
		_caixa(Vector3(-2.2, 0.75, gz), Vector3(5.4, 1.5, 0.6), Color("eef0f2"), "fosco", true)
		for j in 3:
			for s: int in [-1, 1]:
				_caixa(Vector3(-2.2, 0.35 + j * 0.45, gz + s * 0.33), Vector3(5.2, 0.24, 0.08), [faixas[0], AMARELO, C.conteiner_azul, C.conteiner_verde][(g + j + (s + 1) / 2) % 4])
	_caixa(Vector3(3.6, 0.55, -0.6), Vector3(1.0, 1.1, 3.2), Color("4fb8a8"), "fosco", true)
	_caixa(Vector3(3.6, 1.12, -0.6), Vector3(1.1, 0.06, 3.3), CREME)
	_caixa(Vector3(3.6, 1.35, -1.2), Vector3(0.4, 0.38, 0.35), ESCURO, "metal")
	_caixa(Vector3(5.2, 1.0, -2.2), Vector3(1.1, 2.0, 2.8), CREME, "fosco", true)
	for k in 3:
		_caixa(Vector3(-4.0 + k * 3.0, h - 0.06, 0.0), Vector3(0.5, 0.04, 6.0), Color("fff7e0"), "luz")
	_ar(Vector3(-x - 0.3, 2.2, -2.0))
	_ar(Vector3(-x - 0.3, 2.2, 0.0))
	_loot.append(Vector3(-2.2, 0, -2.95))
	_loot.append(Vector3(-2.2, 0, 0.95))
	_loot.append(Vector3(1.8, 0, -3.6))
	_loot.append(Vector3(4.9, 0, 1.6))

# ================================================================ mobiliário urbano
func _maquina() -> void:
	var cor: Color = [Color("d94f4f"), Color("3f7fd1"), CREME][_variante]
	if _longe:
		return
	_caixa(Vector3(0, 0.92, 0), Vector3(1.0, 1.84, 0.75), cor, "fosco", true)
	_caixa(Vector3(0, 1.86, 0.02), Vector3(1.04, 0.06, 0.8), cor.darkened(0.25))
	_caixa(Vector3(0, 1.3, 0.38), Vector3(0.84, 0.8, 0.02), Color("eaf6ff"), "luz")
	for j in 3:
		for i in 6:
			_caixa(Vector3(-0.33 + i * 0.132, 1.02 + j * 0.25, 0.395), Vector3(0.08, 0.15, 0.02), CARGAS[(i + j + _variante) % 5])
	_caixa(Vector3(0, 0.6, 0.39), Vector3(0.84, 0.18, 0.03), ESCURO, "metal")
	_caixa(Vector3(0.3, 0.92, 0.39), Vector3(0.14, 0.2, 0.03), Color("c0c4ca"), "metal")
	_caixa(Vector3(0, 0.25, 0.38), Vector3(0.6, 0.22, 0.04), Color("2a2d33"), "metal")

func _banco() -> void:
	if _longe:
		return
	for i in 4:
		_caixa(Vector3(0, 0.46, -0.18 + i * 0.12), Vector3(1.8, 0.05, 0.1), C.madeira_clara, "madeira")
	for i in 3:
		_caixa(Vector3(0, 0.62 + i * 0.13, -0.28), Vector3(1.8, 0.09, 0.04), C.madeira_clara, "madeira", false, Basis(Vector3.RIGHT, 0.15))
	for s: int in [-1, 1]:
		_caixa(Vector3(s * 0.8, 0.23, 0), Vector3(0.06, 0.46, 0.5), ESCURO, "metal")
		_caixa(Vector3(s * 0.8, 0.62, -0.27), Vector3(0.06, 0.5, 0.06), ESCURO, "metal")
	_solido(Vector3(0, 0.25, 0), Vector3(1.8, 0.5, 0.5))

func _lixeira() -> void:
	if _longe:
		return
	var cores := [C.conteiner_verde, C.conteiner_azul, AMARELO]
	for k in 3:
		var p := Vector3(-0.5 + k * 0.5, 0, 0)
		_caixa(p + Vector3.UP * 0.45, Vector3(0.42, 0.9, 0.42), Color("d9dbdd"), "metal")
		_caixa(p + Vector3(0, 0.92, 0), Vector3(0.44, 0.06, 0.44), cores[k])
		_caixa(p + Vector3(0, 0.75, 0.215), Vector3(0.22, 0.08, 0.01), ESCURO, "metal")
	_solido(Vector3(0, 0.45, 0), Vector3(1.4, 0.9, 0.44))

func _bicicleta() -> void:
	if _longe:
		return
	var cor: Color = [Color("d94f4f"), Color("3f9fd1"), Color("e8c04a")][_variante]
	for zr: float in [-0.52, 0.52]:
		for k in 12:
			var a0 := TAU * k / 12.0
			var a1 := TAU * (k + 1) / 12.0
			var p0 := Vector3(0, 0.33 + sin(a0) * 0.32, zr + cos(a0) * 0.32)
			var p1 := Vector3(0, 0.33 + sin(a1) * 0.32, zr + cos(a1) * 0.32)
			_viga(p0, p1, 0.035, Color("25272b"))
	var eixo_t := Vector3(0, 0.33, -0.52)
	var eixo_d := Vector3(0, 0.33, 0.52)
	var selim := Vector3(0, 0.82, -0.18)
	var guidao := Vector3(0, 0.95, 0.38)
	var pedal := Vector3(0, 0.33, -0.05)
	for par in [[eixo_t, selim], [selim, pedal], [pedal, eixo_t], [pedal, guidao], [guidao, eixo_d], [selim, Vector3(0, 0.82, 0.3)]]:
		_viga(par[0], par[1], 0.045, cor)
	_caixa(selim + Vector3(0, 0.05, 0), Vector3(0.12, 0.05, 0.25), Color("25272b"))
	_caixa(guidao + Vector3(0, 0.03, 0), Vector3(0.5, 0.04, 0.04), Color("25272b"), "metal")
	_caixa(Vector3(0, 0.85, 0.55), Vector3(0.3, 0.2, 0.25), Color("b9bdc2"), "metal")

func _poste_luz() -> void:
	var cinza := Color("4a5160")
	if _longe:
		return
	_tubo(Vector3.ZERO, Vector3(0, 6.4, 0), 0.09, cinza, 8, 0.06)
	_caixa(Vector3(0, 0.25, 0), Vector3(0.32, 0.5, 0.32), cinza, "metal")
	# braço curvo sobre a rua (+Z)
	var a := Vector3(0, 6.4, 0)
	var pontos := [a, Vector3(0, 6.75, 0.35), Vector3(0, 6.9, 0.95), Vector3(0, 6.85, 1.6)]
	for i in 3:
		_viga(pontos[i], pontos[i + 1], 0.08, cinza)
	_caixa(Vector3(0, 6.78, 1.75), Vector3(0.36, 0.14, 0.7), cinza, "metal")
	_caixa(Vector3(0, 6.7, 1.75), Vector3(0.28, 0.03, 0.58), Color("fff0c8"), "luz")
	_solido(Vector3(0, 3.2, 0), Vector3(0.2, 6.4, 0.2))

func _poste_energia() -> void:
	var concreto := Color("b8b4ab")
	if _longe:
		return
	_tubo(Vector3.ZERO, Vector3(0, 8.6, 0), 0.15, concreto, 8, 0.11, "fosco")
	for y: float in [7.6, 8.3]:
		_caixa(Vector3(0, y, 0), Vector3(1.9, 0.12, 0.12), Color("6b6f75"), "metal")
		for s: int in [-1, 0, 1]:
			_tubo(Vector3(s * 0.8, y + 0.06, 0), Vector3(s * 0.8, y + 0.22, 0), 0.04, Color("e8e2cf"), 6, -1, "fosco")
	_tubo(Vector3(0.28, 6.2, 0), Vector3(0.28, 7.0, 0), 0.24, Color("8a9098"), 8)
	_caixa(Vector3(0, 2.6, 0.16), Vector3(0.18, 0.5, 0.05), AMARELO)
	_solido(Vector3(0, 4.3, 0), Vector3(0.3, 8.6, 0.3))

func _placa_transito() -> void:
	if _longe:
		return
	_tubo(Vector3.ZERO, Vector3(0, 2.4, 0), 0.04, Color("9aa0a8"), 6)
	var c := Vector3(0, 2.55, 0.05)
	match _variante:
		0:
			# triângulo vermelho invertido (pare)
			_face(c + Vector3(-0.42, 0.3, 0), c + Vector3(0, -0.42, 0), c + Vector3(0.42, 0.3, 0), c + Vector3(0.42, 0.3, 0), Color("d84a42"))
			_face(c + Vector3(-0.42, 0.3, -0.02), c + Vector3(0.42, 0.3, -0.02), c + Vector3(0, -0.42, -0.02), c + Vector3(0, -0.42, -0.02), Color("9aa0a8"))
			_face(c + Vector3(-0.24, 0.17, 0.01), c + Vector3(0, -0.24, 0.01), c + Vector3(0.24, 0.17, 0.01), c + Vector3(0.24, 0.17, 0.01), CREME)
		1:
			# círculo azul com seta
			for k in 12:
				var a0 := TAU * k / 12.0
				var a1 := TAU * (k + 1) / 12.0
				_face(c, c + Vector3(cos(a0), sin(a0), 0) * 0.32, c + Vector3(cos(a1), sin(a1), 0) * 0.32, c + Vector3(cos(a1), sin(a1), 0) * 0.32, Color("3a73c9"))
			_caixa(c + Vector3(0, -0.05, 0.012), Vector3(0.08, 0.3, 0.01), CREME)
			_face(c + Vector3(-0.16, 0.08, 0.02), c + Vector3(0.16, 0.08, 0.02), c + Vector3(0, 0.24, 0.02), c + Vector3(0, 0.24, 0.02), CREME)
		_:
			# placa retangular azul (indicação)
			_caixa(c + Vector3(0, 0.1, 0), Vector3(1.1, 0.55, 0.04), Color("2f6fbf"))
			_caixa(c + Vector3(-0.2, 0.18, 0.025), Vector3(0.5, 0.07, 0.01), CREME)
			_caixa(c + Vector3(0.1, 0.02, 0.025), Vector3(0.6, 0.07, 0.01), CREME)
			_face(c + Vector3(0.3, 0.26, 0.03), c + Vector3(0.3, 0.1, 0.03), c + Vector3(0.45, 0.18, 0.03), c + Vector3(0.45, 0.18, 0.03), CREME)

func _canteiro() -> void:
	if _longe:
		return
	_caixa(Vector3(0, 0.22, 0), Vector3(2.4, 0.44, 1.2), C.pedra, "fosco", true)
	_caixa(Vector3(0, 0.445, 0), Vector3(2.2, 0.02, 1.0), C.terra.darkened(0.2))

func _ponto_onibus() -> void:
	if _longe:
		_caixa(Vector3(0, 1.3, 0), Vector3(3.6, 2.6, 1.4), Color("9fb3c4"))
		return
	_caixa(Vector3(0, 2.6, 0), Vector3(3.8, 0.12, 1.6), Color("2f6fbf"), "metal")
	for s: int in [-1, 1]:
		_caixa(Vector3(s * 1.75, 1.3, -0.6), Vector3(0.08, 2.6, 0.08), FERRO, "metal")
		_caixa(Vector3(s * 1.75, 1.3, 0.6), Vector3(0.08, 2.6, 0.08), FERRO, "metal")
	_vidros.append([Transform3D(Basis.IDENTITY, Vector3(0, 1.4, -0.62)), Vector2(3.4, 2.1)])
	_caixa(Vector3(0, 0.45, -0.35), Vector3(2.6, 0.06, 0.4), C.madeira_clara, "madeira")
	_caixa(Vector3(1.75, 1.5, 0.66), Vector3(0.05, 1.2, 0.5), CREME, "luz")
	_solido(Vector3(0, 1.3, -0.62), Vector3(3.6, 2.6, 0.1))
