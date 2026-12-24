extends Node
## Conferência noturna (e dia, p/ comparar): interiores, carro, planador e drone.
## Mede também a luminância média das fotos. Fps mínimo no carro em velocidade.
## Uso: godot --path . res://tests/foto_noite_usos.tscn -- <pasta> --sem-espera [--parte=casas|usos]
const Casas := preload("res://tests/foto_construcoes_mapa.gd")
const HORAS := [12.0, 0.0]
var m: MatchController
var p: Actor
var pasta := OS.get_cmdline_user_args()[0]
var parte := "tudo"
var falhas := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--parte="):
			parte = a.get_slice("=", 1)
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	_ok(m.ciclo != null, "ciclo ligado por padrão")
	_ok(WeaponModels.versao == 2, "armas V2 por padrão")
	if m.ciclo == null:
		get_tree().quit(1)
		return
	p = m.player
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.hud.visible = false
	m.zone.visible = false
	m.ciclo.pausar(true)
	if parte != "usos":
		await _casas()
	if parte != "casas":
		await _usos()
	print("NOITE_USOS_FIM falhas=%d" % falhas)
	get_tree().quit()

func _ok(c: bool, t: String) -> void:
	print(("ok    " if c else "FALHA ") + t)
	falhas += 0 if c else 1

func _foto(nome: String, h: float) -> float:
	m.ciclo.definir_hora(h)
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_jpg("%s/%s_%02d.jpg" % [pasta, nome, int(h)], 0.9)
	img.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var s := 0.0
	for y in 18:
		for x in 32:
			s += img.get_pixel(x, y).get_luminance()
	return s / 576.0

func _casas() -> void:
	p.state = Actor.State.GROUND
	p.set_physics_process(false)
	p.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	var vistos := {}
	for c in m.island._content.construcoes.locais:
		if vistos.has(c.tipo) or not Casas.INTERIORES.has(c.tipo):
			continue
		vistos[c.tipo] = true
		var v: Array = Casas.INTERIORES[c.tipo]
		p.global_position = c.to_global(v[0])
		p.reset_physics_interpolation()
		m.rig.follow_actor(p)
		cam.global_position = c.to_global(v[0])
		cam.look_at(c.to_global(v[1]))
		cam.fov = v[2]
		cam.current = true
		await get_tree().create_timer(1.5).timeout
		var dia: float = await _foto("casa_" + c.tipo, 12.0)
		var noite: float = await _foto("casa_" + c.tipo, 0.0)
		print("LUZ %s dia=%.3f noite=%.3f" % [c.tipo, dia, noite])
	cam.queue_free()
	m.rig.camera.current = true

func _usos() -> void:
	p.visible = true
	p.set_physics_process(true)
	# carro em velocidade, à noite
	var v: Veiculo = m.veiculos[0]
	p.state = Actor.State.GROUND
	p.global_position = v.global_transform * Vector3(-1.8, 0.4, 0)
	p.velocity = Vector3.ZERO
	m.rig.follow_actor(p)
	await get_tree().create_timer(1.5).timeout
	p.swap_with_nearest()
	_ok(p.veiculo == v, "entrou no carro")
	m.ciclo.definir_hora(0.0)
	var pior := 0.0
	var t := 0.0
	while t < 4.0:
		p.input.move = Vector2(0, 1)
		await get_tree().process_frame
		var d := get_process_delta_time()
		t += d
		pior = maxf(pior, d)
	print("CARRO noite vel=%.1f pior quadro=%.1f ms" % [v.velocidade, pior * 1000.0])
	for h in HORAS:
		await _foto("carro", h)
	p.input.move = Vector2.ZERO
	p.input.jump_held = true
	await get_tree().create_timer(2.5).timeout
	p.input.jump_held = false
	p.swap_with_nearest()
	await get_tree().create_timer(0.5).timeout
	_ok(p.veiculo == null, "saiu do carro")
	# drone de elevação, em campo aberto
	var xz := preload("res://scripts/yamato/yamato_layout.gd").poi_position("kyoto") + Vector2(-420, 60)
	p.global_position = Vector3(xz.x, m.island.height_at(xz.x, xz.y) + 0.5, xz.y)
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	await get_tree().create_timer(1.5).timeout
	p.drone = DroneElevacao.new(p)
	p.add_child(p.drone)
	p.inventory.drone_slot = 0
	_ok(p.usar_drone(), "drone aceitou")
	await get_tree().create_timer(1.2).timeout
	_ok(p.drone != null and p.drone.ativo(), "drone subindo")
	for h in HORAS:
		await _foto("drone", h)
	p._perder_drone()
	# planador sobre a cidade
	var b: Rect2 = preload("res://scripts/yamato/yamato_layout.gd").BAIRRO_RECT
	var ct := b.get_center() + Vector2(-60, 160)
	p.global_position = Vector3(ct.x, m.island.height_at(ct.x, ct.y) + 130.0, ct.y)
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	p.state = Actor.State.SKYDIVE
	m.rig.yaw = 0.3
	m.rig.pitch = -0.25
	await get_tree().create_timer(0.4).timeout
	if p.state == Actor.State.SKYDIVE:
		p._alternar_planador()
	await get_tree().create_timer(1.6).timeout
	_ok(p.state == Actor.State.PARACHUTE, "planador aberto")
	for h in HORAS:
		await _foto("planador", h)
