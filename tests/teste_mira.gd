extends Node
## Campo de treino da assistência de mira (só desenvolvimento): plataforma no alto, alvos de
## verdade, o PlayerController de verdade e arrastos injetados no toque.
## Uso: godot --headless --path . --fixed-fps 60 res://tests/teste_mira.tscn -- --sem-espera [--sens=1.0]
var m: MatchController
var pc: PlayerController
var eu: Actor
var alvo: Actor
var outro: Actor
var falhas := 0
var base := Vector3(0, 700, 0)
var parede: StaticBody3D
var dt := 1.0 / 60.0
var t0_capas := 0
var capas := 0
var acertos := 0

func _ok(c: bool, t: String) -> void:
	if not c:
		falhas += 1
	print(("OK  " if c else "FALHA ") + t)

func _caixa(tam: Vector3, onde: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Actor.LAYER_WORLD
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = tam
	c.shape = s
	b.add_child(c)
	add_child(b)
	b.global_position = onde
	return b

func _ready() -> void:
	Settings.force_touch = true
	Settings.sensitivity = 1.0
	Settings.curva_mira = 0
	Settings.assist_toque = 0
	Settings.giroscopio = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sens="):
			Settings.sensitivity = float(a.get_slice("=", 1))
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	pc = m.controller
	await get_tree().physics_frame
	m.set_physics_process(false)
	_caixa(Vector3(300, 1, 300), base + Vector3(0, -0.5, 0))
	parede = _caixa(Vector3(6, 4, 0.5), base + Vector3(100, 2, 0))
	if is_instance_valid(m.ship):
		m.ship.queue_free()
	eu = m.player
	alvo = m.actors[1]
	outro = m.actors[2]
	for a in m.actors:
		if a in [eu, alvo, outro]:
			a.state = Actor.State.GROUND
			a.visible = true
			a.collision_layer = Actor.LAYER_ACTORS
		else:
			a.set_physics_process(false)
	m.rig.follow_actor(eu)
	m.touch.in_ship = false
	alvo.damaged.connect(func(_q: float, h: bool, de: Actor) -> void:
		if de == eu:
			acertos += 1
			capas += int(h))
	await _arma(0)
	dt = 1.0 / float(Engine.get_frames_per_second()) if false else get_process_delta_time()
	print("MIRA passo=%.4f" % dt)
	for k in 3:
		await _por(20.0)          # a câmera termina de chegar à plataforma
		await _quadros(0.5)
	if "--combate" in OS.get_cmdline_user_args():
		await _combate()
		print("MIRA_FIM falhas=%d" % falhas)
		get_tree().quit()
		return
	await _atracao()
	await _capa()
	if "--foto" in OS.get_cmdline_user_args():
		await _fotos()
		get_tree().quit()
		return
	await _bloqueios()
	await _movimento()
	await _dois()
	await _snipers()
	await _armas()
	await _posturas()
	print("MIRA_FIM falhas=%d" % falhas)
	get_tree().quit()

func _arma(i: int) -> void:
	var w := WeaponInstance.new(m.weapons[i])
	w.mag = 999
	eu.inventory.slots[0] = w
	eu.inventory.current = 0
	eu.visual.set_weapon(m.weapons[i])
	await _quadros(0.1)

func _quadros(s: float, cada := Callable()) -> void:
	var t := 0.0
	while t < s:
		await get_tree().process_frame
		var d := get_process_delta_time()
		t += d
		for a: Actor in [eu, alvo, outro]:
			a.health = a.max_health
			if a.state == Actor.State.GROUND:
				m.grade.mover(a)
		if cada.is_valid():
			cada.call(t, d)

func _atirar(on: bool) -> void:
	if on:
		m.touch._down["fire"] = 0
	else:
		m.touch._down.erase("fire")

## Pede ao toque um giro em graus (antes da resistência).
func _arrastar(lado: float, cima: float) -> void:
	var g := PlayerController.LOOK_DEG_PER_PIXEL * Settings.sensitivity
	if eu.aiming:
		g *= Settings.sens_mira(m.rig.zoom) * m.rig.escala_sens_mira()
	m.touch._look_accum += Vector2(lado / g, -cima / (g * 0.85)) * m.touch._scale

## Coloca todos no lugar e aponta com um desvio (graus) do peito do alvo.
func _por(dist: float, lado := 0.0, alto := 0.0) -> void:
	_atirar(false)
	alvo.input.move = Vector2.ZERO
	outro.input.move = Vector2.ZERO
	eu.global_position = base + Vector3(0, 0.05, 0)
	alvo.global_position = base + Vector3(0, 0.05, -dist)
	outro.global_position = base + Vector3(60, 0.05, 60)
	parede.global_position = base + Vector3(100, 2, 0)
	for a: Actor in [eu, alvo, outro]:
		a.velocity = Vector3.ZERO
		a.reset_physics_interpolation()
		a._lod = 1
		a._lod_t = 99.0
	pc.assist.desligar()
	pc.assist._recuo = 0.0
	pc.assist.seletor.esperando_intencao = false
	for k in 3:
		_apontar(lado, alto)
		await _quadros(0.12)
	_apontar(lado, alto)
	await _quadros(0.02)

func _erro() -> Vector2:
	var para := alvo.ponto_peito() - m.rig.camera.global_position
	return Vector2(wrapf(rad_to_deg(atan2(-para.x, -para.z)) - rad_to_deg(m.rig.yaw), -180, 180), rad_to_deg(asin(para.normalized().y)) - rad_to_deg(m.rig.pitch))

func _apontar(lado: float, alto: float) -> void:
	for i in 6:
		var e := _erro()
		m.rig.yaw += deg_to_rad(e.x + lado)
		m.rig.pitch += deg_to_rad(e.y + alto)

## Altura da mira no corpo do alvo, em metros a partir do chão dele.
func _altura() -> float:
	var cam := m.rig.camera.global_position
	var f := m.rig.aim_forward_base()
	var d := (alvo.global_position - cam) * Vector3(1, 0, 1)
	return cam.y + f.y * d.length() / Vector2(f.x, f.z).length() - alvo.global_position.y

func _sem_recuo(on: bool) -> void:
	for w in m.weapons:
		if on:
			w.set_meta("r", [w.recoil_pitch, w.recoil_yaw])
			w.recoil_pitch = 0.0
			w.recoil_yaw = 0.0
		elif w.has_meta("r"):
			w.recoil_pitch = w.get_meta("r")[0]
			w.recoil_yaw = w.get_meta("r")[1]

func _atracao() -> void:
	_sem_recuo(true)
	await _por(20.0, 1.8, -1.2)
	var e0 := _erro()
	await _quadros(0.5)
	_ok(e0.distance_to(_erro()) < 0.05, "sem atirar a câmera não anda sozinha (%.2f)" % e0.distance_to(_erro()))
	_atirar(true)
	var marcas := []
	await _quadros(0.6, func(t: float, _d: float) -> void:
		if marcas.size() < 3 and t >= [0.1, 0.25, 0.5][marcas.size()]:
			marcas.append(_erro().length()))
	_ok(marcas[1] < 0.35 and marcas[0] > e0.length() * 0.1, "atirando a mira gruda no peito em 1/4 de segundo, sem teleportar: %.2f° -> %.2f / %.2f / %.2f" % [e0.length(), marcas[0], marcas[1], marcas[2]])
	print("CURVA %.3f %.3f %.3f" % marcas)
	_ok(_altura() < alvo.head_line(), "a atração não passa do pescoço (%.2f m)" % _altura())
	await _por(20.0, 9.0, 0.0)
	var e1 := _erro()
	_atirar(true)
	await _quadros(0.5)
	_ok(e1.distance_to(_erro()) < 0.05, "longe da mira (9°) não puxa")
	await _por(75.0, 1.0, 0.0)
	e1 = _erro()
	_atirar(true)
	await _quadros(0.5)
	_ok(e1.distance_to(_erro()) < 0.05, "além do alcance (75 m) não puxa")
	Settings.assist_toque = 2
	await _por(20.0, 1.8, 0.0)
	var y1 := m.rig.yaw
	_atirar(true)
	_arrastar(1.0, 0.0)
	await _quadros(0.5)
	_ok(absf(rad_to_deg(y1 - m.rig.yaw) - 1.0) < 0.01, "Controle total: o giro é exatamente o do dedo (%.2f°)" % rad_to_deg(y1 - m.rig.yaw))
	Settings.assist_toque = 1
	await _por(20.0, 1.8, 0.0)
	_atirar(true)
	await _quadros(0.3)
	var prec := _erro().length()
	Settings.assist_toque = 0
	await _por(20.0, 1.8, 0.0)
	_atirar(true)
	await _quadros(0.3)
	_ok(_erro().length() < prec, "Precisão puxa menos que Padrão (%.2f° x %.2f°)" % [prec, _erro().length()])

func _puxar(graus: float, segundos: float) -> void:
	await _quadros(segundos, func(_t: float, d: float) -> void: _arrastar(0.0, graus * d / segundos))

func _capa() -> void:
	for dist: float in [5.0, 10.0, 20.0, 30.0, 50.0]:
		var cabeca := rad_to_deg(atan((alvo.head_line() + 0.17 - alvo.head_line() * 0.8) / (dist + 2.0)))   # do peito ao meio da cabeça
		await _por(dist)
		_atirar(true)
		await _quadros(0.3)
		await _puxar(cabeca * 0.3, 0.12)
		await _quadros(0.25)
		_ok(_altura() < alvo.head_line(), "%2d m: puxadinha (%.1f°) não vira capa (%.2f m, pescoço %.2f)" % [dist, cabeca * 0.3, _altura(), alvo.head_line()])
		await _por(dist)
		_atirar(true)
		await _quadros(0.3)
		capas = 0
		await _puxar(cabeca * 1.35, 0.14)
		var topo := _altura()
		await _quadros(0.4)
		_ok(topo > alvo.head_line() and topo < 1.95, "%2d m: puxada forte (%.1f°) chega na cabeça (%.2f m)" % [dist, cabeca * 1.35, topo])
		_ok(_altura() > alvo.head_line() and _altura() < 1.95, "%2d m: e fica lá, sem voltar ao peito (%.2f m) capas=%d" % [dist, _altura(), capas])
	# sensibilidade baixa: arrasto longo e lento também solta
	await _por(12.0)
	_atirar(true)
	await _quadros(0.2)
	await _puxar(4.5, 0.7)
	_ok(_altura() > alvo.head_line(), "arrasto lento e longo também chega na cabeça (%.2f m)" % _altura())
	# já mirando na cabeça
	await _por(15.0, 0.0, rad_to_deg(atan(0.47 / 17.0)))
	var h0 := _altura()
	_atirar(true)
	await _quadros(0.6)
	_ok(absf(_altura() - h0) < 0.06, "mirando na cabeça antes de atirar: não puxa para baixo (%.2f -> %.2f m)" % [h0, _altura()])
	# recuo de verdade: sobe a mira e não conta como puxada
	_sem_recuo(false)
	var subida := []
	for modo in [2, 0]:
		Settings.assist_toque = modo
		await _por(20.0)
		var p0 := m.rig.pitch
		_atirar(true)
		await _quadros(0.5)
		subida.append(rad_to_deg(m.rig.pitch - p0))
	_ok(subida[1] < subida[0] * 0.25, "grudada, o coice não tira a mira do peito: sobe %.2f° sem e %.2f° com assistência" % subida)
	await _por(20.0, 25.0, 0.0)
	var p1 := m.rig.pitch
	_atirar(true)
	await _quadros(0.5)
	_ok(rad_to_deg(m.rig.pitch - p1) > subida[0] * 0.8, "sem ninguém na mira o coice é o normal da arma (%.2f°)" % rad_to_deg(m.rig.pitch - p1))
	await _por(20.0)
	_atirar(true)
	await _quadros(0.3)
	_ok(pc.assist.puxada.fator < 0.05, "recuo não conta como puxada do jogador (fator %.2f)" % pc.assist.puxada.fator)
	_sem_recuo(true)

## O mesmo controlador, com os números do mouse (sem tela o mouse não pode ser capturado).
class ComoMouse extends AimAssistController:
	func aplicar(dx: float, dy: float, d: float, a: Actor, rig: CameraRig, arena: Node, atirando: bool, _t: bool) -> Vector2:
		return super(dx, dy, d, a, rig, arena, atirando, false)

## Troca de tiros de verdade: com o recuo da arma e o alvo indo de um lado para o outro como os
## bots. Só segurar o gatilho tem que dar peito; puxar para cima tem que dar capa.
func _combate() -> void:
	var antes := pc.assist
	for entrada in ["toque", "mouse", "mouse mirando"]:
		pc.assist = AimAssistController.new() if entrada == "toque" else ComoMouse.new()
		m.controller._aim_toggle = false
		for arma in ([0, 1] if entrada != "mouse mirando" else [0]):
			await _arma(arma)
			for dist: float in [8.0, 15.0, 25.0, 40.0]:
				var linha := []
				for puxao: float in [0.0, 1.4, 2.5]:
					m.controller._aim_toggle = entrada == "mouse mirando"
					await _por(dist, 1.2, -0.6)
					eu.inventory.held().mag = 999
					alvo.yaw = -PI * 0.5
					acertos = 0
					capas = 0
					var s := {"puxou": 0.0, "vira": 0.0, "lado": 1.0, "e": 0.0, "n": 0, "h": 0.0, "hn": 0, "ant": 0.0, "mag": 999}
					var cabeca := rad_to_deg(atan((alvo.head_line() * 0.2 + 0.17) / (dist + 2.0)))
					_atirar(true)
					await _quadros(2.0, func(t: float, d: float) -> void:
						s.vira -= d
						if s.vira <= 0.0:
							s.vira = 0.8
							s.lado = -s.lado
						alvo.input.move = Vector2(0, s.lado * 0.8)
						if puxao > 0.0 and t > 0.4 and s.puxou < cabeca * puxao:
							var g := cabeca * puxao * d / 0.14
							s.puxou += g
							_arrastar(0.0, g)
						if t > 0.4:
							s.e += absf(_erro().x)
							s.n += 1
						# altura da mira no instante de cada tiro (depois da puxada)
						var mag := eu.inventory.held().mag
						if mag < s.mag and t > 0.7:
							s.h += s.ant
							s.hn += 1
						s.mag = mag
						s.ant = _altura())
					var tiros := 999 - eu.inventory.held().mag
					linha.append([acertos * 100.0 / maxi(tiros, 1), capas * 100.0 / maxi(acertos, 1), s.h / maxi(s.hn, 1), s.e / s.n])
				if dist <= 25.0:
					var nome := "%s, %s, %d m" % [entrada, m.weapons[arma].display_name, dist]
					_ok(linha[0][2] > 1.0 and linha[0][2] < 1.4, "%s: só segurando fica no peito (%.2f m)" % [nome, linha[0][2]])
					_ok(linha[0][3] < 1.0, "%s: acompanha o alvo andando (atraso %.1f°)" % [nome, linha[0][3]])
					_ok(linha[1][2] > 1.45 and linha[1][2] < 1.8, "%s: puxar leva à cabeça (%.2f m)" % [nome, linha[1][2]])
					_ok(linha[2][2] > 1.45 and linha[2][2] < 1.85, "%s: puxar forte também (%.2f m)" % [nome, linha[2][2]])
				print("COMBATE %-5s %-10s %2d m | segurar: %3d%% acertam, %3d%% capa, mira %.2f m, atraso %.1f° | puxar: %3d%% / %3d%% capa %.2f m | puxar forte: %3d%% / %3d%% capa %.2f m" % [entrada, m.weapons[arma].display_name, dist,
					linha[0][0], linha[0][1], linha[0][2], linha[0][3], linha[1][0], linha[1][1], linha[1][2], linha[2][0], linha[2][1], linha[2][2]])
	pc.assist = antes
	m.controller._aim_toggle = false
	alvo.input.move = Vector2.ZERO
	await _arma(0)

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://mira_%s.png" % nome)

func _fotos() -> void:
	var chao := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(300, 300)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.42, 0.36)
	pl.material = mat
	chao.mesh = pl
	add_child(chao)
	chao.global_position = base
	alvo.yaw = PI
	await _por(10.0, 1.8, -0.8)
	await _foto("1_antes")
	_atirar(true)
	await _quadros(0.6)
	await _foto("2_peito")
	await _puxar(3.6, 0.14)
	await _quadros(0.12)
	await _foto("3_capa")
	_atirar(false)

