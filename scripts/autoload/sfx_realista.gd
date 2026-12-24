class_name SfxRealista
## Síntese dos sons "realistas" (passos por superfície, pouso, cápsula caindo, ferrolho,
## sirene de ataque aéreo e versão distante dos tiros). Tudo por código, sem arquivos.
## Devolve amostras (PackedFloat32Array); quem monta o AudioStreamWAV é o Sfx.

const RATE := 22050
const SUPERFICIES := ["grama", "terra", "areia", "neve", "pedra", "madeira", "metal", "gelo", "lama", "agua"]

# ---------------------------------------------------------------- utilidades
static func _rz(n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = rng.randf_range(-1.0, 1.0)
	return x

## Filtro passa-faixa (biquad) com ressonância q.
static func _pf(x: PackedFloat32Array, f: float, q: float) -> PackedFloat32Array:
	var w0 := TAU * minf(f, RATE * 0.45) / RATE
	var al := sin(w0) / (2.0 * q)
	var a0 := 1.0 + al
	var b0 := al / a0
	var b2 := -al / a0
	var a1 := -2.0 * cos(w0) / a0
	var a2 := (1.0 - al) / a0
	var y := PackedFloat32Array()
	y.resize(x.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in x.size():
		var v := b0 * x[i] + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x[i]
		y2 = y1
		y1 = v
		y[i] = v
	return y

## Passa-baixa de 2 polos simples (corte em Hz).
static func _pb(x: PackedFloat32Array, f: float) -> PackedFloat32Array:
	var a := clampf(TAU * f / RATE, 0.001, 0.99)
	var y := PackedFloat32Array()
	y.resize(x.size())
	var l1 := 0.0
	var l2 := 0.0
	for i in x.size():
		l1 += (x[i] - l1) * a
		l2 += (l1 - l2) * a
		y[i] = l2
	return y

## Estalos esparsos (grãos de terra, cascalho, neve quebrando).
static func _graos(n: int, rng: RandomNumberGenerator, densidade: float, t0: int, t1: int) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(n)
	for i in range(t0, mini(t1, n)):
		if rng.randf() < densidade:
			var amp := rng.randf_range(0.3, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)
			for k in 18:
				if i + k < n:
					x[i + k] += amp * exp(-k * 0.35) * (1.0 if k % 2 == 0 else -0.6)
	return x

static func _normalizar(s: PackedFloat32Array, alvo: float) -> PackedFloat32Array:
	var pico := 0.0
	for v in s:
		pico = maxf(pico, absf(v))
	var k := alvo / maxf(pico, 0.0001)
	for i in s.size():
		s[i] *= k
	return s

static func _ecos(s: PackedFloat32Array, lista: Array) -> void:
	for e: Array in lista:
		var d := int(float(e[0]) * RATE)
		var g: float = e[1]
		for i in range(s.size() - 1, d - 1, -1):
			s[i] += s[i - d] * g

# ---------------------------------------------------------------- passos
## Um passo: calcanhar + rolagem até a ponta do pé, com a textura do chão.
## forca 0 = andando (toque sutil, calcanhar rola até a ponta), 1 = correndo (pisada
## de antepé, com peso do corpo e o equipamento chacoalhando).
static func passo(sup: String, semente: int, forca := 0.5) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var dur := 0.26
	var n := int(RATE * dur)
	var rz := _rz(n, rng)
	var s := PackedFloat32Array()
	s.resize(n)
	# o antepé toca depois do calcanhar; correndo os dois quase juntos
	var ponta := rng.randf_range(0.055, 0.08) * lerpf(1.0, 0.35, forca)
	var ip := int(ponta * RATE)
	match sup:
		"grama":
			var folhas := _pf(rz, rng.randf_range(2200.0, 3200.0), 0.7)
			var gr := _pf(_graos(n, rng, 0.08, 0, int(0.16 * RATE)), 2600.0, 0.8)
			var baixo := _pb(rz, 260.0)
			for i in n:
				var t := float(i) / RATE
				var e1 := exp(-t * 32.0)
				var e2 := exp(-maxf(t - ponta, 0.0) * 26.0) * (1.0 if i >= ip else 0.0)
				s[i] = folhas[i] * (e1 * 0.55 + e2 * 0.45) * 0.7 + gr[i] * 0.35 + baixo[i] * 2.2 * e1
		"terra":
			var gr := _pf(_graos(n, rng, 0.16, 0, int(0.15 * RATE)), 1500.0, 0.9)
			var meio := _pf(rz, 750.0, 0.9)
			for i in n:
				var t := float(i) / RATE
				var e1 := exp(-t * 38.0)
				var e2 := exp(-maxf(t - ponta, 0.0) * 30.0) * (1.0 if i >= ip else 0.0)
				var baque := sin(t * TAU * (95.0 - t * 120.0)) * exp(-t * 40.0)
				s[i] = meio[i] * (e1 + e2 * 0.6) * 0.8 + gr[i] * 0.5 + baque * 0.55
		"areia":
			var chiado := _pf(rz, rng.randf_range(1100.0, 1500.0), 0.6)
			var fundo := _pb(rz, 420.0)
			for i in n:
				var t := float(i) / RATE
				# areia "escorre": ataque mais lento, cauda mais longa
				var e := smoothstep(0.0, 0.025, t) * exp(-t * 16.0)
				var e2 := smoothstep(ponta, ponta + 0.03, t) * exp(-maxf(t - ponta, 0.0) * 14.0)
				s[i] = chiado[i] * (e + e2 * 0.7) * 0.75 + fundo[i] * 2.0 * e
		"neve":
			var crocante := _pb(_graos(n, rng, 0.32, 0, int(0.2 * RATE)), 2400.0)
			var squeak := 0.0
			var fase := 0.0
			for i in n:
				var t := float(i) / RATE
				var e := smoothstep(0.0, 0.02, t) * exp(-t * 11.0)
				fase += (520.0 + t * 900.0) / RATE
				squeak = sin(fase * TAU) * exp(-t * 18.0) * 0.12 * smoothstep(0.01, 0.05, t)
				s[i] = crocante[i] * e * 1.4 + squeak
		"pedra":
			var clique := _pf(rz, rng.randf_range(2600.0, 3400.0), 1.4)
			var tapa := _pf(rz, 420.0, 1.6)
			for i in n:
				var t := float(i) / RATE
				var e1 := exp(-t * 95.0)
				var e2 := exp(-maxf(t - ponta, 0.0) * 110.0) * (1.0 if i >= ip else 0.0)
				s[i] = clique[i] * (e1 + e2 * 0.7) * 1.2 + tapa[i] * exp(-t * 55.0) * 1.3
			_ecos(s, [[0.031, 0.22], [0.057, 0.12]])
		"madeira":
			var k1 := _pf(rz, rng.randf_range(190.0, 240.0), 7.0)
			var k2 := _pf(rz, rng.randf_range(480.0, 560.0), 5.0)
			var k3 := _pf(rz, 1700.0, 1.2)
			for i in n:
				var t := float(i) / RATE
				var e := exp(-t * 34.0)
				var e2 := exp(-maxf(t - ponta, 0.0) * 40.0) * (1.0 if i >= ip else 0.0)
				s[i] = k1[i] * (e + e2 * 0.5) * 3.0 + k2[i] * (e + e2) * 1.6 + k3[i] * exp(-t * 120.0) * 0.6
		"metal":
			var parciais := [[rng.randf_range(380.0, 430.0), 9.0], [rng.randf_range(1050.0, 1200.0), 12.0], [rng.randf_range(2200.0, 2500.0), 16.0], [3700.0, 22.0]]
			var bate := _pf(rz, 1500.0, 1.0)
			for i in n:
				var t := float(i) / RATE
				var v := bate[i] * exp(-t * 90.0) * 0.8
				for pr: Array in parciais:
					v += sin(TAU * float(pr[0]) * t) * exp(-t * float(pr[1])) * 0.18
					if t > ponta:
						v += sin(TAU * float(pr[0]) * 1.03 * (t - ponta)) * exp(-(t - ponta) * float(pr[1]) * 1.3) * 0.09
				s[i] = v
		"gelo":
			var clique := _pf(rz, 3800.0, 2.0)
			var vidro := 0.0
			var chiado := _pf(rz, 5200.0, 0.8)
			for i in n:
				var t := float(i) / RATE
				vidro = sin(TAU * 2900.0 * t) * exp(-t * 45.0) * 0.12 + sin(TAU * 4700.0 * t) * exp(-t * 60.0) * 0.06
				s[i] = clique[i] * exp(-t * 120.0) * 1.3 + vidro + chiado[i] * smoothstep(0.02, 0.06, t) * exp(-t * 14.0) * 0.12
		"agua":
			# o pé entra (chape curto) e puxa a água atrás (chuá agudo)
			var chape := _pf(rz, rng.randf_range(700.0, 1000.0), 0.8)
			var chua := _pf(_rz(n, rng), rng.randf_range(2300.0, 3200.0), 0.6)
			for i in n:
				var t := float(i) / RATE
				var e1 := smoothstep(0.0, 0.004, t) * exp(-t * 26.0)
				var e2 := smoothstep(0.02, 0.07, t) * exp(-maxf(t - 0.07, 0.0) * 17.0)
				s[i] = chape[i] * e1 * 1.6 + chua[i] * e2 * 0.55 + sin(t * TAU * (120.0 - t * 200.0)) * e1 * 0.5
		"lama":
			var agua := _rz(n, rng)
			var corte := 0.0
			var l1 := 0.0
			for i in n:
				var t := float(i) / RATE
				corte = 0.06 + 0.1 * absf(sin(t * 60.0 + rng.randf() * 0.2))
				l1 += (agua[i] - l1) * corte
				var e := smoothstep(0.0, 0.01, t) * exp(-t * 14.0)
				# "chupada" da lama quando o pé sai
				var pop := sin(TAU * (160.0 - t * 200.0) * t) * exp(-maxf(t - 0.14, 0.0) * 50.0) * (1.0 if t > 0.14 else 0.0) * 0.35
				s[i] = l1 * e * 2.6 + pop
	_intensidade(s, sup, forca, rng)
	return _normalizar(s, lerpf(0.5, 0.86, forca))

## Andando: ataque macio e sem agudos; correndo: baque grave do peso do corpo,
## tecido da roupa e um tilintar leve do equipamento.
static func _intensidade(s: PackedFloat32Array, sup: String, forca: float, rng: RandomNumberGenerator) -> void:
	var n := s.size()
	var lp := 0.0
	var corte := lerpf(0.22, 1.0, forca)          # passa-baixa de um polo (andando abafa)
	var macio := lerpf(0.012, 0.002, forca)       # rolar do calcanhar
	var grave := 0.0 if sup in ["neve", "areia", "lama"] else 0.32 * forca
	var f0 := rng.randf_range(70.0, 95.0)
	var pano := _pf(_rz(n, rng), rng.randf_range(1500.0, 2100.0), 0.5)
	var tl := [rng.randf_range(2900.0, 3300.0), rng.randf_range(4300.0, 4800.0)]
	var tl_t := rng.randf_range(0.018, 0.04)
	for i in n:
		var t := float(i) / RATE
		lp += (s[i] - lp) * corte
		var v := lerpf(lp, s[i], forca * 0.6) * smoothstep(0.0, macio, t)
		v += sin(TAU * (f0 - t * 90.0) * t) * exp(-t * 34.0) * grave
		if forca > 0.4:
			var k := (forca - 0.4) / 0.6
			v += pano[i] * smoothstep(0.01, 0.05, t) * exp(-t * 18.0) * 0.12 * k
			if t > tl_t:
				var u := t - tl_t
				v += (sin(TAU * tl[0] * u) + sin(TAU * tl[1] * u) * 0.6) * exp(-u * 55.0) * 0.035 * k
		s[i] = v

# ---------------------------------------------------------------- pouso
## Pouso: baque do corpo + botas no chão + equipamento chacoalhando + roupa.
static func pouso(forte: bool, semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var dur := 0.75 if forte else 0.45
	var n := int(RATE * dur)
	var rz := _rz(n, rng)
	var gr := _pf(_graos(n, rng, 0.25 if forte else 0.14, 0, int(0.25 * RATE)), 1600.0, 0.8)
	var roupa := _pf(rz, 900.0, 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	var clinks := []
	for k in (6 if forte else 4):
		clinks.append([rng.randf_range(0.015, 0.2), rng.randf_range(2300.0, 4200.0), rng.randf_range(0.3, 0.8)])
	var fase := 0.0
	for i in n:
		var t := float(i) / RATE
		fase += (62.0 - t * 30.0) / RATE
		var baque := sin(fase * TAU) * exp(-t * (14.0 if forte else 22.0)) * (1.5 if forte else 1.0)
		var bota := gr[i] * exp(-t * 18.0) * (1.4 if forte else 1.0)
		var pano := roupa[i] * smoothstep(0.0, 0.04, t) * exp(-t * 9.0) * 0.18
		var metal := 0.0
		for c: Array in clinks:
			var tc := t - float(c[0])
			if tc > 0.0:
				metal += sin(TAU * float(c[1]) * tc) * exp(-tc * 70.0) * float(c[2]) * 0.16
		s[i] = tanh((baque + bota + pano + metal) * 1.4)
	if forte:
		# terra caindo de volta e um "ronco" do impacto
		var poeira := _pb(rz, 500.0)
		for i in n:
			var t := float(i) / RATE
			s[i] += poeira[i] * smoothstep(0.05, 0.15, t) * exp(-t * 5.0) * 1.2
	return _normalizar(s, 0.9)

# ---------------------------------------------------------------- cápsula e ferrolho
## Cápsula de latão quicando no chão: 3 toques metálicos cada vez mais fracos.
static func capsula(semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var n := int(RATE * 0.45)
	var s := PackedFloat32Array()
	s.resize(n)
	var base := rng.randf_range(3600.0, 4400.0)
	var toques := [[0.0, 1.0], [rng.randf_range(0.09, 0.13), 0.55], [rng.randf_range(0.17, 0.22), 0.3], [rng.randf_range(0.24, 0.28), 0.15]]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for tq: Array in toques:
			var tt := t - float(tq[0])
			if tt >= 0.0:
				var a: float = tq[1]
				v += (sin(TAU * base * tt) * 0.5 + sin(TAU * base * 1.52 * tt) * 0.3 + sin(TAU * base * 2.31 * tt) * 0.2) * exp(-tt * 38.0) * a
		s[i] = v
	return _normalizar(s, 0.5)

## Ferrolho da sniper: levanta, puxa (atrito metálico), empurra e trava.
static func ferrolho(semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var n := int(RATE * 0.62)
	var rz := _rz(n, rng)
	var atrito := _pf(rz, 3100.0, 1.5)
	var clique := _pf(rz, 2400.0, 3.0)
	var s := PackedFloat32Array()
	s.resize(n)
	var eventos := [[0.0, 1.0], [0.18, 0.7], [0.38, 0.8], [0.52, 1.1]]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for ev: Array in eventos:
			var tt := t - float(ev[0])
			if tt >= 0.0:
				v += clique[i] * exp(-tt * 160.0) * float(ev[1]) * 1.6
		# deslizar para trás e para frente
		if t > 0.05 and t < 0.17:
			v += atrito[i] * sin((t - 0.05) / 0.12 * PI) * 0.35
		if t > 0.27 and t < 0.37:
			v += atrito[i] * sin((t - 0.27) / 0.1 * PI) * 0.3
		s[i] = v
	return _normalizar(s, 0.7)

# ---------------------------------------------------------------- sirene
## Sirene de ataque aéreo (rotor mecânico): sobe devagar, segura e desce num lamento.
## Dois rotores em terça menor (dissonância típica), corneta girando (volume ondula),
## ar soprado, distância (abafado) e eco da cidade/morros.
static func sirene() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var dur := 9.0
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var ar := _pf(_rz(n, rng), 1300.0, 0.7)
	var f1 := 0.0
	var f2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var f: float
		if t < 3.2:
			f = 120.0 + 360.0 * (1.0 - exp(-t * 1.1)) / (1.0 - exp(-3.2 * 1.1))
		elif t < 5.2:
			f = 480.0 + sin(t * 3.1) * 3.0
		else:
			f = 100.0 + 380.0 * exp(-(t - 5.2) * 0.62)
		f1 += f / RATE
		f2 += f * 1.19 / RATE
		# timbre de rotor: seno "quadrado" (saturado) + harmônicos
		var r1 := tanh(sin(f1 * TAU) * 2.4) * 0.6 + sin(f1 * TAU * 2.0) * 0.18 + sin(f1 * TAU * 3.0) * 0.08
		var r2 := tanh(sin(f2 * TAU) * 2.0) * 0.45 + sin(f2 * TAU * 2.0) * 0.12
		var giro := 0.62 + 0.38 * cos(TAU * 0.21 * t)
		var env := smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(dur - 1.2, dur, t))
		var sopro := ar[i] * 0.08 * clampf(f / 480.0, 0.0, 1.0)
		s[i] = (r1 + r2 + sopro) * giro * env
	s = _pb(s, 2300.0)
	_ecos(s, [[0.23, 0.36], [0.47, 0.24], [0.81, 0.16], [1.3, 0.1]])
	return _normalizar(s, 0.8)

# ---------------------------------------------------------------- tiro distante
## Versão de longe de um tiro: graves e agudos somem (só o "bum" abafado sobra),
## ecos longos dos morros; supersônico: o estalo da bala chega antes do estampido.
static func tiro_longe(perto: PackedFloat32Array, rate_origem: int, supersonico: bool, semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	# reamostra para 22 050 Hz
	var n0 := perto.size()
	var n := int(n0 * float(RATE) / rate_origem)
	var atraso := int((0.12 if supersonico else 0.0) * RATE)
	var s := PackedFloat32Array()
	s.resize(n + atraso + int(0.9 * RATE))
	for i in n:
		var j := mini(int(i * float(rate_origem) / RATE), n0 - 1)
		s[i + atraso] = perto[j]
	s = _pb(s, 850.0)
	if supersonico:
		var rz := _rz(int(0.01 * RATE), rng)
		var estalo := _pf(rz, 3200.0, 0.8)
		for i in estalo.size():
			var t := float(i) / RATE
			s[i] += estalo[i] * exp(-t * 900.0) * 1.8 + (0.9 if i < 3 else (-0.7 if i < 7 else 0.0))
	_ecos(s, [[0.29, 0.34], [0.61, 0.22], [1.0, 0.12]])
	return _normalizar(s, 0.75)

# ---------------------------------------------------------------- água
## Bolha: assobio curto que sobe de tom (o som real de uma bolha na água).
static func _gota(s: PackedFloat32Array, t0: float, f0: float, dur: float, vol: float) -> void:
	var i0 := int(t0 * RATE)
	var fase := 0.0
	for i in mini(int(dur * RATE), s.size() - i0):
		var t := float(i) / RATE
		fase += TAU * f0 * (1.0 + 0.9 * t / dur) / RATE
		s[i0 + i] += sin(fase) * vol * minf(t * 400.0, 1.0) * exp(-t / dur * 4.0)

## Corpo batendo na água. forca 0 = mão, 1 = carro. lama = grave, sem brilho.
static func splash(forca: float, lama: bool, semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var dur := lerpf(0.45, 1.3, forca)
	var n := int(RATE * dur)
	var baque := _pb(_rz(n, rng), lerpf(420.0, 170.0, forca))
	var corpo := _pf(_rz(n, rng), 520.0 if lama else lerpf(1150.0, 700.0, forca), 0.6)
	var chuva := _pf(_rz(n, rng), 1200.0 if lama else 3300.0, 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	var v := 0.0
	for i in n:
		var t := float(i) / RATE
		var e0 := minf(t * 300.0, 1.0) * exp(-t * lerpf(24.0, 10.0, forca))
		var e1 := smoothstep(0.0, 0.03, t) * exp(-t * lerpf(9.0, 4.0, forca))
		# os pingos caindo de volta: ruído picotado
		if i % 180 == 0:
			v = rng.randf()
		var e2 := smoothstep(0.08, 0.25, t / dur) * (1.0 - t / dur) * (0.35 + 0.65 * v)
		s[i] = baque[i] * e0 * lerpf(1.2, 4.0, forca) + corpo[i] * e1 * 1.3 + chuva[i] * e2 * (0.25 if lama else 0.6)
	for k in int(lerpf(3.0, 12.0, forca)):
		_gota(s, rng.randf_range(0.08, dur * 0.7), rng.randf_range(180.0, 420.0) if lama else rng.randf_range(420.0, 1300.0), rng.randf_range(0.03, 0.09), 0.16)
	return _normalizar(s, lerpf(0.5, 0.92, forca))

static func bolhas(dur: float, quantas: int, semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var s := PackedFloat32Array()
	s.resize(int(RATE * dur))
	for k in quantas:
		_gota(s, rng.randf_range(0.0, dur * 0.82), rng.randf_range(210.0, 760.0), rng.randf_range(0.04, 0.12), rng.randf_range(0.15, 0.45))
	return _normalizar(s, 0.6)

## Braçada: a água é empurrada devagar.
static func bracada(submersa: bool, semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var n := int(RATE * 0.6)
	var a := _pf(_rz(n, rng), 330.0 if submersa else 900.0, 0.7)
	var b := _pf(_rz(n, rng), 2600.0, 0.6)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var u := float(i) / n
		var e := sin(PI * pow(u, 0.6))
		s[i] = a[i] * e * e + (0.0 if submersa else b[i] * e * smoothstep(0.35, 0.6, u) * 0.4)
	if not submersa:
		for k in 4:
			_gota(s, rng.randf_range(0.2, 0.5), rng.randf_range(500.0, 1200.0), 0.05, 0.12)
	return _normalizar(s, 0.5)

## Puxada de ar depois de muito tempo sem respirar.
static func respira(semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var n := int(RATE * 1.1)
	var a := _pf(_rz(n, rng), 1500.0, 1.3)
	var b := _pf(_rz(n, rng), 2700.0, 1.6)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var puxa := smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(0.42, 0.5, t))
		var solta := smoothstep(0.58, 0.68, t) * (1.0 - smoothstep(0.7, 1.1, t))
		s[i] = (a[i] * 0.8 + b[i] * 0.7) * puxa + a[i] * solta * 0.45
	return _normalizar(s, 0.6)

## Fundo d'água: rumor grave com bolhas soltas (para tocar em laço).
static func fundo_agua() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var n := int(RATE * 4.4)
	var a := _pb(_pb(_rz(n, rng), 240.0), 240.0)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = a[i] * 5.0 * (0.8 + 0.2 * sin(t * TAU / 2.0))
	for k in 7:
		_gota(s, rng.randf_range(0.3, 3.8), rng.randf_range(200.0, 520.0), 0.09, 0.08)
	return _normalizar(s, 0.5)

## Motor morrendo com água: tosse, engasga e para em bolhas.
static func motor_afoga() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var n := int(RATE * 2.2)
	var rz := _pf(_rz(n, rng), 380.0, 0.8)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(62.0, 14.0, clampf(t / 1.5, 0.0, 1.0))
		fase = fmod(fase + f / RATE, 1.0)
		var pulso := exp(-fase * 9.0) * (1.0 - smoothstep(1.2, 1.6, t))
		s[i] = (sin(TAU * 70.0 * t) * 0.6 + rz[i] * 1.3) * pulso
	for k in 16:
		_gota(s, rng.randf_range(0.5, 2.0), rng.randf_range(150.0, 420.0), 0.1, 0.22)
	return _normalizar(s, 0.85)

# ---------------------------------------------------------------- abates
## Metal batido: parciais que não são múltiplas exatas, cada uma morrendo no seu tempo.
static func _metal(s: PackedFloat32Array, t0: float, f: float, dur: float, vol: float) -> void:
	var i0 := int(t0 * RATE)
	for p: Array in [[1.0, 1.0, 1.0], [2.76, 0.6, 0.55], [5.4, 0.38, 0.3], [8.93, 0.2, 0.16]]:
		var w: float = TAU * f * float(p[0]) / RATE
		var q: float = 5.0 / (dur * float(p[2]) * RATE)
		for i in mini(int(dur * RATE), s.size() - i0):
			s[i0 + i] += sin(w * i) * exp(-i * q) * vol * float(p[1])

## Confirmação de abate: soco grave e um "tim" de medalha. Cabeça: estalo seco e metal agudo.
static func abate(cabeca: bool) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 901
	var n := int(RATE * (0.75 if cabeca else 0.5))
	var estalo := _pf(_rz(n, rng), 3400.0 if cabeca else 1500.0, 0.7)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	for i in n:
		var t := float(i) / RATE
		fase += TAU * (48.0 + 120.0 * exp(-t * 32.0)) / RATE
		s[i] = sin(fase) * exp(-t * 15.0) * 0.95 + estalo[i] * exp(-t * (70.0 if cabeca else 48.0)) * 1.5
	if cabeca:
		_metal(s, 0.012, 1480.0, 0.6, 0.34)
		_metal(s, 0.07, 2217.0, 0.5, 0.2)
	else:
		_metal(s, 0.025, 880.0, 0.4, 0.22)
	return _normalizar(s, 0.85)

## Conquista: acorde de metal subindo, com varredura de ar. nivel 1..3 = mais cheio.
static func conquista(nivel: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 910 + nivel
	var n := int(RATE * (0.7 + 0.3 * nivel))
	var ar := _pf(_rz(n, rng), 1900.0, 0.6)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = ar[i] * smoothstep(0.0, 0.09, t) * exp(-maxf(t - 0.09, 0.0) * 12.0) * 0.5
	var notas := [[392.0, 587.33], [349.23, 523.25, 698.46], [293.66, 440.0, 587.33, 880.0]][nivel - 1] as Array
	for k in notas.size():
		var f: float = notas[k]
		_metal(s, 0.05 + k * 0.055, f, n / RATE - 0.3, 0.2)
		for i in n - int(0.3 * RATE):
			var t := float(i) / RATE
			var v := fmod(t * f, 1.0) * 2.0 - 1.0
			s[i + int((0.05 + k * 0.055) * RATE)] += (v * 0.35 + sin(TAU * f * 0.5 * t) * 0.6) * smoothstep(0.0, 0.03, t) * exp(-t * 4.2) * 0.13
	return _normalizar(s, 0.75)
