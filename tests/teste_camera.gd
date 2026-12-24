extends Node
## Teste da câmera (CameraRig): suavização igual a 30/60/120 FPS, distâncias e FOV por estado,
## colisão (chega na hora, volta devagar, esconde o personagem), olho livre e a câmera de
## perseguição do veículo (distância/FOV pela velocidade, recentralização, olhar para trás).
## Uso: godot --headless --path . res://tests/teste_camera.tscn -- --sem-espera
##      (sem --headless e com uma pasta: também tira fotos dos estados)
var m: MatchController
var p: Actor
var rig: CameraRig
var pasta := ""
var falhas := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	p = m.player
	rig = m.rig
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.hud.visible = false
	m.set_physics_process(false)     # bots parados: antes, às vezes eliminavam o jogador no meio do teste
	# chão aberto, longe de casas
	var v: Veiculo = m.veiculos[0]
	p.state = Actor.State.GROUND
	p.visible = true
	p.global_position = v.global_transform * Vector3(-3.0, 0.6, 0)
	p.velocity = Vector3.ZERO
	rig.follow_actor(p)
	await _esperar(1.2)
	await _suavizacao()
	await _estados()
	await _colisao()
	await _olho_livre()
	await _fps_real()
	await _veiculo(v)
	print("CAMERA_FIM falhas=%d" % falhas)
	get_tree().quit()

## Passa o rig "na mão" com um delta fixo (o resto do jogo parado).
func _passos(dt: float, tempo: float) -> void:
	var n := int(round(tempo / dt))
	for i in n:
		rig._process(dt)

func _reset_rig() -> void:
	rig._dist = rig.cfg.arm_length
	rig._dist_cam = rig.cfg.arm_length
	rig._folga = 0.0
	rig._lateral = rig.cfg.shoulder_offset
	rig.camera.fov = rig.cfg.fov

func _suavizacao() -> void:
	p.process_mode = Node.PROCESS_MODE_DISABLED
	rig.process_mode = Node.PROCESS_MODE_DISABLED
	var res := {}
	for fps in [30, 60, 120]:
		_reset_rig()
		p.aiming = true
		var dt := 1.0 / float(fps)
		_passos(dt, 0.15)
		var d15 := rig._dist
		var f15 := rig.camera.fov
		_passos(dt, 0.15)
		res[fps] = [d15, f15, rig._dist, rig.camera.fov]
		p.aiming = false
		print("CAMERA suav %d fps: ADS 0,15s dist=%.3f fov=%.2f | 0,3s dist=%.3f fov=%.2f" % [fps, d15, f15, rig._dist, rig.camera.fov])
	for fps in [30, 120]:
		_checar(absf(res[fps][0] - res[60][0]) < 0.05 and absf(res[fps][1] - res[60][1]) < 0.6, "suavização igual a %d e 60 FPS" % fps)
	# 0,15 s: ~90% do caminho da distância normal até a de mira
	var c := rig.cfg
	_checar(res[60][0] < c.aim_arm_length + (c.arm_length - c.aim_arm_length) * 0.14, "ADS chega em ~0,15 s")
	p.process_mode = Node.PROCESS_MODE_INHERIT
	rig.process_mode = Node.PROCESS_MODE_INHERIT

