extends Node
## Fotos de lado do personagem numa partida real: correndo e pulando (subida e queda) com
## cada arma. Monta uma folha de contato por personagem para comparar antes/depois.
## Uso: godot --path . res://tests/foto_animacoes.tscn -- --sem-espera <pasta> [ghost|feminina]

const ARMAS := [["picareta", ""], ["rifle", "faisca_ar"], ["smg", "vespa_smg"], ["sniper", "agulha"], ["pistola", "rojao"], ["escopeta", "trovao"]]
var m: MatchController
var p: Actor
var cam: Camera3D
var pasta := "user://fotos_anim"
var quem := "ghost"
var fotos: Array = []   # [rótulo, Image]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a in ["ghost", "feminina"]:
			quem = a
		elif not a.begins_with("--"):
			pasta = a
	DirAccess.make_dir_recursive_absolute(pasta)
	var antes := Perfil.personagem
	Perfil.personagem = quem
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	Perfil.personagem = antes     # só em memória: o perfil salvo não muda
	await _esperar(1.0)
	p = m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	p.health = p.max_health
	m.rig.follow_actor(p)
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	# sem interpolação de física: a malha fica exatamente onde está o corpo (foto centrada)
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 40.0
	add_child(cam)
	var base := Vector3(32.17, 30.14, -134.13)   # campo plano no Bairro Hanami
	await _segurar(base, 90)
	await _esperar(1.0)
	await _segurar(base, 20)
	for par in ARMAS:
		if par[1] == "":
			p._select_slot(-1)
		else:
			p.inventory.slots[0] = WeaponInstance.new(load("res://resources/weapons/%s.tres" % par[1]))
			p.inventory.current = -1
			p._select_slot(0)
		await _correr_e_pular(base, par[0])
	_folha()
	print("FOTOS_FIM %d" % fotos.size())
	get_tree().quit()

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _segurar(pos: Vector3, frames := 40) -> void:
	m.island.preload_around(pos)
	for k in frames:
		m.island.update_streaming(pos)
		p.global_position = pos + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		await get_tree().process_frame

func _foto(rotulo: String, tras := false) -> void:
	# câmera ao lado do personagem (à direita dele), na altura do peito; "tras" = como no jogo
	cam.make_current()
	var alvo: Vector3 = p.global_position
	var lado := p.global_basis.x
	var frente := -p.global_basis.z
	if tras:
		cam.global_position = alvo - frente * 2.6 - lado * 0.7 + Vector3.UP * 1.75
		cam.look_at(alvo + frente * 3.0 + Vector3.UP * 1.0, Vector3.UP)
	else:
		cam.global_position = alvo + lado * 4.2 + Vector3.UP * 1.0
		cam.look_at(alvo + Vector3.UP * 0.9, Vector3.UP)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	img = img.get_region(Rect2i(w / 2 - h / 3, h / 8, h * 2 / 3, h * 3 / 4))
	img.resize(300, 340)
	fotos.append([rotulo, img])
	img.save_png("%s/%s_%s.png" % [pasta, quem, rotulo.replace(" ", "_")])

func _correr_e_pular(base: Vector3, arma: String) -> void:
	await _segurar(base, 8)
	p.global_position = base + Vector3(0, 0.1, 6.0)
	p.yaw = 0.0                       # corre para -Z
	m.rig.yaw = 0.0
	var t := 0.0
	var tiradas := 0
	var pulou := false
	var t_pulo := 0.0
	while t < 2.4:
		p.input.move = Vector2(0, 1)
		p.input.sprint = true
		p.input.jump_pressed = false
		p.input.jump_held = false
		if t > 1.0 and not pulou:
			p.input.jump_pressed = true
			p.input.jump_held = true
			pulou = true
			t_pulo = t
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if tiradas == 0 and t > 0.62:
			await _foto("%s corrida A" % arma); tiradas += 1
		elif tiradas == 1 and t > 0.8:
			await _foto("%s corrida B" % arma); tiradas += 1
			if OS.get_environment("CR_TRAS") == "1":
				await _foto("%s corrida tras" % arma, true)
		elif tiradas == 2 and pulou and t > t_pulo + 0.12:
			await _foto("%s pulo sobe" % arma); tiradas += 1
		elif tiradas == 3 and pulou and p.velocity.y < -2.5:
			await _foto("%s pulo cai" % arma); tiradas += 1
	p.input.move = Vector2.ZERO
	p.input.sprint = false
	# volta para o começo do trajeto (o campo é limitado)
	p.global_position = base + Vector3(0, 0.1, 6.0)

func _folha() -> void:
	var col := 5 if OS.get_environment("CR_TRAS") == "1" else 4
	var linhas := ceili(fotos.size() / float(col))
	var folha := Image.create(300 * col, 340 * linhas, false, Image.FORMAT_RGBA8)
	folha.fill(Color(0.1, 0.1, 0.12))
	for i in fotos.size():
		var img: Image = fotos[i][1]
		img.convert(Image.FORMAT_RGBA8)
		folha.blit_rect(img, Rect2i(0, 0, 300, 340), Vector2i((i % col) * 300, (i / col) * 340))
	folha.save_png("%s/folha_%s.png" % [pasta, quem])
	var rot := FileAccess.open("%s/folha_%s.txt" % [pasta, quem], FileAccess.WRITE)
	for i in fotos.size():
		rot.store_line("%d: %s" % [i, fotos[i][0]])
