extends Node
## Escalada de bordas altas (2,1–3,7 m) numa área de teste no alto do mapa e uma amostragem
## das paredes do mapa de verdade (quanto dá para escalar e por que não).
## Uso: godot [--headless] --path . res://tests/teste_escalada.tscn -- --sem-espera [pasta]
var m: MatchController
var falhas := 0
var pasta := ""
const BASE := Vector3(0, 600, 0)
var _cam: Camera3D

func _ok(c: bool, t: String) -> void:
	print(("OK    " if c else "FALHA ") + t)
	if not c:
		falhas += 1

func _caixa(pai: Node, centro: Vector3, tam: Vector3, cor: Color) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = tam
	cs.shape = bx
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	mi.material_override = mat
	b.add_child(mi)
	pai.add_child(b)
	b.global_position = centro

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			pasta = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	var area := Node3D.new()
	m.add_child(area)
	var cor := Color(0.82, 0.78, 0.7)
	_caixa(area, BASE + Vector3(0, -0.5, 0), Vector3(60, 1, 40), Color(0.5, 0.55, 0.5))
	# Todas as faces de frente em z = 0, o jogador vem de +z andando para -z.
	_caixa(area, BASE + Vector3(-15, 1.4, -1.5), Vector3(4, 2.8, 3), cor)          # laje 2,8 m funda
	_caixa(area, BASE + Vector3(-9, 1.6, -0.125), Vector3(4, 3.2, 0.25), cor)      # muro fino 3,2 m
	_caixa(area, BASE + Vector3(-3, 2.5, -1.5), Vector3(4, 5.0, 3), cor)           # parede 5 m
	_caixa(area, BASE + Vector3(3, 1.5, -1.5), Vector3(4, 3.0, 3), cor)            # laje 3 m com beiral
	_caixa(area, BASE + Vector3(3, 3.1, -0.9), Vector3(4.4, 0.2, 2.4), Color(0.6, 0.3, 0.25))
	_caixa(area, BASE + Vector3(9, 1.8, -1.5), Vector3(4, 3.6, 3), cor)            # laje 3,6 m
	_caixa(area, BASE + Vector3(15, 1.75, -1.5), Vector3(4, 3.5, 3), cor)          # laje 3,5 m (agarrar no ar)
	await get_tree().physics_frame
	await get_tree().physics_frame
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.espera_restante = 999.0
	m.brains.clear()
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.fov = 55
	_cam.current = true
	var p := m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	await _escalar(p, -15, "laje de 2,8 m: sobe e fica em cima", "laje", 2.8, true)
	await _escalar(p, -9, "muro fino de 3,2 m: passa por cima e desce", "muro", 0.0, false)
	await _sem_escalar(p, -3, "parede de 5 m", "sem_topo")
	await _sem_escalar(p, 3, "laje com beiral por cima", "beiral")
	await _escalar(p, 9, "laje de 3,6 m", "", 3.6, true)
	await _escalar_no_ar(p, 15)
	await _mapa(p)
	print("ESCALADA_FIM falhas=%d" % falhas)
	get_tree().quit()

func _posicionar(a: Actor, x: float, z: float) -> void:
	a.global_position = BASE + Vector3(x, 0.05, z)
	a.reset_physics_interpolation()
	a.velocity = Vector3.ZERO
	a.yaw = 0.0
	a.input.jump_pressed = false
	a.input.jump_held = false
	a.input.move = Vector2.ZERO
	a.input.sprint = false
	await get_tree().create_timer(0.35).timeout

func _escalar(a: Actor, x: float, nome: String, foto: String, topo_esp: float, em_cima: bool) -> void:
	await _posicionar(a, x, 2.2)
	var escalou := false
	var apertou := false
	var vez := 0
	var fases := [0.08, 0.18, 0.3, 0.45, 0.6, 0.75, 0.88, 0.97]
	var t0 := 0.0
	var dur := 0.0
	for i in 240:
		a.input.move = Vector2(0, 1)
		a.yaw = 0.0
		if not apertou and a.global_position.z - BASE.z < 1.0:
			a.input.jump_pressed = true
			apertou = true
		await get_tree().physics_frame
		if a.is_climbing() and OS.has_environment("CR_DBG"):
			var rg: GhostRig = a.visual.rig
			var sk: Skeleton3D = rg.skel
			var me := sk.global_transform * sk.get_bone_global_pose(GhostRig.L_HAND).origin
			var md := sk.global_transform * sk.get_bone_global_pose(GhostRig.R_HAND).origin
			print("DBG u=%.2f apoio=%.2f mao_alvo=%s mao_e=%s mao_d=%s pe=%s" % [a._vault_t, rg._vault_apoio, a.visual.vault_mao - BASE, me - BASE, md - BASE, a.global_position - BASE])
		if a.is_climbing():
			if not escalou:
				t0 = Time.get_ticks_msec() / 1000.0
			escalou = true
			dur = Time.get_ticks_msec() / 1000.0 - t0
			if pasta != "" and foto != "" and vez < fases.size() and a._vault_t >= fases[vez]:
				m.hud.visible = false
				_cam.global_position = BASE + Vector3(x + 6.5, 2.4, 1.6)
				_cam.look_at(BASE + Vector3(x, 2.3, -0.3))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [pasta, foto, vez])
				vez += 1
		elif escalou:
			break
	a.input.move = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	var y := a.global_position.y - BASE.y
	var z := a.global_position.z - BASE.z
	print("  %s: fim y=%.2f z=%.2f no_chão=%s duração≈%.2fs vida=%d" % [nome, y, z, a.is_on_floor(), dur, a.health])
	if em_cima:
		_ok(escalou and absf(y - topo_esp) < 0.1 and z < -0.2 and a.is_on_floor(), nome)
	else:
		_ok(escalou and absf(y) < 0.1 and z < -0.6 and a.is_on_floor(), nome)