func _estado_fixo(nome: String, preparar: Callable, dist_esp: float, fov_esp: float) -> void:
	p.process_mode = Node.PROCESS_MODE_DISABLED
	rig.process_mode = Node.PROCESS_MODE_DISABLED
	_reset_rig()
	preparar.call()
	_passos(1.0 / 60.0, 2.0)
	print("CAMERA estado %-16s %s dist=%.2f fov=%.1f lateral=%.2f" % [nome, rig.estado_nome(), rig._dist_cam, rig.camera.fov, rig._lateral])
	_checar(absf(rig._dist_cam - dist_esp) < 0.08, "%s distância %.2f (esperado %.2f)" % [nome, rig._dist_cam, dist_esp])
	_checar(absf(rig.camera.fov - fov_esp) < 0.8, "%s FOV %.1f (esperado %.1f)" % [nome, rig.camera.fov, fov_esp])
	if pasta != "":
		rig.process_mode = Node.PROCESS_MODE_INHERIT
		await _foto("estado_" + nome)
		rig.process_mode = Node.PROCESS_MODE_DISABLED
	p.aiming = false
	p._sprinting = false
	p.stance = Actor.Stance.STAND
	p.process_mode = Node.PROCESS_MODE_INHERIT
	rig.process_mode = Node.PROCESS_MODE_INHERIT

func _estados() -> void:
	var c := rig.cfg
	await _estado_fixo("normal", func(): pass, c.arm_length, c.fov)
	await _estado_fixo("correndo", func(): p._sprinting = true, c.sprint_length, c.fov_sprint)
	await _estado_fixo("agachado", func(): p.stance = Actor.Stance.CROUCH, c.crouch_length, c.fov)
	await _estado_fixo("mira_ombro", func(): p.aiming = true; rig.zoom = 1.0; rig.scoped = false, c.aim_arm_length, c.aim_fov)
	await _estado_fixo("mira_2x", func(): p.aiming = true; rig.zoom = 2.0; rig.scoped = false, c.aim_arm_length, rig.fov_mira(2.0))
	await _estado_fixo("luneta_8x", func(): p.aiming = true; rig.zoom = 8.0; rig.scoped = true, 0.0, rig.fov_mira(8.0))
	_checar(not p.visual.visible, "luneta esconde o personagem")
	rig.zoom = 1.0
	rig.scoped = false
	rig._process(1.0 / 60.0)
	_checar(p.visual.visible, "personagem volta a aparecer")

func _colisao() -> void:
	p.process_mode = Node.PROCESS_MODE_DISABLED
	rig.process_mode = Node.PROCESS_MODE_DISABLED
	_reset_rig()
	_passos(1.0 / 60.0, 1.0)
	# parede atrás da câmera, a 1,5 m do pivô
	var tras := rig.global_basis.z
	var parede := StaticBody3D.new()
	parede.collision_layer = Actor.LAYER_WORLD
	var col := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(6, 6, 0.3)
	col.shape = bx
	parede.add_child(col)
	add_child(parede)
	parede.global_transform = Transform3D(Basis(Vector3.UP, rig.rotation.y), rig.global_position + tras * 1.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig._process(1.0 / 60.0)
	var d1 := rig._dist_cam
	print("CAMERA colisão: parede a 1,5 m -> dist em 1 quadro = %.2f" % d1)
	_checar(d1 < 1.45, "colisão aproxima na hora")
	parede.global_position = rig.global_position + tras * 0.45
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig._process(1.0 / 60.0)
	print("CAMERA colisão: parede a 0,45 m -> dist=%.2f personagem visível=%s" % [rig._dist_cam, p.visual.visible])
	_checar(not p.visual.visible, "câmera colada esconde o personagem")
	parede.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var curva := []
	for i in 6:
		_passos(1.0 / 60.0, 0.25)
		curva.append("%.2f" % rig._dist_cam)
	print("CAMERA colisão: parede removida, distância a cada 0,25 s: ", ", ".join(curva))
	_checar(float(curva[0]) < rig.cfg.arm_length * 0.85, "volta devagar (não pula)")
	_checar(float(curva[5]) > rig.cfg.arm_length - 0.12, "volta à distância normal em 1,5 s")
	_checar(p.visual.visible, "personagem reaparece")
	p.process_mode = Node.PROCESS_MODE_INHERIT
	rig.process_mode = Node.PROCESS_MODE_INHERIT

func _olho_livre() -> void:
	var yaw0 := rig.yaw
	var base0 := rig.aim_forward_base()
	rig.olho_livre = true
	rig.add_look(-90.0, 0.0)     # 90° para o lado
	await _esperar(0.3)
	var olhando := rig.aim_forward()
	print("CAMERA olho livre: yaw base %.2f -> %.2f; câmera olha %.0f° ao lado da mira" % [yaw0, rig.yaw, rad_to_deg(olhando.angle_to(rig.aim_forward_base()))])
	_checar(is_equal_approx(rig.yaw, yaw0), "olho livre não gira o personagem")
	_checar(rig.aim_forward_base().angle_to(base0) < 0.01, "mira base não muda")
	_checar(olhando.angle_to(base0) > deg_to_rad(60.0), "câmera girou")
	if pasta != "":
		await _foto("olho_livre")
	rig.olho_livre = false
	await _esperar(0.6)
	var resto := rad_to_deg(rig.aim_forward().angle_to(rig.aim_forward_base()))
	print("CAMERA olho livre solto: 0,6 s depois sobra %.1f°" % resto)
	_checar(resto < 3.0, "olho livre volta suave")

## Corrida em linha reta com o FPS limitado a 30/60/120: o passo da câmera por quadro tem
## que ser regular (sem tranco da física a 60 Hz).
## Direção com mais espaço livre (o carro sorteado pode estar de cara para um muro).
func _rumo_livre(de: Vector3) -> float:
	var melhor := 0.0
	var melhor_d := -1.0
	var espaco := p.get_world_3d().direct_space_state
	for i in 24:
		var a := i * TAU / 24.0
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var livre := 24.0
		for lado: float in [-0.4, 0.4]:
			for h: float in [0.5, 1.3]:
				var o := de + Vector3(cos(a), 0.0, -sin(a)) * lado + Vector3.UP * h
				var r := espaco.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + dir * 24.0, Actor.MASCARA_MOVER, [p.get_rid()]))
				if not r.is_empty():
					livre = minf(livre, o.distance_to(r.position))
		if livre > melhor_d:
			melhor_d = livre
			melhor = a
	print("CAMERA caminho livre %.0f m" % melhor_d)
	return melhor

