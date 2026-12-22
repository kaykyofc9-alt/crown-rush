extends Node3D
## Closes de corpo inteiro de um personagem (frente 3/4, lado, costas) em poses animadas,
## para caçar deformação de pele. Uso: godot --path . res://tests/close_personagem.tscn -- <pasta> <estilo>
const POSES := [
	["parado", {"arma": "faisca_ar"}],
	["correndo_a", {"speed": 7.8, "arma": "faisca_ar", "fase": 0.1}],
	["correndo_b", {"speed": 7.8, "arma": "faisca_ar", "fase": 0.35}],
	["sem_arma_corre", {"speed": 7.8, "fase": 0.2}],
	["andando", {"speed": 3.0, "arma": "faisca_ar", "fase": 0.3}],
	["agachado_anda", {"speed": 2.5, "arma": "faisca_ar", "stance": 1, "fase": 0.3}],
	["mirando", {"arma": "faisca_ar", "aiming": true, "pitch": 0.2}],
	["pulo", {"on_floor": false, "vel_y": 6.0}],
	["lado_esq_arma", {"speed": 3.0, "vx": 1.0, "arma": "faisca_ar", "fase": 0.3}],
	["lado_dir_arma", {"speed": 3.0, "vx": -1.0, "arma": "faisca_ar", "fase": 0.3}],
	["lado_esq_agach", {"speed": 2.5, "vx": 1.0, "arma": "faisca_ar", "stance": 1, "fase": 0.3}],
	["diag_corre_arma", {"speed": 6.0, "vx": 0.7, "arma": "faisca_ar", "fase": 0.3}],
]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	var estilo: String = args[1] if args.size() > 1 else "feminina"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.8
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 25, 0)
	add_child(sol)
	var armas := {"faisca_ar": load("res://resources/weapons/faisca_ar.tres")}
	var vis: Array[CharacterVisual] = []
	for k in 3:
		var cv := CharacterVisual.new()
		add_child(cv)
		cv.position = Vector3(k * 1.9, 0, 0)
		cv.rotation.y = [0.45, -PI * 0.5, PI][k]
		cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, estilo)
		vis.append(cv)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.75
	add_child(cam)
	cam.position = Vector3(1.9, 0.98, 10)
	cam.look_at(Vector3(1.9, 0.98, 0))
	for pose in POSES:
		var p: Dictionary = pose[1]
		for cv in vis:
			cv.set_weapon(armas[p.arma] if p.has("arma") else null)
		for passo in 70:
			for cv in vis:
				var sp: float = p.get("speed", 0.0)
				var vx: float = p.get("vx", 0.0)
				cv.vel_local = Vector3(vx, 0, sqrt(maxf(1.0 - vx * vx, 0.0))) * sp
				cv.vel_y = p.get("vel_y", 0.0)
				if cv.rig and p.has("fase"):
					cv.rig._fase = p.fase - 0.01
					cv.rig._mx_fase = p.fase
				cv.update_pose(1.0 / 60.0, sp, p.get("on_floor", true), 3, p.get("stance", 0), p.get("pitch", 0.0), p.get("aiming", false), p.has("arma"), true)
			await get_tree().process_frame
		if vis[0].rig:
			var zf: Vector3 = vis[0].rig.G[3].basis.z
			var zq: Vector3 = vis[0].rig.G[0].basis.z
			print("GIRO %s peito=%.0f quadril=%.0f" % [pose[0], rad_to_deg(atan2(zf.x, zf.z)), rad_to_deg(atan2(zq.x, zq.z))])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, pose[0]])
	var limite := Time.get_ticks_msec() + 5000
	while Sfx.stream("espalhar") == null and Time.get_ticks_msec() < limite:
		await get_tree().process_frame
	get_tree().quit.call_deferred()
