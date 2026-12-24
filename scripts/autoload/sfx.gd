extends Node
## Sons gerados por código (nenhum arquivo de áudio externo).
## Cada som é um AudioStreamWAV sintetizado uma vez na inicialização.

const RATE := 22050
var _streams := {}
var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _next_2d := 0
var _next_3d := 0
var _variantes := {}
var _vez := {}

## Parâmetros dos tiros por categoria: [grave inicial Hz, grave final Hz, duração do grave (s),
## estalo Hz, duração do estalo, cauda (s), corte da cauda Hz, saturação, duração total].
const TIRO := {
	"pistol": [230.0, 75.0, 0.05, 2900.0, 0.035, 0.35, 950.0, 2.4, 0.55],
	"smg": [200.0, 70.0, 0.04, 3300.0, 0.028, 0.28, 1000.0, 2.2, 0.42],
	"rifle": [160.0, 55.0, 0.075, 2300.0, 0.05, 0.6, 760.0, 2.8, 0.85],
	"shotgun": [115.0, 40.0, 0.13, 1500.0, 0.085, 0.85, 620.0, 3.4, 1.1],
	"sniper": [100.0, 34.0, 0.16, 2600.0, 0.03, 1.3, 520.0, 3.2, 1.5],
}
const RATE_TIRO := 24000

var _tarefa := -1

## Fechar o jogo durante a síntese: espera a thread terminar antes de liberar este nó
## (senão ela chamava _make num objeto já liberado).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _tarefa >= 0:
		Carga.esperar(_tarefa)
		_tarefa = -1

func _ready() -> void:
	# Sons leves (UI) já na hora; o resto é sintetizado numa thread para não travar a
	# abertura do jogo no celular. Até ficar pronto, o som pedido só não toca.
	_streams["ui"] = _tone(1000.0, 0.04, 0.3)
	_streams["contagem"] = _tone(880.0, 0.08, 0.35)
	_tarefa = Carga.tarefa(_sintetizar_tudo, "sfx")
	Settings._garantir_barramentos()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Efeitos"
		add_child(p)
		_players_2d.append(p)
	for i in 20:
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = 330.0   # tiro se ouve de longe (versão abafada acima de 60 m)
		p3.unit_size = 8.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.bus = "Efeitos"
		add_child(p3)
		_players_3d.append(p3)

## Câmera debaixo d'água: abafa só o barramento de efeitos, com transição curta. É um filtro
## no barramento: os volumes escolhidos pelo jogador não mudam.
var _filtro: AudioEffectLowPassFilter
var _abafado := false
const DE_INTERFACE := ["ui", "contagem", "folego_baixo", "respira", "heal", "pickup"]

func abafar(sim: bool) -> void:
	if sim == _abafado:
		return
	_abafado = sim
	var barra := AudioServer.get_bus_index("Efeitos")
	if _filtro == null:
		_filtro = AudioEffectLowPassFilter.new()
		_filtro.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(barra, _filtro)
	_ligar_filtro(true)
	var tw := create_tween()
	tw.tween_property(_filtro, "cutoff_hz", 650.0 if sim else 20000.0, 0.18)
	if not sim:
		tw.tween_callback(func() -> void:
			if not _abafado:
				_ligar_filtro(false))

## Procura o filtro no canal: a posição muda quando outro efeito entra ou sai.
func _ligar_filtro(sim: bool) -> void:
	var barra := AudioServer.get_bus_index("Efeitos")
	for i in AudioServer.get_bus_effect_count(barra):
		if AudioServer.get_bus_effect(barra, i) == _filtro:
			AudioServer.set_bus_effect_enabled(barra, i, sim)

## Toca um som "na cabeça" do jogador.
func play(name: String, volume_db := 0.0, pitch_var := 0.06) -> void:
	if not _streams.has(name):
		return
	var p := _players_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _players_2d.size()
	p.stream = _escolher(name)
	# debaixo d'água os avisos e a interface não passam pelo filtro
	p.bus = "Interface" if _abafado and name in DE_INTERFACE else "Efeitos"
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

## Toca um som posicional (tiros e passos de inimigos).
func play_at(name: String, pos: Vector3, volume_db := 0.0) -> void:
	if not _streams.has(name):
		return
	var p := _players_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _players_3d.size()
	# tiro distante: troca pela versão abafada com eco
	var cam := get_viewport().get_camera_3d()
	if cam and _variantes.has(name + "_longe") and cam.global_position.distance_squared_to(pos) > 60.0 * 60.0:
		name = name + "_longe"
	p.stream = _escolher(name)
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-0.07, 0.07)
	p.play()