func _nao_puxa(nome: String) -> void:
	var e := _erro()
	_atirar(true)
	await _quadros(0.4)
	_ok(e.distance_to(_erro()) < 0.12, "%s: sem assistência (andou %.2f°)" % [nome, e.distance_to(_erro())])
	_atirar(false)

func _bloqueios() -> void:
	await _por(20.0, 1.5, 0.0)
	parede.global_position = base + Vector3(0, 2, -15)
	await _quadros(0.2)
	await _nao_puxa("atrás da parede")
	await _por(20.0, 1.5, 0.0)
	parede.global_position = base + Vector3(0, alvo.head_line() - 2.05, -19.0)
	await _quadros(0.2)
	await _nao_puxa("só a cabeça de fora")
	await _por(20.0, 1.5, 0.0)
	_atirar(true)
	await _quadros(0.15)
	parede.global_position = base + Vector3(0, 2, -15)
	await _quadros(0.1)
	_ok(pc.assist.seletor.alvo == null, "alvo que se escondeu é solto na hora")
	await _por(20.0, 1.5, 0.0)
	eu.pegar_nucleo_teste() if eu.has_method("pegar_nucleo_teste") else null
	var no_kit := eu.using_item()
	eu._use_left = 5.0
	eu._use_kind = "medkit"
	await _nao_puxa("usando kit")
	eu._use_left = 0.0
	eu._use_kind = no_kit
	await _por(20.0, 1.5, 0.0)
	m.touch._down["olho"] = 1
	await _nao_puxa("olho livre")
	m.touch._down.erase("olho")
	await _por(20.0, 1.5, 0.0)
	var time := alvo.team
	alvo.team = eu.team
	await _nao_puxa("aliado")
	alvo.team = time

