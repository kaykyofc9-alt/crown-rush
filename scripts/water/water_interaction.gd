class_name WaterInteraction
extends Node
## Tudo o que se vê e se ouve quando algo mexe na água. Só cosmético: lê o estado de
## personagens e veículos e nunca muda regra nenhuma. Longe da câmera nada é criado.

const ALCANCE := [45.0, 70.0, 90.0, 110.0]
const CAM_LONGE_SOM := 60.0
var pool: WaterEffectsPool
var camera: UnderwaterCamera
var audio: WaterAudioController
var _man: WaterManager
var _arena: Node
var _q := 1
var _tempos := {}            # Actor/Veiculo -> [próximo rastro, próxima bolha]
var _cam := Vector3.ZERO
var _ligados := false
var _brejo_t := 0.0

func setup(man: WaterManager, arena: Node, qualidade: int) -> void:
	_man = man
	_arena = arena
	_q = clampi(qualidade, 0, 3)
	process_priority = 20
	var ruido: Texture2D = load("res://maps/yamato/ruido.png")
	pool = WaterEffectsPool.new()
	add_child(pool)
	pool.setup(man, _q, ruido)
	camera = UnderwaterCamera.new()
	add_child(camera)
	var we := arena.find_children("*", "WorldEnvironment", true, false)
	camera.setup(man, arena, (we[0] as WorldEnvironment).environment, ruido)
	audio = WaterAudioController.new()
	add_child(audio)

func _ligar_sinais() -> void:
	_ligados = true
	for a: Actor in _arena.actors:
		a.agua.water_entered.connect(_entrou.bind(a))
		a.agua.water_exited.connect(_saiu.bind(a))
		a.agua.diving_started.connect(_mergulhou.bind(a))
		a.agua.surfaced.connect(_emergiu.bind(a))
	for v: Veiculo in _arena.veiculos:
		v.agua.vehicle_flooded.connect(_inundou.bind(v))
		v.agua.vehicle_submerged.connect(_sumiu.bind(v))

func _perto(p: Vector3) -> bool:
	return p.distance_squared_to(_cam) < ALCANCE[_q] * ALCANCE[_q]

func _cor(c: WaterBody) -> Color:
	if c == null:
		return Color(0.9, 0.97, 1.0)
	return c.perfil.cor_espuma

func _na_superficie(p: Vector3, y: float) -> Vector3:
	return Vector3(p.x, y + _man.onda(p.x, p.z), p.z)

func _som(nome: String, a: Actor, vol: float) -> void:
	if a.is_player:
		Sfx.play(nome, vol)
	elif a.global_position.distance_squared_to(_cam) < CAM_LONGE_SOM * CAM_LONGE_SOM:
		Sfx.play_at(nome, a.global_position, vol + 4.0)

func _entrou(c: WaterBody, v: Vector3, a: Actor) -> void:
	if a.veiculo or not _perto(a.global_position):
		return
	# força pela velocidade de descida e um pouco pela corrida; água rasa respinga menos
	var f := clampf((-v.y - 0.8) / 15.0, 0.0, 1.0) * 0.85 + clampf(Vector2(v.x, v.z).length() / 9.0, 0.0, 1.0) * 0.22
	f *= lerpf(0.55, 1.0, clampf(a.agua.profundidade / 1.2, 0.0, 1.0)) * c.perfil.intensidade_impacto
	f = clampf(f, 0.06, 1.0)
	pool.respingo(_na_superficie(a.global_position, a.agua.superficie), f, 0.35, _cor(c), v)
	if f > 0.4:
		pool.bolhas(a.global_position + Vector3.UP * 0.2, 8, 0.5, _cor(c))
	_som("lama_splash" if c.perfil.som == "lama" else ("splash_grande" if f > 0.45 else "splash"), a, lerpf(-14.0, 0.0, f))
	if a.is_player and f > 0.5:
		_arena.rig.shake = maxf(_arena.rig.shake, f * 0.5)

func _saiu(a: Actor) -> void:
	if a.veiculo or not _perto(a.global_position):
		return
	var subindo := a.drone != null and a.drone.ativo()
	var y := _man.superficie(a.global_position.x, a.global_position.z)
	if subindo and y > -INF:
		pool.respingo(_na_superficie(a.global_position, y), 0.55, 0.4, Color(0.92, 0.98, 1.0), a.velocity * 0.3)
		_som("splash_grande", a, -4.0)
	else:
		_som("agua_sai", a, -10.0)
	# pingos escorrendo do corpo
	for i in 8:
		pool.particula(a.global_position + Vector3(randf_range(-0.3, 0.3), randf_range(0.3, 1.2), randf_range(-0.3, 0.3)),
			Vector3(0, -0.3, 0) + a.velocity * 0.3, 0.05, 0.45, Color(0.9, 0.97, 1.0), 0.1, randf() * 0.5)

