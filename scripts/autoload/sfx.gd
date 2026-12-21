extends Node
## Sons gerados por código (nenhum arquivo de áudio externo).
## Cada som é um AudioStreamWAV sintetizado uma vez na inicialização.

const RATE := 22050
var _streams := {}
var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _next_2d := 0
var _next_3d := 0

func _ready() -> void:
	_streams["rifle"] = _shot(0.16, 0.55, 2600.0)
	_streams["smg"] = _shot(0.11, 0.45, 3200.0)
	_streams["shotgun"] = _shot(0.32, 0.9, 1400.0)
	_streams["sniper"] = _shot(0.45, 1.0, 1800.0)
	_streams["pistol"] = _shot(0.13, 0.5, 3000.0)
	_streams["melee"] = _swoosh()
	_streams["hit"] = _tone(1500.0, 0.05, 0.35)
	_streams["headshot"] = _tone(2300.0, 0.11, 0.5, 1800.0)
	_streams["shield_break"] = _tone(700.0, 0.25, 0.5, 300.0)
	_streams["reload"] = _clicks()
	_streams["pickup"] = _tone(900.0, 0.08, 0.35, 1400.0)
	_streams["jump"] = _tone(300.0, 0.09, 0.25, 500.0)
	_streams["land"] = _thud()
	_streams["zone"] = _tone(440.0, 0.6, 0.35, 330.0)
	_streams["ui"] = _tone(1000.0, 0.04, 0.3)
	_streams["kill"] = _tone(660.0, 0.3, 0.45, 990.0)
	_streams["heal"] = _tone(520.0, 0.35, 0.3, 880.0)
	Settings._garantir_barramentos()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Efeitos"
		add_child(p)
		_players_2d.append(p)
	for i in 14:
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = 140.0
		p3.unit_size = 8.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.bus = "Efeitos"
		add_child(p3)
		_players_3d.append(p3)

## Toca um som "na cabeça" do jogador.
func play(name: String, volume_db := 0.0, pitch_var := 0.06) -> void:
	if not _streams.has(name):
		return
	var p := _players_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _players_2d.size()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

## Toca um som posicional (tiros e passos de inimigos).
func play_at(name: String, pos: Vector3, volume_db := 0.0) -> void:
	if not _streams.has(name):
		return
	var p := _players_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _players_3d.size()
	p.stream = _streams[name]
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-0.07, 0.07)
	p.play()

func _make(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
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