func _movimento() -> void:
	var r := []
	for modo in [2, 0]:
		Settings.assist_toque = modo
		await _por(20.0)
		alvo.yaw = PI * 0.5
		_atirar(true)
		var s := {"e": 0.0, "n": 0, "max": 0.0}
		await _quadros(1.0, func(t: float, _d: float) -> void:
			alvo.yaw = -PI * 0.5
			alvo.input.move = Vector2(0, 1)
			if t > 0.4:
				s.e += absf(_erro().x)
				s.n += 1)
		r.append(s.e / s.n)
	Settings.assist_toque = 0
	_ok(r[1] < 1.0, "alvo correndo de lado: atraso médio %.1f° sem e %.1f° com assistência (gruda e acompanha)" % r)
	alvo.input.move = Vector2.ZERO

func _dois() -> void:
	await _por(20.0)
	outro.global_position = base + Vector3(1.1, 0.05, -20)
	outro.reset_physics_interpolation()
	await _quadros(0.2)
	var trocas := {"n": 0, "a": null}
	_atirar(true)
	await _quadros(1.0, func(_t: float, _d: float) -> void:
		var a := pc.assist.seletor.alvo
		if a != null and a != trocas.a:
			trocas.n += 1
			trocas.a = a)
	_ok(trocas.n == 1, "dois inimigos lado a lado: escolheu %d vez(es), sem ficar trocando" % trocas.n)
	var y := m.rig.yaw
	alvo.alive = false
	await _quadros(0.4)
	_ok(pc.assist.seletor.alvo == null and absf(rad_to_deg(m.rig.yaw - y)) < 0.15, "eliminou: não pula sozinha para o outro (%.2f°)" % absf(rad_to_deg(m.rig.yaw - y)))
	_atirar(false)
	await _quadros(0.2)
	_atirar(true)
	await _quadros(0.2)
	_ok(pc.assist.seletor.alvo == outro, "atirou de novo: aí sim pega o outro")
	alvo.alive = true