func _mergulhou(a: Actor) -> void:
	if a.veiculo or not _perto(a.global_position):
		return
	pool.anel(_na_superficie(a.global_position, a.agua.superficie), 1.6, 1.3, 0.7, _cor(a.agua.corpo))
	pool.bolhas(a.global_position + Vector3.UP * 1.3, 10, 0.4, _cor(a.agua.corpo))
	_som("mergulho", a, -6.0)

func _emergiu(a: Actor) -> void:
	if a.veiculo or a.agua.corpo == null or not _perto(a.global_position):
		return
	pool.respingo(_na_superficie(a.global_position, a.agua.superficie), 0.16, 0.3, _cor(a.agua.corpo))
	_som("splash", a, -10.0)

func _inundou(v: Veiculo) -> void:
	Sfx.play_at("motor_afoga", v.global_position, 3.0)
	if _perto(v.global_position):
		pool.bolhas(v.global_position + Vector3.UP * 0.6, 20, 1.2, _cor(v.agua.corpo), 1.6)
	if v.motorista and v.motorista.is_player:
		Settings.vibrar(120)

func _sumiu(v: Veiculo) -> void:
	if not _perto(v.global_position):
		return
	var p := _na_superficie(v.global_position, v.agua.superficie)
	pool.anel(p, 5.0, 2.6, 0.8, _cor(v.agua.corpo))
	pool.anel(p, 3.4, 4.0, 0.9, _cor(v.agua.corpo), true)
	Sfx.play_at("splash", v.global_position, 0.0)

func _process(delta: float) -> void:
	if not _ligados:
		if _arena.player == null:
			return
		_ligar_sinais()
	var cam := get_viewport().get_camera_3d()
	if cam:
		_cam = cam.global_position
	var luz := camera._luz()
	pool.atualizar(_man.tempo, Color(luz, luz, luz))
	audio.atualizar(delta, _arena.foco, camera.submersa)
	for a: Actor in _arena.actors:
		if a.alive and a.agua.corpo != null and a.visible and a.veiculo == null and _perto(a.global_position):
			_pessoa(delta, a)
	for v: Veiculo in _arena.veiculos:
		if v.agua.corpo != null and _perto(v.global_position):
			_carro(delta, v)
	_pantano(delta)
	if camera.submersa and _q > 0:
		# partículas em suspensão na frente da câmera
		if randf() < delta * 7.0 and cam:
			var p := _cam - cam.global_basis.z * randf_range(1.5, 6.0) + cam.global_basis.x * randf_range(-3, 3) + cam.global_basis.y * randf_range(-1.8, 1.8)
			pool.particula(p, Vector3(0.05, 0.04, 0), randf_range(0.03, 0.07), 4.0, Color(0.8, 0.95, 0.95) * luz, 0.9)

func _t(quem: Object) -> Array:
	if not _tempos.has(quem):
		_tempos[quem] = [0.0, 0.0]
	return _tempos[quem]

