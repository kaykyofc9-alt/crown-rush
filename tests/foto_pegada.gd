extends Node3D
## Closes das mãos na arma (pegada): cada arma em pose parada (porte do clipe), mirando e
## atirando, vista pelo lado esquerdo e pelo direito. Também imprime a distância do pulso
## esquerdo ao ponto de apoio da arma.
## Uso: godot --path . res://tests/foto_pegada.tscn -- <pasta> [ghost|feminina]
const ARMAS := ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"]
const POSES := [["parado", {}], ["andando", {"speed": 3.0, "fase": 0.3}], ["mirando", {"aiming": true, "pitch": 0.1}]]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	var estilo: String = args[1] if args.size() > 1 else "ghost"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.environment.ambient_light_energy = 0.9
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 25, 0)
	add_child(sol)
	var cv := CharacterVisual.new()
	add_child(cv)
	cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, estilo)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.75
	add_child(cam)
	for a in ARMAS:
		var wd: WeaponData = load("res://resources/weapons/%s.tres" % a)
		cv.set_weapon(wd)
		for pose in POSES:
			var p: Dictionary = pose[1]
			for passo in 80:
				var sp: float = p.get("speed", 0.0)
				cv.vel_local = Vector3(0, 0, sp)
				if cv.rig and p.has("fase"):
					cv.rig._fase = p.fase - 0.01
					cv.rig._mx_fase = p.fase
				cv.update_pose(1.0 / 60.0, sp, true, 3, 0, p.get("pitch", 0.0), p.get("aiming", false), true, true)
				await get_tree().process_frame
			var axf: Transform3D = cv.global_transform * cv.rig.arma_global
			var mao_e: Vector3 = cv.global_transform * cv.rig.G[GhostRig.L_HAND].origin
			var mao_d: Vector3 = cv.global_transform * cv.rig.G[GhostRig.R_HAND].origin
			var le := axf.affine_inverse() * mao_e
			var ld := axf.affine_inverse() * mao_d
			print("PEGADA %s %s  pulso_e(local arma)=%s  pulso_d=%s" % [a, pose[0], le.snapped(Vector3.ONE * 0.005), ld.snapped(Vector3.ONE * 0.005)])
			var centro := axf * Vector3(0, 0, 0.12)
			for lado in [["esq", 1.0], ["dir", -1.0]]:
				var lat: Vector3 = axf.basis.x.normalized() * float(lado[1])
				cam.global_position = centro + lat * 3.0 + Vector3.UP * 0.4
				cam.look_at(centro, Vector3.UP)
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [pasta, a, pose[0], lado[0]])
	var limite := Time.get_ticks_msec() + 5000
	while Sfx.stream("espalhar") == null and Time.get_ticks_msec() < limite:
		await get_tree().process_frame
	get_tree().quit.call_deferred()
