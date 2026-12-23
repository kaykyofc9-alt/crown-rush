extends Node3D
## Os quatro personagens lado a lado em poses do jogo (linhas) — confere encaixe no esqueleto.
## Uso: godot --path . res://tests/foto_personagens.tscn -- <pasta> [personagem,...]
# nome, arma, mirando, tiro, postura, vx, vz, giro
const POSES := [["lobby", "", 0, 0, 0, 0, 0, 0.3], ["correr", "", 0, 0, 0, 0, 6.6, 0.9], ["mira", "faisca_ar", 1, 0, 0, 0, 0, 1.2],
	["agachado", "faisca_ar", 0, 0, 1, 0, 0, 0.6], ["costas", "trovao", 0, 1, 0, 0, 6.6, 3.6]]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var quem := (args[1] if args.size() > 1 else "ghost,benny,feminina,aurora").split(",")
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.5, 0.55, 0.62)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.95, 0.95, 1.0)
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-30, 25, 0)
	add_child(sol)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(cam)
	cam.make_current()
	get_window().size = Vector2i(1500, 1000)
	var vis := []
	for j in quem.size():
		for i in POSES.size():
			var cv := CharacterVisual.new()
			add_child(cv)
			cv.position = Vector3(i * 1.55 + (0.8 if j % 2 == 1 else 0.0) + (POSES.size() * 1.55 if j >= 2 else 0.0) * 0.0, 0, 0)
			cv.position = Vector3(i * 1.6, -j * 2.0, 0)
			cv.lobby = i == 0
			cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, quem[j])
			cv.rotation.y = POSES[i][7]
			cv.set_weapon(load("res://resources/weapons/%s.tres" % POSES[i][1]) if POSES[i][1] != "" else null)
			cv.set_meta("d", POSES[i])
			vis.append(cv)
	for p in 70:
		for cv: CharacterVisual in vis:
			var d: Array = cv.get_meta("d")
			cv.vel_local = Vector3(d[5], 0, d[6])
			if d[3] and p % 8 == 0:
				cv.kick()
			cv.update_pose(1.0 / 60.0, cv.vel_local.length(), true, 3, d[4], 0.0, bool(d[2]), d[1] != "", true)
	for par in range(0, quem.size(), 2):
		cam.size = 4.1 if quem.size() > 1 else 1.9
		cam.position = Vector3(1.2 if quem.size() == 1 else 3.2, (0.95 if quem.size() == 1 else -par * 2.0 - 0.05), 10)
		for k in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/pers_%d.jpg" % [args[0], par / 2], 0.92)
	print("PERS_FIM")
	get_tree().quit()