func _fps_real() -> void:
	var inicio := p.global_position
	var rumo := _rumo_livre(inicio)
	for fps in [30, 60, 120]:
		Engine.max_fps = fps
		p.global_position = inicio
		p.reset_physics_interpolation()
		p.yaw = rumo
		p.input.move = Vector2(0, 1)
		p.input.sprint = true
		await _esperar(0.8)
		var passos: Array[float] = []
		var ant := rig.camera.global_position
		var t0 := Time.get_ticks_usec()
		var quadros := 0
		while Time.get_ticks_usec() - t0 < 1500000:
			await get_tree().process_frame
			var agora := rig.camera.global_position
			var dt := get_process_delta_time()
			if dt > 0.0:
				passos.append(agora.distance_to(ant) / dt)
			ant = agora
			quadros += 1
		p.input.move = Vector2.ZERO
		p.input.sprint = false
		var media := 0.0
		for s in passos:
			media += s
		media /= maxf(passos.size(), 1)
		var var_ := 0.0
		for s in passos:
			var_ += (s - media) * (s - media)
		var desvio := sqrt(var_ / maxf(passos.size(), 1))
		var fps_med := quadros / 1.5
		print("CAMERA fps alvo %d: medido %.0f, velocidade da câmera %.2f m/s, variação %.0f%%" % [fps, fps_med, media, 100.0 * desvio / maxf(media, 0.01)])
		_checar(media > 3.0, "câmera acompanha a corrida a %d FPS" % fps)
		_checar(desvio / maxf(media, 0.01) < 0.35, "movimento regular a %d FPS" % fps)
		await _esperar(0.4)
	Engine.max_fps = 0