func _snipers() -> void:
	await _arma(3)
	for mirando in [false, true]:
		m.controller._aim_toggle = mirando
		await _por(30.0, 1.0, 0.0)
		var y0 := m.rig.yaw
		_atirar(true)
		await _quadros(0.4)
		_ok(absf(rad_to_deg(m.rig.yaw - y0)) < 0.02 and pc.assist.resistencia == Vector2.ONE and pc.assist.seletor.alvo == null, "sniper %s: nenhuma ajuda" % ("na 8x" if mirando else "sem luneta"))
	m.controller._aim_toggle = false

func _armas() -> void:
	for i in m.weapons.size():
		if m.weapons[i].kind == WeaponData.Kind.SNIPER:
			continue
		await _arma(i)
		await _por(12.0, 1.8, 0.0)
		var e := _erro().length()
		_atirar(true)
		await _quadros(0.5)
		_ok(_erro().length() < e * 0.7, "%s a 12 m: %.2f° -> %.2f°" % [m.weapons[i].display_name, e, _erro().length()])
	await _arma(0)
	await _por(20.0)
	_atirar(true)
	await _quadros(0.2)
	eu.inventory.slots[0] = WeaponInstance.new(m.weapons[3])
	await _quadros(0.1)
	_ok(pc.assist.seletor.alvo == null and pc.assist.forca == 0.0, "trocou para a sniper atirando: a ajuda some na hora")
	await _arma(0)

func _posturas() -> void:
	for p in [["agachado", Actor.Stance.CROUCH], ["em pé", Actor.Stance.STAND]]:
		alvo._set_stance(p[1])
		await _por(15.0, 1.2, 0.3)
		_atirar(true)
		await _quadros(0.6)
		_ok(_altura() > alvo.head_line() * 0.5 and _altura() < alvo.head_line(), "alvo %s: mira no tronco (%.2f m, pescoço %.2f)" % [p[0], _altura(), alvo.head_line()])
	await _por(15.0, 0.5, 0.0)
	_atirar(true)
	alvo.input.jump_pressed = true
	await _quadros(0.35)
	_ok(_altura() < alvo.head_line() + 0.05, "alvo pulando: não passa do pescoço (%.2f m)" % _altura())
	var s := {"us": 0, "n": 0, "max": 0}
	await _quadros(1.0, func(_t: float, _d: float) -> void:
		s.us += pc.assist.custo_us
		s.n += 1
		s.max = maxi(s.max, pc.assist.custo_us))
	print("CUSTO assistência média %.3f ms, máximo %.3f ms por quadro" % [s.us / 1000.0 / s.n, s.max / 1000.0])
