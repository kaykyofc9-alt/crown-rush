extends Node3D
## Fotos de lado do pulo de obstáculo (muro de 1 m) em 6 momentos, com o muro na posição certa.
## Uso: godot --path . res://tests/poses_vault.tscn -- saida.png
const US := [0.15, 0.3, 0.42, 0.55, 0.7, 0.88]
const TOPO := 1.0
const BORDA := 0.85      # distância inicial até a borda
const PROF := 0.3
const VIAGEM := BORDA + PROF + 0.35 + 0.3

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.82)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 25, 0)
	add_child(sol)
	var vis: Array[CharacterVisual] = []
	for i in US.size():
		var u: float = US[i]
		var cv := CharacterVisual.new()
		var raiz := Node3D.new()        # o visual controla a própria altura (degrau): move o pai
		add_child(raiz)
		raiz.add_child(cv)
		var x0 := i * 2.6
		var c := Actor.vault_curva(u, BORDA, PROF, VIAGEM, TOPO, 0.0, false)
		raiz.position = Vector3(x0 - c.x, c.y, 0)
		raiz.rotation.y = -PI * 0.5      # frente = -X
		cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, "ghost")
		var muro := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(PROF, TOPO, 1.2)
		muro.mesh = bm
		add_child(muro)
		muro.position = Vector3(x0 - BORDA - PROF * 0.5, TOPO * 0.5, -0.0)
		var l := Label3D.new()
		l.text = "u=%.2f" % u
		l.font_size = 40
		l.position = Vector3(x0 - 0.8, 2.3, 0)
		add_child(l)
		cv.set_meta("mao", Vector3(x0 - BORDA - 0.1, TOPO + 0.07, 0))
		vis.append(cv)
	for passo in 70:
		for i in vis.size():
			var cv := vis[i]
			cv.vault = US[i]
			cv.vault_mao = cv.get_meta("mao")
			cv.vel_local = Vector3(0, 0, 4)
			cv.update_pose(1.0 / 60.0, 4.0, true, 3, 0, 0.0, false, false, true)
		await get_tree().process_frame
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 7.5
	add_child(cam)
	var c := Vector3(2.6 * 2.5 - 1.2, 1.2, 0)
	cam.position = c + Vector3(0, 0.2, 14)
	cam.look_at(c)
	for k in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