func _veiculo(v: Veiculo) -> void:
	p.global_position = v.global_transform * Vector3(-1.8, 0.4, 0)
	p.velocity = Vector3.ZERO
	await _esperar(0.6)
	p.swap_with_nearest()
	_checar(p.veiculo == v, "entrou no veículo")
	await _esperar(1.5)
	var perfil: PerfilCameraVeiculo = v.perfil_camera
	print("CAMERA veículo parado: %s dist=%.2f fov=%.1f perfil=%s" % [rig.estado_nome(), rig._dist_cam, rig.camera.fov, perfil.nome])
	_checar(rig.estado == CameraRig.Estado.VEHICLE_DRIVER, "estado motorista")
	_checar(absf(rig._dist - perfil.distancia(0.0)) < 0.3, "distância parado")
	if pasta != "":
		await _foto("veiculo_parado")
	var t := 0.0
	var max_d := 0.0
	var max_f := 0.0
	while t < 4.0:
		p.input.move = Vector2(0, 1)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		max_d = maxf(max_d, rig._dist)
		max_f = maxf(max_f, rig.camera.fov)
	var sn := absf(v.velocidade) / v.vel_maxima()
	print("CAMERA veículo acelerando: vel=%.1f m/s (%.0f%%) dist=%.2f fov=%.1f (esperado %.2f / %.1f)" % [v.velocidade, sn * 100.0, rig._dist, rig.camera.fov, perfil.distancia(sn), perfil.fov(sn)])
	_checar(max_d > perfil.distancia(0.0) + 0.8, "afasta com a velocidade")
	_checar(max_f > perfil.fov(0.0) + 4.0, "FOV abre com a velocidade")
	if pasta != "":
		await _foto("veiculo_rapido")
	# curva: a câmera olha para dentro dela
	t = 0.0
	while t < 0.8:
		p.input.move = Vector2(-1, 1)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	print("CAMERA veículo curva: ester=%.2f lateral=%.2f yaw câmera-veículo=%.2f rad" % [v.ester, rig._lateral, angle_difference(v.global_rotation.y, rig.yaw)])
	_checar(rig._lateral > 0.1, "abre para fora da curva")
	if pasta != "":
		await _foto("veiculo_curva")
	# o jogador gira a câmera para o lado: fica lá até recentrar_s, depois volta
	rig.yaw = v.global_rotation.y + 1.5
	rig.notificar_olhar(10.0)
	t = 0.0
	var d_cedo := 0.0
	while t < 4.0:
		p.input.move = Vector2(0, 1)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if absf(t - 1.0) < 0.01:
			d_cedo = absf(angle_difference(v.global_rotation.y, rig.yaw))
	var d_fim := absf(angle_difference(v.global_rotation.y, rig.yaw))
	print("CAMERA veículo recentralizar (%.2f s): desvio 1 s = %.2f rad, 4 s = %.2f rad" % [perfil.recentrar_s, d_cedo, d_fim])
	_checar(d_cedo > 1.2, "não recentra antes do tempo")
	_checar(d_fim < 0.3, "recentra depois de %.1f s" % perfil.recentrar_s)
	rig.olhar_tras = true
	await _esperar(0.5)
	var d_tras := absf(angle_difference(v.global_rotation.y + PI, rig.yaw))
	print("CAMERA veículo olhar para trás: desvio %.2f rad" % d_tras)
	_checar(d_tras < 0.25, "olhar para trás")
	if pasta != "":
		await _foto("veiculo_tras")
	rig.olhar_tras = false
	p.input.move = Vector2.ZERO
	await _esperar(1.0)
	p.swap_with_nearest()
	await _esperar(0.8)
	print("CAMERA saiu do veículo: %s dist=%.2f fov=%.1f" % [rig.estado_nome(), rig._dist_cam, rig.camera.fov])
	_checar(p.veiculo == null and rig._dist < rig.cfg.arm_length + 0.6, "volta para a câmera a pé")

func _checar(ok: bool, nome: String) -> void:
	if not ok:
		falhas += 1
		print("FALHA ", nome)

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, nome])