func _sem_escalar(a: Actor, x: float, nome: String, motivo: String) -> void:
	await _posicionar(a, x, 2.2)
	var escalou := false
	var apertou := false
	for i in 90:
		a.input.move = Vector2(0, 1)
		a.yaw = 0.0
		if not apertou and a.global_position.z - BASE.z < 1.0:
			a.input.jump_pressed = true
			apertou = true
		await get_tree().physics_frame
		escalou = escalou or a.is_vaulting()
	a.input.move = Vector2.ZERO
	print("  %s: motivo=%s" % [nome, a._vault_motivo])
	_ok(not escalou and a._vault_motivo == motivo, "não escala: %s (%s)" % [nome, motivo])
	await get_tree().create_timer(0.6).timeout

## Pula longe da parede e segura o pulo: agarra a borda no ar.
func _escalar_no_ar(a: Actor, x: float) -> void:
	await _posicionar(a, x, 3.2)
	a.input.jump_pressed = true
	var escalou := false
	var no_ar := false
	for i in 200:
		a.input.move = Vector2(0, 1)
		a.input.jump_held = true
		a.yaw = 0.0
		await get_tree().physics_frame
		no_ar = no_ar or not a.is_on_floor()
		# perto da borda vira um "vault subindo" (mãos já na altura do topo)
		if a.is_vaulting():
			escalou = true
		elif escalou:
			break
	a.input.jump_held = false
	a.input.move = Vector2.ZERO
	await get_tree().create_timer(0.5).timeout
	var y := a.global_position.y - BASE.y
	print("  agarrar no ar: fim y=%.2f" % y)
	_ok(no_ar and escalou and absf(y - 3.5) < 0.1, "pula de longe e agarra a borda de 3,5 m no ar")

## Paredes do mapa de verdade: procura paredes a partir de pontos aleatórios, encosta o
## jogador nelas e pergunta se dá para pular/escalar (sem executar).
func _mapa(a: Actor) -> void:
	var space := a.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var motivos := {}
	var escaladas := 0
	var vaults := 0
	var paredes := 0
	var ex: Array[RID] = [a.get_rid()]
	# a colisão das construções carrega por região, perto da câmera: o teste visita áreas
	# com prédios (Bairro Central, Kyoto, Kamakura, Aomori) e sorteia pontos em volta
	var centros: Array[Vector2] = [Vector2(60, -90), Vector2(80, 820), Vector2(-500, -560), Vector2(-820, -820)]
	var c_i := -1
	var centro := Vector2.ZERO
	for i in 6000:
		if paredes >= 400:
			break
		if i % 1500 == 0:
			c_i += 1
			centro = centros[c_i % centros.size()]
			var alvo := Vector3(centro.x, m.island.height_at(centro.x, centro.y), centro.y)
			a.global_position = alvo + Vector3.UP * 2.0
			for k in 90:
				m.island.preload_around(alvo)
				await get_tree().process_frame
		var x := centro.x + rng.randf_range(-130.0, 130.0)
		var z := centro.y + rng.randf_range(-130.0, 130.0)
		var y: float = m.island.height_at(x, z)
		var dir := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		var o := Vector3(x, y + 0.65, z)
		var q := PhysicsRayQueryParameters3D.create(o, o + dir * 30.0, Actor.MASCARA_CORPO, ex)
		var h := space.intersect_ray(q)
		if h.is_empty() or absf((h.normal as Vector3).y) > 0.3:
			continue
		var n: Vector3 = h.normal
		n.y = 0.0
		n = n.normalized()
		var pe: Vector3 = (h.position as Vector3) + n * 0.75
		pe.y = y
		# chão de verdade sob o ponto
		q.from = pe + Vector3.UP * 1.0
		q.to = pe + Vector3.DOWN * 2.0
		var ch := space.intersect_ray(q)
		if ch.is_empty():
			continue
		pe = ch.position
		paredes += 1
		a.global_position = pe + Vector3.UP * 0.02
		a.velocity = Vector3.ZERO
		a.yaw = atan2(n.x, n.z)
		if a._tentar_pular_obstaculo(true):
			if a._vault_apoio.y - pe.y > Actor.VAULT_ALTURA_JANELA:
				escaladas += 1
			else:
				vaults += 1
		else:
			motivos[a._vault_motivo] = motivos.get(a._vault_motivo, 0) + 1
	print("ESCALADA mapa: %d paredes testadas -> escalada %d, pulo/janela %d, não: %s" % [paredes, escaladas, vaults, motivos])
	_ok(escaladas > 0, "há bordas escaláveis no mapa")
	a.global_position = BASE + Vector3(0, 0.05, 10)