## Roda numa thread: monta tudo em dicionários locais e entrega na thread principal.
func _sintetizar_tudo() -> void:
	var st := {}
	var va := {}
	# tiros: 3 variantes de perto + 2 de longe (abafadas, com eco; supersônico = estalo antes)
	var base_semente := {"pistol": 10, "smg": 20, "rifle": 30, "shotgun": 40, "sniper": 50}
	for k: String in base_semente:
		var lista := []
		var longe := []
		for v in 3:
			var am := _tiro_amostras(TIRO[k], base_semente[k] + v + 1)
			lista.append(_make(am, RATE_TIRO))
			if v < 2:
				longe.append(_make(SfxRealista.tiro_longe(am, RATE_TIRO, k == "rifle" or k == "sniper", 900 + base_semente[k] + v)))
		va[k] = lista
		va[k + "_longe"] = longe
	for k in va:
		st[k] = va[k][0]
	# passos por superfície (3 variantes cada), pouso, cápsula, ferrolho
	for sup: String in SfxRealista.SUPERFICIES:
		var vs := []
		var fs := []
		for v in 4:
			vs.append(_make(SfxRealista.passo(sup, 300 + v * 17 + sup.hash() % 97, 0.15)))
			fs.append(_make(SfxRealista.passo(sup, 700 + v * 23 + sup.hash() % 89, 1.0)))
		va["passo_" + sup] = vs
		st["passo_" + sup] = vs[0]
		va["passo_" + sup + "_forte"] = fs
		st["passo_" + sup + "_forte"] = fs[0]
	va["capsula"] = [_make(SfxRealista.capsula(61)), _make(SfxRealista.capsula(62)), _make(SfxRealista.capsula(63))]
	st["capsula"] = va["capsula"][0]
	st["ferrolho"] = _make(SfxRealista.ferrolho(71))
	st["land_forte"] = _make(SfxRealista.pouso(true, 82))
	va["splash"] = [_make(SfxRealista.splash(0.15, false, 501)), _make(SfxRealista.splash(0.2, false, 502)), _make(SfxRealista.splash(0.25, false, 503))]
	va["splash_grande"] = [_make(SfxRealista.splash(0.8, false, 511)), _make(SfxRealista.splash(1.0, false, 512))]
	va["lama_splash"] = [_make(SfxRealista.splash(0.3, true, 521)), _make(SfxRealista.splash(0.45, true, 522))]
	va["nado"] = [_make(SfxRealista.bracada(false, 531)), _make(SfxRealista.bracada(false, 532)), _make(SfxRealista.bracada(false, 533))]
	va["mergulho_braco"] = [_make(SfxRealista.bracada(true, 541)), _make(SfxRealista.bracada(true, 542))]
	va["bolhas"] = [_make(SfxRealista.bolhas(0.9, 9, 551)), _make(SfxRealista.bolhas(1.2, 14, 552))]
	for k: String in ["splash", "splash_grande", "lama_splash", "nado", "mergulho_braco", "bolhas"]:
		st[k] = va[k][0]
	st["mergulho"] = _make(SfxRealista.bolhas(0.7, 16, 561))
	st["agua_sai"] = _make(SfxRealista.splash(0.05, false, 571))
	st["respira"] = _make(SfxRealista.respira(581))
	st["folego_baixo"] = _tone(140.0, 0.16, 0.7, 95.0)
	st["agua_fundo"] = _laco(SfxRealista.fundo_agua(), int(RATE * 0.4))
	st["motor_afoga"] = _make(SfxRealista.motor_afoga())
	st["golpe_madeira"] = _golpe(170.0, 900.0, 0.18, 0.0)
	st["golpe_pedra"] = _golpe(230.0, 2600.0, 0.12, 0.0)
	st["golpe_metal"] = _golpe(150.0, 1800.0, 0.35, 1.0)
	st["quebra_madeira"] = _quebra(0.9, 700.0, 0.0)
	st["quebra_pedra"] = _quebra(0.7, 1400.0, 0.0)
	st["quebra_metal"] = _quebra(1.0, 1100.0, 1.0)
	st["bau_brilho"] = _arpejo([1320.0, 1760.0, 2217.0, 2640.0], 0.07, 0.2)
	st["bau_abrir"] = _arpejo([523.0, 659.0, 784.0, 1047.0, 1319.0], 0.06, 0.35)
	st["eliminado"] = _arpejo([392.0, 330.0, 262.0, 196.0], 0.16, 0.35)
	st["vai"] = _tone(660.0, 0.35, 0.4, 1320.0)
	st["melee"] = _swoosh()
	st["hit"] = _acerto()
	st["headshot"] = _capa()
	st["shield_break"] = _vidro()
	va["vidro_quebra"] = [_vidraca(41), _vidraca(42), _vidraca(43)]
	st["vidro_quebra"] = va["vidro_quebra"][0]
	st["reload"] = _recarga()
	st["pickup"] = _coleta()
	st["jump"] = _pulo()
	va["agarrar"] = [_agarrar(91), _agarrar(92), _agarrar(93)]
	st["agarrar"] = va["agarrar"][0]
	va["escalar"] = [_escalar(95), _escalar(96)]
	st["escalar"] = va["escalar"][0]
	st["land"] = _make(SfxRealista.pouso(false, 81))
	st["zone"] = _make(SfxRealista.sirene())
	st["abate"] = _make(SfxRealista.abate(false))
	st["abate_cabeca"] = _make(SfxRealista.abate(true))
	for i in 3:
		st["conquista_%d" % (i + 1)] = _make(SfxRealista.conquista(i + 1))
	st["kill"] = _arpejo([784.0, 988.0, 1175.0, 1568.0], 0.05, 0.4)
	st["heal"] = _cura()
	st["vento"] = _vento_laco()
	st["planador_vento"] = _asa_laco()
	st["planador_abrir"] = _trava_asa(true)
	st["planador_fechar"] = _trava_asa(false)
	st["drone"] = _drone_laco()
	st["motor"] = _motor_laco()
	st["drone_sai"] = _drone_sai()
	st["nave_motor"] = _nave_motor()
	st["explosao"] = _explosao()
	st["construir_madeira"] = _construir(0)
	st["construir_pedra"] = _construir(1)
	st["construir_metal"] = _construir(2)
	st["granada_pino"] = _granada_pino()
	st["granada_quique"] = _granada_quique()
	st["alma"] = _alma()
	st["espalhar"] = _espalhar()
	st["escudo_ligar"] = _escudo_varredura(true)
	st["escudo_desligar"] = _escudo_varredura(false)
	st["escudo_impacto"] = _escudo_impacto()
	st["escudo_quebrar"] = _escudo_quebrar()
	st["drone_ligar"] = _drone_ligar()
	st["drone_quebrar"] = _drone_quebrar()
	call_deferred("_entregar", st, va)

func _entregar(st: Dictionary, va: Dictionary) -> void:
	_streams.merge(st, true)
	_variantes = va

## Som pronto (ou null se ainda está sendo gerado). Usado por quem toca em laço.
func stream(name: String) -> AudioStream:
	return _streams.get(name)

func _escolher(name: String) -> AudioStream:
	if _variantes.has(name):
		var lista: Array = _variantes[name]
		# variante aleatória, nunca a mesma duas vezes seguidas
		var i: int = (int(_vez.get(name, 0)) + 1 + (randi() % (lista.size() - 1) if lista.size() > 1 else 0)) % lista.size()
		_vez[name] = i
		return lista[i]
	return _streams[name]

func _make(samples: PackedFloat32Array, rate := RATE) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

## Tiro: ruído filtrado com envelope exponencial + "estalo" grave.
func _shot(length: float, body: float, cutoff: float) -> AudioStreamWAV:
	var n := int(RATE * length)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var a := clampf(cutoff / RATE * 6.28, 0.01, 0.99)
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * a
		var env := exp(-t * (9.0 / length))
		var thump := sin(t * 6.28 * (90.0 - t * 120.0)) * exp(-t * 30.0) * body
		s[i] = (lp * 1.6 + thump) * env
	return _make(s)