func _pessoa(delta: float, a: Actor) -> void:
	var t := _t(a)
	var g := a.agua
	var cor := _cor(g.corpo)
	var hv := Vector2(a.velocity.x, a.velocity.z)
	var vel := hv.length()
	t[0] -= delta
	t[1] -= delta
	if g.cabeca_submersa():
		if t[1] <= 0.0:
			t[1] = randf_range(0.5, 1.1) if g.folego.fracao() > 0.3 else 0.22
			pool.bolhas(a.eye_position() - a.global_basis.z * 0.25, 3, 0.1, cor)
		return
	if t[0] > 0.0:
		return
	var p := _na_superficie(a.global_position, g.superficie)
	if g.nadando:
		# rastro em V que cresce com a velocidade; parado, só um anel leve
		if vel > 0.8:
			t[0] = lerpf(0.42, 0.16, clampf(vel / 5.5, 0.0, 1.0)) * (1.6 if _q == 0 else 1.0)
			var k := clampf(vel / 5.5, 0.0, 1.0)
			var tras := p - Vector3(hv.x, 0, hv.y).normalized() * 0.5
			pool.anel(tras, lerpf(0.7, 1.7, k), lerpf(1.0, 1.7, k), lerpf(0.25, 0.5, k), cor)
			if k > 0.5:
				pool.anel(tras, lerpf(0.4, 0.8, k), 1.3, 0.8 * k, cor, true)
				for i in 3:
					pool.particula(p + Vector3(randf_range(-0.5, 0.5), 0.05, randf_range(-0.5, 0.5)), Vector3(0, randf_range(1.0, 2.2), 0), 0.05, 0.4, cor, 0.1)
		else:
			t[0] = 1.3
			pool.anel(p, 1.1, 1.8, 0.28, cor)
	elif vel > 0.8 and a.is_on_floor():
		# andando na água rasa: um respingo por passada
		t[0] = lerpf(0.42, 0.24, clampf(vel / 6.5, 0.0, 1.0))
		var f := clampf(vel / 6.5, 0.0, 1.0) * lerpf(0.10, 0.2, clampf(g.imersao / 0.6, 0.0, 1.0)) * (1.0 - smoothstep(0.7, 1.2, g.imersao) * 0.6)
		pool.respingo(p, f, 0.2, cor, a.velocity)

func _carro(delta: float, v: Veiculo) -> void:
	var t := _t(v)
	t[0] -= delta
	t[1] -= delta
	var g := v.agua
	var cor := _cor(g.corpo)
	var vel := absf(v.velocidade)
	if g.apagado and g.fundo > 0.5:
		# ar escapando da carroceria (para quando assenta no fundo)
		if t[1] <= 0.0 and v.velocity.length_squared() > 0.02:
			t[1] = 0.16
			pool.bolhas(v.global_transform * Vector3(randf_range(-0.8, 0.8), 0.8, randf_range(-1.5, 1.5)), 4, 0.3, cor, 1.8)
			if not g.submerso(VehicleWaterController.CABINE) or g.fundo < 3.5:
				pool.anel(_na_superficie(v.global_position, g.superficie), 2.4, 1.4, 0.5, cor, randf() < 0.5)
		if not g._submerso and randf() < delta * 1.2:
			Sfx.play_at("bolhas", v.global_position, 2.0)
		return
	if t[0] > 0.0 or vel < 1.0:
		return
	t[0] = lerpf(0.3, 0.09, clampf(vel / 18.0, 0.0, 1.0)) * (1.6 if _q == 0 else 1.0)
	var k := clampf(vel / 16.0, 0.05, 1.0)
	var lado := v.global_basis.x
	var frente := -v.global_basis.z * signf(v.velocidade)
	for s: float in [-1.0, 1.0]:
		var p := _na_superficie(v.global_position + frente * 1.2 + lado * s * 0.9, g.superficie)
		for i in [3, 5, 7, 8][_q]:
			# leque de água aberto para o lado, como o para-choque empurra
			pool.particula(p, lado * s * randf_range(1.5, 6.0) * k + Vector3.UP * randf_range(1.5, 6.5) * k + frente * vel * 0.25,
				randf_range(0.08, 0.2), lerpf(0.4, 1.1, k), cor, 0.1)
	pool.anel(_na_superficie(v.global_position - frente * 1.5, g.superficie), 2.4, 1.6, 0.7 * k + 0.2, cor, true)
	if randf() < 0.3:
		Sfx.play_at("splash_grande" if k > 0.5 else "splash", v.global_position, lerpf(-8.0, 2.0, k))

## Pântano: bolhas de gás subindo devagar perto de quem olha.
func _pantano(delta: float) -> void:
	_brejo_t -= delta
	if _brejo_t > 0.0:
		return
	_brejo_t = 0.45
	for c in _man.corpos:
		if c.perfil.tipo == WaterProfile.Tipo.PANTANO and Vector2(_cam.x, _cam.z).distance_to(c.centro) < c.raio.x + 40.0:
			var a := randf() * TAU
			var d := randf_range(4.0, 26.0)
			var x := _cam.x + cos(a) * d
			var z := _cam.z + sin(a) * d
			var y := _man.superficie(x, z)
			if y > -INF and _man.corpo_em(x, z) == c:
				pool.bolhas(Vector3(x, y - 0.15, z), 3, 0.12, c.perfil.cor_espuma, 0.25)
				pool.anel(Vector3(x, y, z), 0.6, 1.2, 0.6, c.perfil.cor_espuma, false, 0.5)