func _tone(freq: float, length: float, vol: float, freq_end := -1.0) -> AudioStreamWAV:
	var n := int(RATE * length)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	var f2 := freq if freq_end < 0.0 else freq_end
	for i in n:
		var k := float(i) / n
		ph += lerpf(freq, f2, k) / RATE
		s[i] = sin(ph * TAU) * vol * (1.0 - k) * minf(1.0, k * 40.0)
	return _make(s)

func _clicks() -> AudioStreamWAV:
	var n := int(RATE * 0.45)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var c1 := exp(-maxf(t - 0.02, 0.0) * 80.0) if t > 0.02 else 0.0
		var c2 := exp(-maxf(t - 0.3, 0.0) * 80.0) if t > 0.3 else 0.0
		s[i] = randf_range(-1, 1) * (c1 + c2) * 0.4
	return _make(s)

func _swoosh() -> AudioStreamWAV:
	var n := int(RATE * 0.2)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var k := float(i) / n
		lp += (randf_range(-1, 1) - lp) * (0.05 + k * 0.3)
		s[i] = lp * sin(k * PI) * 0.8
	return _make(s)

func _thud() -> AudioStreamWAV:
	var n := int(RATE * 0.15)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(t * TAU * 70.0) * exp(-t * 35.0) * 0.6
	return _make(s)

# ---------------------------------------------------------------- síntese de tiro
## Filtro passa-faixa (biquad RBJ) aplicado num sinal.
static func _passa_faixa(x: PackedFloat32Array, f: float, q: float, rate: int) -> PackedFloat32Array:
	var w0 := TAU * f / rate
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

## Tiro em camadas: estalo do disparo (transiente largo), grave do "boom" com queda de
## frequência, estalo médio filtrado, ação mecânica e cauda abafada com dois ecos.
func _tiro(p: Array, semente: int) -> AudioStreamWAV:
	return _make(_tiro_amostras(p, semente), RATE_TIRO)

func _tiro_amostras(p: Array, semente: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var rate := RATE_TIRO
	var n := int(rate * float(p[8]))
	var ruido := PackedFloat32Array()
	ruido.resize(n)
	for i in n:
		ruido[i] = rng.randf_range(-1.0, 1.0)
	var estalo := _passa_faixa(ruido, float(p[3]) * rng.randf_range(0.92, 1.08), 0.9, rate)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	var lp := 0.0
	var lp2 := 0.0
	var corte := clampf(float(p[6]) / rate * TAU, 0.01, 0.9)
	var f0: float = p[0] * rng.randf_range(0.95, 1.05)
	var f1: float = p[1]
	var dg: float = p[2]
	var de: float = p[4]
	var cauda: float = p[5]
	var acao := rng.randf_range(0.045, 0.07)
	for i in n:
		var t := float(i) / rate
		# 1) transiente: pico de pressão + ruído largo muito curto
		var tr := ruido[i] * exp(-t * 900.0) * 1.2 + (1.0 - t * 2500.0 if t < 0.0004 else 0.0) * 1.5
		# 2) boom grave com queda de frequência
		var f := f1 + (f0 - f1) * exp(-t / (dg * 0.5))
		fase += f / rate
		var boom := sin(fase * TAU) * exp(-t / dg) * 1.3
		# 3) estalo médio
		var mid := estalo[i] * exp(-t / de) * 2.2
		# 4) cauda: ruído grave abafado (ambiente) que demora a sumir
		lp += (ruido[i] - lp) * corte
		lp2 += (lp - lp2) * corte
		var amb := lp2 * 3.0 * exp(-t / (cauda * 0.35)) * minf(t * 60.0, 1.0)
		# 5) ação mecânica (ferrolho) bem baixinha
		# ação mecânica (ferrolho/ferragem): estalo metálico com ressonância curta
		var mec := 0.0
		if t > acao:
			var ta := t - acao
			mec = ruido[i] * 0.3 * exp(-ta * 420.0) + sin(TAU * 2750.0 * ta) * 0.09 * exp(-ta * 90.0)
		s[i] = tr + boom + mid + amb + mec
	# ecos do ambiente (paredes/morros distantes)
	for eco in [[0.085, 0.28], [0.19, 0.16], [0.33, 0.08]]:
		var d := int(float(eco[0]) * rate * rng.randf_range(0.9, 1.15))
		var g: float = eco[1]
		var lpe := 0.0
		for i in range(n - 1, d - 1, -1):
			lpe = s[i - d]
			s[i] += lpe * g * 0.6
	# saturação suave (dá corpo e "soco") e normalização
	var dr: float = p[7]
	var pico := 0.0
	for i in n:
		s[i] = tanh(s[i] * dr * 0.5) / tanh(dr * 0.5)
		pico = maxf(pico, absf(s[i]))
	var k := 0.95 / maxf(pico, 0.001)
	for i in n:
		var t := float(i) / n
		s[i] *= k * (1.0 if t < 0.85 else (1.0 - t) / 0.15)
	return s

## Golpe de picareta: pancada grave + ruído do material; metal ganha harmônicos que ressoam.
func _golpe(grave: float, brilho: float, dur: float, metal: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var ruido := PackedFloat32Array()
	ruido.resize(n)
	for i in n:
		ruido[i] = randf_range(-1.0, 1.0)
	var bp := _passa_faixa(ruido, brilho, 1.4, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(t * TAU * grave * (1.0 - t * 1.5)) * exp(-t * 28.0) * 0.9 + bp[i] * exp(-t * 45.0) * 1.6
		if metal > 0.0:
			for h in [[523.0, 1.0], [1307.0, 0.6], [2093.0, 0.35], [3150.0, 0.2]]:
				v += sin(t * TAU * float(h[0])) * float(h[1]) * exp(-t * 9.0) * 0.3 * metal
		s[i] = tanh(v * 1.5) * 0.8 * minf(1.0, (1.0 - float(i) / n) * 8.0)
	return _make(s)

## Quebra: estrondo grave + chiado de pedaços caindo (metal com rangido).
func _quebra(dur: float, corte: float, metal: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var a := clampf(corte / RATE * TAU, 0.01, 0.9)
	for i in n:
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * a
		var pedacos := lp * 2.4 * exp(-t * 3.5) * (0.6 + 0.4 * absf(sin(t * 47.0)))
		var boom := sin(t * TAU * (90.0 - t * 40.0)) * exp(-t * 9.0)
		var v := boom + pedacos
		if metal > 0.0:
			v += sin(t * TAU * (420.0 + sin(t * 9.0) * 60.0)) * exp(-t * 4.0) * 0.25 * metal
		s[i] = tanh(v * 1.4) * 0.85 * minf(1.0, (1.0 - float(i) / n) * 6.0)
	return _make(s)

## Notas curtas em sequência (brilho do baú, abrir baú, eliminado).
func _arpejo(notas: Array, passo: float, vol: float) -> AudioStreamWAV:
	var dur := passo * notas.size() + 0.35
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	for k in notas.size():
		var ini := int(k * passo * RATE)
		var f: float = notas[k]
		for i in range(ini, n):
			var t := float(i - ini) / RATE
			s[i] += (sin(t * TAU * f) + 0.3 * sin(t * TAU * f * 2.0)) * exp(-t * 7.0) * vol * minf(t * 300.0, 1.0)
	for i in n:
		s[i] = clampf(s[i], -0.95, 0.95) * minf(1.0, (1.0 - float(i) / n) * 6.0)
	return _make(s)

# ---------------------------------------------------------------- sons de jogo
## Ruído branco com semente própria (seguro em thread).
static func _ruido(n: int, semente: int) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = semente
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = r.randf_range(-1.0, 1.0)
	return x

## Acerto no corpo: "tapa" abafado (ruído médio curto) + soco grave.
func _acerto() -> AudioStreamWAV:
	var n := int(RATE * 0.12)
	var bp := _passa_faixa(_ruido(n, 7), 700.0, 1.2, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = tanh((bp[i] * 2.5 * exp(-t * 60.0) + sin(t * TAU * (150.0 - t * 500.0)) * exp(-t * 40.0)) * 1.4) * 0.8
	return _make(s)

## Capa: "PING" metálico de capacete (parciais inarmônicas) com estalo na frente.
func _capa() -> AudioStreamWAV:
	var n := int(RATE * 0.35)
	var rz := _ruido(n, 9)
	var s := PackedFloat32Array()
	s.resize(n)
	var parc := [[2140.0, 1.0, 14.0], [3470.0, 0.6, 18.0], [5230.0, 0.35, 24.0], [1310.0, 0.5, 10.0]]
	for i in n:
		var t := float(i) / RATE
		var v := rz[i] * exp(-t * 400.0) * 0.9
		for p in parc:
			v += sin(t * TAU * float(p[0])) * float(p[1]) * exp(-t * float(p[2])) * 0.35
		s[i] = tanh(v * 1.3) * 0.85
	return _make(s)

## Escudo quebrando: estilhaços de vidro (estalos agudos aleatórios) + varredura descendo.
func _vidro() -> AudioStreamWAV:
	var n := int(RATE * 0.55)
	var r := RandomNumberGenerator.new()
	r.seed = 13
	var s := PackedFloat32Array()
	s.resize(n)
	var hp := _passa_faixa(_ruido(n, 14), 5200.0, 0.8, RATE)
	for i in n:
		var t := float(i) / RATE
		s[i] = hp[i] * exp(-t * 7.0) * 0.9 + sin(t * TAU * (1400.0 - t * 1800.0)) * exp(-t * 9.0) * 0.25
	for k in 26:
		var ini := int(r.randf_range(0.0, 0.35) * RATE)
		var f := r.randf_range(2800.0, 7500.0)
		var a := r.randf_range(0.2, 0.5) * (1.0 - float(ini) / n)
		for i in range(ini, mini(ini + int(RATE * 0.05), n)):
			var t := float(i - ini) / RATE
			s[i] += sin(t * TAU * f) * a * exp(-t * 90.0)
	for i in n:
		s[i] = tanh(s[i] * 1.2) * 0.9
	return _make(s)

## Vidraça de janela estourando: estalo seco da placa trincando (transiente largo + baque grave
## do caixilho), chiado agudo do vidro se partindo e uma chuva de cacos que caem e quicam no
## chão (cada caco: 2–3 "tins" ressonantes cada vez mais fracos, com tom próprio).
func _vidraca(semente: int) -> AudioStreamWAV:
	var dur := 1.15
	var n := int(RATE * dur)
	var r := RandomNumberGenerator.new()
	r.seed = semente
	var s := PackedFloat32Array()
	s.resize(n)
	var rz := _ruido(n, semente + 5)
	var agudo := _passa_faixa(rz, 6500.0, 0.7, RATE)
	var medio := _passa_faixa(rz, 2400.0, 1.2, RATE)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rz[i] - lp) * 0.05
		var v := 0.0
		# estalo: clique largo nos primeiros ms + baque grave
		v += rz[i] * exp(-t * 260.0) * 1.1
		v += sin(TAU * 95.0 * t) * exp(-t * 28.0) * 0.45 + lp * exp(-t * 30.0) * 0.6
		# partir: chiado agudo que some rápido, com o médio por baixo
		v += agudo[i] * exp(-t * 11.0) * 0.55 + medio[i] * exp(-t * 16.0) * 0.35
		s[i] = v
	# cacos: primeira leva junto do estalo, o resto chega ao chão e quica
	for k in 44:
		var queda := r.randf_range(0.0, 0.08) if k < 14 else r.randf_range(0.18, 0.75)
		var f := r.randf_range(2600.0, 9800.0)
		var f2 := f * r.randf_range(1.37, 1.63)   # segundo modo do caco (inarmônico)
		var a := r.randf_range(0.12, 0.38) * (1.0 if k < 14 else 0.8)
		var quiques := 1 + r.randi() % 3
		var tq := queda
		for q in quiques:
			var ini := int(tq * RATE)
			var amort := r.randf_range(70.0, 120.0)
			for i in range(ini, mini(ini + int(RATE * 0.06), n)):
				var t := float(i - ini) / RATE
				s[i] += (sin(TAU * f * t) + sin(TAU * f2 * t) * 0.45) * a * exp(-t * amort)
			tq += r.randf_range(0.05, 0.12) * (0.7 + q * 0.2)
			a *= 0.45
	for i in n:
		var t := float(i) / RATE
		s[i] = tanh(s[i] * 1.15) * 0.92 * clampf((dur - t) / 0.08, 0.0, 1.0)
	return _make(s)

## Recarga: trava solta o carregador, ele desliza, entra com "tunc" e o ferrolho é puxado.
func _recarga() -> AudioStreamWAV:
	var n := int(RATE * 0.85)
	var rz := _ruido(n, 21)
	var bp := _passa_faixa(rz, 2600.0, 2.0, RATE)
	var lp := 0.0
	var s := PackedFloat32Array()
	s.resize(n)
	var cliques := [[0.02, 0.5, 3200.0], [0.36, 0.9, 1500.0], [0.6, 0.7, 2500.0], [0.7, 0.8, 1900.0]]
	for i in n:
		var t := float(i) / RATE
		lp += (rz[i] - lp) * 0.08
		var v := 0.0
		if t > 0.05 and t < 0.3:
			v += lp * 0.5 * sin((t - 0.05) / 0.25 * PI)                    # deslizar
		for c in cliques:
			var dt := t - float(c[0])
			if dt >= 0.0 and dt < 0.08:
				v += bp[i] * float(c[1]) * exp(-dt * 120.0)
				v += sin(dt * TAU * float(c[2])) * float(c[1]) * 0.35 * exp(-dt * 70.0)   # ressoar metálico
		if t > 0.36 and t < 0.45:
			v += sin((t - 0.36) * TAU * 110.0) * exp(-(t - 0.36) * 45.0) * 0.6       # "tunc"
		s[i] = tanh(v * 1.5) * 0.7
	return _make(s)

## Coleta: roupa farfalhando + clique + plim de dois tons.
func _coleta() -> AudioStreamWAV:
	var n := int(RATE * 0.3)
	var rz := _ruido(n, 31)
	var lp := 0.0
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		lp += (rz[i] - lp) * 0.25
		var f := 1046.0 if t < 0.07 else 1568.0
		var tt := t if t < 0.07 else t - 0.07
		s[i] = lp * 0.4 * exp(-t * 20.0) + sin(tt * TAU * f) * 0.3 * exp(-tt * 14.0) * minf(tt * 400.0, 1.0)
	return _make(s)

## Pulo: sopro curto de roupa subindo.
func _pulo() -> AudioStreamWAV:
	var n := int(RATE * 0.16)
	var rz := _ruido(n, 41)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var k := float(i) / n
		lp += (rz[i] - lp) * (0.04 + k * 0.2)
		s[i] = lp * sin(k * PI) * 0.9
	return _make(s)

## Mãos agarrando a borda: duas palmadas secas quase juntas (a segunda mão chega ~45 ms
## depois), cada uma com o estalo da pele no concreto, o baque abafado do corpo travando e
## o roçar do tecido da manga.
func _agarrar(semente: int) -> AudioStreamWAV:
	var n := int(RATE * 0.3)
	var rz := _ruido(n, semente)
	var estalo := _passa_faixa(rz, 2300.0 + float(semente % 5) * 140.0, 1.4, RATE)
	var pano := _passa_faixa(_ruido(n, semente + 7), 3600.0, 0.6, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var atraso := 0.038 + float(semente % 3) * 0.006
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in 2:
			var tk := t - atraso * k
			if tk >= 0.0:
				var g := 1.0 if k == 0 else 0.8
				v += estalo[i] * exp(-tk * 90.0) * 1.6 * g
				v += sin(tk * TAU * (140.0 - tk * 200.0)) * exp(-tk * 40.0) * 0.55 * g
		v += pano[i] * 0.25 * smoothstep(0.0, 0.03, t) * exp(-t * 14.0)
		s[i] = tanh(v * 1.2) * 0.75
	return _make(s)

## Puxar o corpo para cima: a bota raspando na parede (ruído que sobe de tom), um empurrão
## grave do tênis no reboco e o tecido roçando na quina enquanto passa por cima.
func _escalar(semente: int) -> AudioStreamWAV:
	var n := int(RATE * 0.55)
	var rz := _ruido(n, semente)
	var rz2 := _ruido(n, semente + 11)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var hp := 0.0
	var ant := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / 0.55
		# raspada: passa-baixa que abre de ~500 Hz para ~2,5 kHz com aspereza granulada
		var a := 0.06 + k * 0.32
		lp += (rz[i] - lp) * a
		var grao := 0.6 + 0.4 * sin(t * TAU * (38.0 + k * 25.0))
		var rasp := lp * grao * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.22, 0.34, t)) * 1.1
		# empurrão da sola: baque grave curto em 0,05 s
		var tb := t - 0.05
		var baque := sin(tb * TAU * (95.0 - tb * 90.0)) * exp(-tb * 30.0) * 0.6 if tb >= 0.0 else 0.0
		# tecido na quina (passa-alta suave) no final
		hp = 0.92 * (hp + rz2[i] - ant)
		ant = rz2[i]
		var pano := hp * 0.22 * smoothstep(0.28, 0.36, t) * (1.0 - smoothstep(0.42, 0.55, t))
		s[i] = tanh((rasp + baque + pano) * 1.3) * 0.7
	return _make(s)

## Pouso: baque grave das botas + cascalho.
func _pouso() -> AudioStreamWAV:
	var n := int(RATE * 0.22)
	var rz := _ruido(n, 51)
	var bp := _passa_faixa(rz, 1800.0, 1.0, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = tanh((sin(t * TAU * (75.0 - t * 80.0)) * exp(-t * 28.0) + bp[i] * 1.2 * exp(-t * 35.0)) * 1.3) * 0.7
	return _make(s)

## Aviso da tempestade: sirene de dois tons com eco.
func _sirene() -> AudioStreamWAV:
	var n := int(RATE * 1.1)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 560.0 if fmod(t, 0.36) < 0.18 else 740.0
		ph += f / RATE
		var env := minf(t * 20.0, 1.0) * (1.0 - t / 1.1)
		s[i] = (sin(ph * TAU) + 0.35 * sin(ph * TAU * 2.0) + 0.15 * sin(ph * TAU * 3.0)) * 0.3 * env
	for i in range(n - 1, int(RATE * 0.12) - 1, -1):
		s[i] += s[i - int(RATE * 0.12)] * 0.3
	return _make(s)

## Cura: tira de bandagem rasgando + tom suave subindo.
func _cura() -> AudioStreamWAV:
	var n := int(RATE * 0.5)
	var rz := _ruido(n, 61)
	var bp := _passa_faixa(rz, 3000.0, 1.5, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var rasgo := bp[i] * (0.5 + 0.5 * sin(t * 160.0)) * (exp(-t * 6.0) if t < 0.25 else 0.0) * 0.8
		s[i] = rasgo + sin(t * TAU * (520.0 + t * 500.0)) * 0.18 * minf(t * 10.0, 1.0) * (1.0 - t / 0.5)
	return _make(s)

## Laço que fecha sem emenda: o fim é misturado com o começo.
func _laco(s: PackedFloat32Array, cruz: int) -> AudioStreamWAV:
	var n := s.size() - cruz
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = s[i]
	for i in cruz:
		var k := float(i) / cruz
		out[i] = s[i] * k + s[n + i] * (1.0 - k)
	var w := _make(out)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	# folga de 64 samples: com pitch acima de 1 o mixer lê à frente do fim do laço
	w.loop_end = n - 64
	return w

## Vento da queda livre: rajadas graves e um assobio que oscila.
func _vento_laco() -> AudioStreamWAV:
	var n := int(RATE * 3.0)
	var rz := _ruido(n, 71)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var assobio := _passa_faixa(rz, 900.0, 6.0, RATE)
	for i in n:
		var t := float(i) / RATE
		var raj := 0.7 + 0.3 * sin(t * TAU / 3.0 * 2.0) * sin(t * 2.7 + 1.0)
		lp += (rz[i] - lp) * 0.06
		lp2 += (lp - lp2) * 0.15
		s[i] = (lp2 * 2.2 * raj + assobio[i] * 0.5 * (0.5 + 0.5 * sin(t * TAU / 1.5))) * 0.55
	return _laco(s, int(RATE * 0.3))

## Fluxo de ar nas nervuras e rajadas irregulares na borda do tecido.
func _asa_laco() -> AudioStreamWAV:
	var n := int(RATE * 2.6)
	var ruido := _ruido(n, 81)
	var sopro := _passa_faixa(ruido, 460.0, 1.2, RATE)
	var pano := _passa_faixa(ruido, 1760.0, 1.8, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var rajada := 0.65 + 0.24 * sin(5.2 * t) + 0.1 * sin(11.0 * t)
		var vibra := pow(0.5 + 0.5 * sin(56.0 * t + 2.7 * sin(7.6 * t)), 4.0)
		s[i] = rajada * (sopro[i] * 1.1 + pano[i] * (0.16 + 0.6 * vibra))
	return _laco(s, int(RATE * 0.25))

## Ao abrir, o pano estala sob tensão e a dobradiça trava. Ao recolher,
## primeiro destrava, depois o tecido se dobra em dois golpes mais graves.
func _trava_asa(abrir: bool) -> AudioStreamWAV:
	var dur := 0.52 if abrir else 0.34
	var n := int(RATE * dur)
	var ruido := _ruido(n, 117 if abrir else 118)
	var pano := _passa_faixa(ruido, 1550.0 if abrir else 850.0, 1.3, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var u := t - (0.23 if abrir else 0.09)
		var tecido := pano[i] * sin(PI * t / dur) * (0.45 + 0.23 * sin(t * 103.0))
		if u >= 0.0:
			tecido += (pano[i] * 1.8 + 0.48 * sin(TAU * u * (148.0 - 220.0 * u))) * exp(-u * 24.0)
		var v := t - (0.345 if abrir else 0.012)
		var metal := 0.0
		if v >= 0.0:
			var fase := TAU * v * (1.0 if abrir else 0.78)
			metal = ruido[i] * exp(-v * 270.0) + (sin(fase * 1830.0) + 0.55 * sin(fase * 3100.0)) * 0.54 * exp(-v * 63.0)
		if not abrir and t > 0.19:
			tecido += pano[i] * exp(-(t - 0.19) * 28.0)
		s[i] = tanh(tecido + metal) * 0.9
	return _make(s)

# ---------------------------------------------------------------- granada
## Explosão: estalo seco inicial, golpe grave com o tom caindo (60 → 28 Hz), rugido de
## ruído filtrado que abre e fecha, estilhaços chiando e um eco abafado no fim. ~2,3 s.
func _explosao() -> AudioStreamWAV:
	var n := int(RATE * 2.3)
	var rz := _ruido(n, 111)
	var rugido := _passa_faixa(rz, 180.0, 0.6, RATE)
	var meio := _passa_faixa(rz, 900.0, 0.8, RATE)
	var chiado := _passa_faixa(_ruido(n, 112), 4200.0, 1.2, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 28.0 + 32.0 * exp(-t * 5.0)
		fase += f / RATE
		var grave := sin(fase * TAU) * exp(-t * 3.2) * 1.1
		var estalo := rz[i] * exp(-t * 90.0) * 1.4
		var corpo := rugido[i] * 3.0 * exp(-t * 2.4) + meio[i] * 1.2 * exp(-t * 6.0)
		var cacos := chiado[i] * 0.35 * exp(-t * 4.0) * (0.6 + 0.4 * sin(t * 47.0))
		lp += (rz[i] - lp) * 0.02
		var eco := lp * 2.2 * exp(-pow(t - 0.55, 2.0) * 14.0) * 0.5
		s[i] = tanh((grave + estalo + corpo + cacos + eco) * 1.6) * 0.95
	return _make(s)

## Pino: clique metálico + argola tilintando (dois parciais agudos inarmônicos).
func _granada_pino() -> AudioStreamWAV:
	var n := int(RATE * 0.35)
	var rz := _ruido(n, 113)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var clique := rz[i] * exp(-t * 400.0) * 0.8
		var t2 := maxf(t - 0.06, 0.0)
		var tim := (sin(t2 * TAU * 3150.0) * 0.5 + sin(t2 * TAU * 4870.0) * 0.3) * exp(-t2 * 22.0) * (1.0 if t > 0.06 else 0.0)
		s[i] = (clique + tim * 0.45) * 0.8
	return _make(s)

## Quique: batida curta de metal oco no chão.
func _granada_quique() -> AudioStreamWAV:
	var n := int(RATE * 0.18)
	var rz := _ruido(n, 114)
	var bp := _passa_faixa(rz, 1300.0, 3.0, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = (bp[i] * 1.5 + sin(t * TAU * 420.0) * 0.4) * exp(-t * 40.0) * 0.7
	return _make(s)

## Peça construída: "tum" de encaixe + timbre do material (tábua oca, pedra seca, chapa
## metálica com ressonância) e um "vup" curto de subida.
func _construir(m: int) -> AudioStreamWAV:
	var n := int(RATE * 0.42)
	var rz := _ruido(n, 120 + m)
	var corpo := _passa_faixa(rz, float([520.0, 900.0, 1500.0][m]), float([2.5, 1.4, 6.0][m]), RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	for i in n:
		var t := float(i) / RATE
		fase += (180.0 + 260.0 * minf(t / 0.08, 1.0)) / RATE
		var vup := sin(fase * TAU) * 0.18 * exp(-t * 18.0)
		var tum: float = sin(t * TAU * float([140.0, 110.0, 170.0][m])) * exp(-t * 22.0) * 0.7
		var tim: float = corpo[i] * float([1.6, 1.3, 2.2][m]) * exp(-t * float([26.0, 34.0, 9.0][m]))
		var anel: float = (sin(t * TAU * 2300.0) + sin(t * TAU * 3410.0) * 0.6) * 0.06 * exp(-t * 7.0) if m == 2 else 0.0
		s[i] = tanh((vup + tum + tim + anel) * 1.4) * 0.75
	return _make(s)

# ---------------------------------------------------------------- aeronave
## Ronco da aeronave: grave de combustão pulsando, rugido de jato (ruído em faixa média),
## assobio das duas turbinas levemente desafinadas (batimento) e estalos de queima. Laço de 3 s.
func _nave_motor() -> AudioStreamWAV:
	var n := int(RATE * 3.0)
	var rz := _ruido(n, 101)
	var grave := _passa_faixa(rz, 85.0, 0.9, RATE)
	var rugido := _passa_faixa(rz, 520.0, 0.7, RATE)
	var chiado := _passa_faixa(_ruido(n, 102), 3200.0, 1.4, RATE)
	var estalo := _passa_faixa(_ruido(n, 103), 1400.0, 2.5, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var f1 := 0.0
	var f2 := 0.0
	var env_estalo := 0.0
	var semente := 7
	for i in n:
		var t := float(i) / RATE
		# turbinas: 1840 Hz e 1853 Hz (batimento de ~13 Hz) com leve vibrato
		f1 += (1840.0 + 6.0 * sin(t * TAU * 0.7)) / RATE
		f2 += (1853.0 + 5.0 * sin(t * TAU * 0.53 + 1.0)) / RATE
		var assobio := (sin(f1 * TAU) + sin(f2 * TAU)) * 0.035 + sin(f1 * TAU * 0.5) * 0.02
		# pulsação da combustão no grave
		var pulso := 0.75 + 0.25 * sin(t * TAU * 9.0) * sin(t * TAU * 1.0 / 3.0 * 2.0 + 0.4)
		# estalos esparsos de queima
		semente = (semente * 1103515245 + 12345) & 0x7fffffff
		if semente % 2600 == 0:
			env_estalo = 1.0
		env_estalo *= 0.9975
		var v := grave[i] * 2.6 * pulso + rugido[i] * 0.9 + chiado[i] * 0.12 + assobio + estalo[i] * env_estalo * 0.8
		s[i] = tanh(v * 1.3) * 0.6
	return _laco(s, int(RATE * 0.3))

# ---------------------------------------------------------------- drone coletor
## Zumbido do drone: 4 hélices levemente desafinadas (batimento), com o "picotado" das pás
## e um chiado de ar filtrado. Laço de 2 s.
func _drone_laco() -> AudioStreamWAV:
	var n := int(RATE * 2.0)
	var rz := _ruido(n, 91)
	var ar := _passa_faixa(rz, 2400.0, 0.8, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var fs := [186.0, 191.0, 197.0, 183.5]
	var fase := [0.0, 0.0, 0.0, 0.0]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in 4:
			fase[k] += float(fs[k]) / RATE
			var ph: float = fmod(fase[k], 1.0)
			# dente de serra suavizado (motor) + pás picotando o ar (2 pás por volta)
			var serra := ph * 2.0 - 1.0
			var pa := 0.55 + 0.45 * absf(sin(ph * PI * 2.0))
			v += (serra * 0.18 + sin(ph * TAU * 2.0) * 0.12) * pa
		var corpo := tanh(v * 1.4) * 0.45
		s[i] = corpo + ar[i] * 0.16 * (0.8 + 0.2 * sin(t * TAU * 6.0))
	return _laco(s, int(RATE * 0.25))

## Motor do buggy em marcha lenta (o veículo sobe o pitch com a rotação): explosões dos
## cilindros (pulsos graves com ressonância do escapamento, cada uma um pouco diferente)
## + chiado do escape. 1 s com número inteiro de ciclos -> laço sem emenda.
func _motor_laco() -> AudioStreamWAV:
	var cruz := int(RATE * 2.0 / 48.0)
	var n := int(RATE) + cruz
	var rz := _ruido(n, 93)
	var esc := _passa_faixa(rz, 380.0, 1.1, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var f0 := 48.0                      # explosões por segundo
	var amp := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 931
	for k in int(f0):
		amp.append(rng.randf_range(0.75, 1.0))
	for i in n:
		var t := float(i) / RATE
		var ciclo := t * f0
		var k := int(ciclo) % int(f0)
		var dt := (ciclo - floorf(ciclo)) / f0
		var a: float = amp[k]
		# explosão: ataque rápido, cai em ~12 ms, soa a 95 Hz e 210 Hz (escapamento)
		var env := (1.0 - exp(-dt * 900.0)) * exp(-dt * 85.0)
		var v := (sin(TAU * 95.0 * dt) * 0.7 + sin(TAU * 210.0 * dt + 0.6) * 0.35) * env * a
		# zumbido mecânico contínuo (harmônicos da rotação)
		v += sin(TAU * f0 * 0.5 * t) * 0.12 + sin(TAU * f0 * t) * 0.08
		s[i] = tanh(v * 1.6) * 0.5 + esc[i] * 0.22 * (0.4 + env)
	return _laco(s, cruz)

## Drone indo embora: rotação subindo (pitch sobe) e sopro de ar se afastando.
func _drone_sai() -> AudioStreamWAV:
	var n := int(RATE * 1.3)
	var rz := _ruido(n, 92)
	var bp := _passa_faixa(rz, 1500.0, 1.2, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 190.0 + 260.0 * t * t
		fase += f / RATE
		var ph := fmod(fase, 1.0)
		var env := minf(t * 12.0, 1.0) * exp(-t * 2.2)
		s[i] = ((ph * 2.0 - 1.0) * 0.25 * (0.6 + 0.4 * absf(sin(ph * TAU))) + bp[i] * 0.4) * env
	return _make(s)

## Alma coletada: brilho etéreo subindo (sinos com parciais inarmônicos) e um "sugar" de ar.
func _alma() -> AudioStreamWAV:
	var n := int(RATE * 1.4)
	var rz := _ruido(n, 93)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var notas := [587.0, 880.0, 1175.0, 1760.0]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in notas.size():
			var t0 := k * 0.07
			if t < t0:
				continue
			var tt := t - t0
			var f: float = notas[k] * (1.0 + tt * 0.06)
			var e := minf(tt * 60.0, 1.0) * exp(-tt * 3.2)
			v += (sin(tt * TAU * f) + 0.35 * sin(tt * TAU * f * 2.76) + 0.15 * sin(tt * TAU * f * 5.4)) * e * 0.14
		# sucção: ruído que cresce e corta seco quando a alma entra
		lp += (rz[i] - lp) * (0.05 + 0.3 * minf(t / 0.35, 1.0))
		var suga := lp * 0.35 * smoothstep(0.0, 0.3, t) * (1.0 if t < 0.36 else exp(-(t - 0.36) * 30.0))
		s[i] = v + suga
	return _make(s)

## Loot espalhando: estouro abafado + itens batendo no chão (metal, plástico) em sequência.
func _espalhar() -> AudioStreamWAV:
	var n := int(RATE * 1.1)
	var rz := _ruido(n, 94)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var batidas := [[0.32, 2300.0, 0.5], [0.4, 3100.0, 0.35], [0.47, 1700.0, 0.45], [0.55, 2700.0, 0.3], [0.66, 1900.0, 0.25], [0.78, 3400.0, 0.18]]
	for i in n:
		var t := float(i) / RATE
		lp += (rz[i] - lp) * 0.12
		var v := lp * 1.1 * exp(-t * 26.0) + sin(t * TAU * (120.0 - t * 200.0)) * 0.35 * exp(-t * 20.0)
		for b in batidas:
			var tt: float = t - float(b[0])
			if tt < 0.0 or tt > 0.2:
				continue
			var f: float = b[1]
			v += (sin(tt * TAU * f) + 0.5 * sin(tt * TAU * f * 1.53) + rz[i] * 0.4) * float(b[2]) * exp(-tt * 45.0)
		s[i] = v * 0.6
	return _make(s)

## Escudo ligando/desligando: zumbido elétrico com varredura de tom (sobe ao ligar, desce
## ao desligar) e um brilho agudo de "campo" por cima.
func _escudo_varredura(liga: bool) -> AudioStreamWAV:
	var dur := 0.42 if liga else 0.3
	var n := int(RATE * dur)
	var rz := _ruido(n, 401 if liga else 402)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	var fase2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / dur
		var f := lerpf(140.0, 520.0, k) if liga else lerpf(480.0, 110.0, k)
		fase += f / RATE
		fase2 += f * 4.03 / RATE
		var env := smoothstep(0.0, 0.04, t) * (1.0 - k) * (1.0 - k * 0.3)
		var zumbido := sin(fase * TAU) * 0.5 + signf(sin(fase * TAU * 0.5)) * 0.12
		var brilho := sin(fase2 * TAU) * 0.18 * (1.0 - k)
		s[i] = (zumbido + brilho + rz[i] * 0.06) * env * 0.7
	return _make(s)

## Tiro batendo no escudo: estalo elétrico curto + "tóin" metálico abafado do campo.
func _escudo_impacto() -> AudioStreamWAV:
	var n := int(RATE * 0.22)
	var rz := _ruido(n, 403)
	var bp := _passa_faixa(rz, 3200.0, 2.0, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var estalo := bp[i] * exp(-t * 60.0) * 1.4
		var campo := (sin(t * TAU * 610.0) * 0.6 + sin(t * TAU * 917.0) * 0.3) * exp(-t * 18.0) * 0.5
		s[i] = (estalo + campo) * 0.75
	return _make(s)

## Escudo quebrando: estilhaço cristalino (várias notas agudas desafinadas) + queda grave.
func _escudo_quebrar() -> AudioStreamWAV:
	var n := int(RATE * 0.9)
	var rz := _ruido(n, 404)
	var hp := _passa_faixa(rz, 5200.0, 1.2, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var notas := [1870.0, 2330.0, 2790.0, 3410.0, 4150.0]
	for i in n:
		var t := float(i) / RATE
		var cristal := 0.0
		for j in notas.size():
			var t0 := j * 0.035
			if t > t0:
				cristal += sin((t - t0) * TAU * notas[j]) * exp(-(t - t0) * 9.0) * 0.16
		var queda := sin(t * TAU * lerpf(220.0, 60.0, minf(t / 0.6, 1.0))) * exp(-t * 4.0) * 0.4
		s[i] = (cristal + hp[i] * exp(-t * 7.0) * 0.6 + queda) * 0.8
	return _make(s)

## Drone armando: motores subindo de rotação (zumbido com batimento das 4 hélices).
func _drone_ligar() -> AudioStreamWAV:
	var n := int(RATE * 1.1)
	var rz := _ruido(n, 405)
	var bp := _passa_faixa(rz, 900.0, 1.5, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(60.0, 230.0, minf(t / 0.45, 1.0))
		fase += f / RATE
		var pa := absf(sin(fase * TAU)) * 0.6 + absf(sin(fase * TAU * 1.013)) * 0.4
		var env := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.75, 1.1, t))
		s[i] = (pa - 0.5 + bp[i] * 0.5) * env * 0.6
	return _make(s)

## Drone destruído: estouro seco + chiado de faíscas + motor morrendo.
func _drone_quebrar() -> AudioStreamWAV:
	var n := int(RATE * 0.8)
	var rz := _ruido(n, 406)
	var bp := _passa_faixa(rz, 2400.0, 1.0, RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var fase := 0.0
	for i in n:
		var t := float(i) / RATE
		fase += lerpf(230.0, 40.0, minf(t / 0.7, 1.0)) / RATE
		var estouro := rz[i] * exp(-t * 30.0)
		var faisca := bp[i] * exp(-t * 5.0) * (0.5 + 0.5 * signf(sin(t * TAU * 23.0)))
		var motor := (absf(sin(fase * TAU)) - 0.5) * exp(-t * 3.0) * 0.5
		s[i] = (estouro * 0.9 + faisca * 0.4 + motor) * 0.8
	return _make(s)
