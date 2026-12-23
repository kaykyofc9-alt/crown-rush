extends Node3D
## Fotos do Ghost (esqueleto próprio) em várias poses, em grade, para conferir deformação.
## Uso: godot --path . res://tests/poses_ghost.tscn -- saida.png [frente|lado] [parte] (2 = picareta, 5 = corrida e itens)
const POSES := [
	["lobby", {"lobby": true}],
	["parado arma", {"arma": "faisca_ar"}],
	["mirando", {"arma": "faisca_ar", "aiming": true, "pitch": 0.25}],
	["energético", {"usando": "shield", "t": 0.6}],
	["correndo", {"speed": 7.8, "arma": "faisca_ar", "fase": 0.3}],
	["agachado", {"arma": "faisca_ar", "stance": 1}],
	["deitado", {"arma": "faisca_ar", "stance": 2}],
	["deitado s/arma", {"stance": 2, "speed": 0.8, "fase": 0.3}],
	["pulo subindo", {"on_floor": false, "vel_y": 8.0}],
	["pulo caindo", {"on_floor": false, "vel_y": -7.0}],
	["pulo arma", {"arma": "faisca_ar", "on_floor": false, "vel_y": 5.0}],
	["deslizando", {"sliding": true, "speed": 6.0, "arma": "rojao"}],
	["picareta parado", {"arma": "martelo"}],
	["picareta andando", {"arma": "martelo", "speed": 4.0, "fase": 0.3}],
	["picareta correndo", {"arma": "martelo", "speed": 7.8, "fase": 0.2}],
	["picareta golpe 2 mãos\npreparo", {"arma": "martelo", "golpe": 0.82}],
	["picareta golpe 2 mãos\narco", {"arma": "martelo", "golpe": 0.72}],
	["picareta golpe 2 mãos\nimpacto", {"arma": "martelo", "golpe": 0.62}],
	["pistola", {"arma": "rojao"}],
	["pistola mira", {"arma": "rojao", "aiming": true}],
	["smg andando", {"arma": "vespa_smg", "speed": 4.0, "fase": 0.2}],
	["smg mira", {"arma": "vespa_smg", "aiming": true}],
	["recarga", {"arma": "faisca_ar", "recarga": 0.35}],
	["paraquedas", {"state": 2}],
	["queda livre", {"state": 1, "vel_y": -16.0}],
	["mergulho", {"state": 1, "mergulho": 1.0, "vel_y": -38.0}],
	["queda curva", {"state": 1, "vx": 8.0, "vel_y": -16.0}],
	["meio mergulho", {"state": 1, "mergulho": 0.5, "vel_y": -25.0}],
	["paraquedas curva", {"state": 2, "vx": 7.0}],
	["paraquedas 2", {"state": 2}],
	["pistola correndo", {"arma": "rojao", "speed": 7.8, "fase": 0.35}],
	["smg correndo", {"arma": "vespa_smg", "speed": 7.8, "fase": 0.76}],
	["mãos vazias correndo", {"speed": 7.8, "fase": 0.35}],
	["segurando kit", {"segurando": "medkit"}],
	["segurando energético", {"segurando": "shield"}],
	["kit médico", {"usando": "medkit"}],
	["corrida 0", {"speed": 7.8, "fase": 0.0}],
	["corrida 1/6", {"speed": 7.8, "fase": 0.166}],
	["corrida 2/6", {"speed": 7.8, "fase": 0.333}],
	["corrida 3/6", {"speed": 7.8, "fase": 0.5}],
	["corrida 4/6", {"speed": 7.8, "fase": 0.666}],
	["corrida 5/6", {"speed": 7.8, "fase": 0.833}],
	["andar 0", {"speed": 1.6, "fase": 0.0}],
	["andar 1/4", {"speed": 1.6, "fase": 0.25}],
	["andar 2/4", {"speed": 1.6, "fase": 0.5}],
	["andar 3/4", {"speed": 1.6, "fase": 0.75}],
	["parado", {}],
	["agachado s/arma", {"stance": 1}],
	["sprint", {"speed": 6.6, "fase": 0.3}],
	["agachado andando", {"stance": 1, "speed": 1.8, "fase": 0.3, "arma": "faisca_ar"}],
	["rastejando", {"stance": 2, "speed": 0.8, "fase": 0.3}],
	["caindo de altura", {"on_floor": false, "vel_y": -12.0}],
	["morto", {"alive": false}],
	["sprint 2", {"speed": 6.6, "fase": 0.8}],
	# 60+: sprint com arma e picareta (parte 10), pulos (partes 11 e 12)
	["sprint rifle", {"arma": "faisca_ar", "speed": 7.8, "fase": 0.2}],
	["sprint rifle 2", {"arma": "faisca_ar", "speed": 7.8, "fase": 0.7}],
	["sprint smg", {"arma": "vespa_smg", "speed": 7.8, "fase": 0.2}],
	["sprint smg 2", {"arma": "vespa_smg", "speed": 7.8, "fase": 0.7}],
	["sprint picareta", {"arma": "martelo", "speed": 7.8, "fase": 0.2}],
	["sprint picareta 2", {"arma": "martelo", "speed": 7.8, "fase": 0.7}],
	["pulo parado sobe", {"on_floor": false, "vel_y": 8.0}],
	["pulo parado topo", {"on_floor": false, "vel_y": 0.5}],
	["pulo andando sobe", {"on_floor": false, "vel_y": 8.0, "speed": 3.5}],
	["pulo andando topo", {"on_floor": false, "vel_y": 0.5, "speed": 3.5}],
	["pulo sprint topo", {"on_floor": false, "vel_y": 0.5, "speed": 7.8}],
	["pulo sprint cai", {"on_floor": false, "vel_y": -7.0, "speed": 7.8}],
	["tiro em pé", {"arma": "faisca_ar", "fogo": true}],
	["tiro agachado", {"arma": "faisca_ar", "stance": 1, "fogo": true}],
	["agachado parado", {"arma": "faisca_ar", "stance": 1}],
	["mirando", {"arma": "faisca_ar", "aiming": true, "pitch": 0.05}],
	["mirando agachado", {"arma": "faisca_ar", "aiming": true, "stance": 1, "pitch": 0.05}],
	["mira smg", {"arma": "vespa_smg", "aiming": true, "pitch": -0.1}],
	["pulo arma sobe", {"arma": "faisca_ar", "on_floor": false, "vel_y": 8.0, "speed": 5.0}],
	["pulo arma topo", {"arma": "faisca_ar", "on_floor": false, "vel_y": 0.5, "speed": 5.0}],
	["pulo arma cai", {"arma": "faisca_ar", "on_floor": false, "vel_y": -7.0, "speed": 5.0}],
	["pulo smg sprint", {"arma": "vespa_smg", "on_floor": false, "vel_y": 0.5, "speed": 7.8}],
	["pulo picareta", {"arma": "martelo", "on_floor": false, "vel_y": 0.5, "speed": 7.8}],
	["pulo arma parado", {"arma": "faisca_ar", "on_floor": false, "vel_y": 0.5}],
	["rifle p/ esquerda", {"arma": "faisca_ar", "lado": 3.5, "fase": 0.25}],
	["rifle p/ direita", {"arma": "faisca_ar", "lado": -3.5, "fase": 0.25}],
	["picareta p/ esquerda", {"arma": "martelo", "lado": 3.5, "fase": 0.25}],
	["rifle andando", {"arma": "faisca_ar", "speed": 1.5, "fase": 0.25}],
	["rifle correndo", {"arma": "faisca_ar", "speed": 4.6, "fase": 0.25}],
	["rifle sprint", {"arma": "faisca_ar", "speed": 7.5, "fase": 0.25}],
	["sem arma andando", {"speed": 1.5, "fase": 0.25}],
	["sem arma correndo", {"speed": 4.6, "fase": 0.25}],
	["sem arma sprint", {"speed": 7.5, "fase": 0.25}],
	["picareta andando", {"arma": "martelo", "speed": 1.5, "fase": 0.25}],
	["picareta correndo", {"arma": "martelo", "speed": 4.6, "fase": 0.25}],
	["picareta sprint", {"arma": "martelo", "speed": 7.5, "fase": 0.25}],
]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var lado := args.size() > 1 and args[1] == "lado"
	var parte := int(args[2]) if args.size() > 2 else -1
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
	var chao := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	chao.mesh = pm
	add_child(chao)
	var armas := {}
	for f in ["faisca_ar", "vespa_smg", "rojao", "martelo"]:
		armas[f] = load("res://resources/weapons/%s.tres" % f)
	var vis: Array[CharacterVisual] = []
	var lista := []
	for i in POSES.size():
		if parte < 0 or i / 6 == parte:
			lista.append(i)
	var poses := []
	for i in lista:
		poses.append(POSES[i])
	for i in poses.size():
		var cv := CharacterVisual.new()
		cv.lobby = poses[i][1].get("lobby", false)
		add_child(cv)
		cv.position = Vector3((i % 8) * 1.6, 0, -(i / 8) * 2.6) if parte < 0 else Vector3(i * 1.4, 0, 0)
		cv.rotation.y = -PI * 0.5 if lado else (PI if args.size() > 1 and args[1] == "costas" else 0.0)
		var bots := args.size() > 3 and args[3] == "bots"
		cv.build(Color.from_hsv(i * 0.13, 0.8, 0.8) if bots else Color(0.42, 0.18, 0.62), Color.WHITE, ("feminina" if OS.get_cmdline_user_args().has("feminina") else "ghost") + ("_bot" if bots else ""))
		var p: Dictionary = poses[i][1]
		if p.has("arma"):
			cv.set_weapon(armas[p.arma])
		var l := Label3D.new()
		l.text = poses[i][0]
		l.font_size = 23 if parte >= 0 else 48
		l.position = cv.position + Vector3(0, 2.6 if parte == 2 else 2.05, 0)
		add_child(l)
		vis.append(cv)
	for passo in 90:
		for i in vis.size():
			var p: Dictionary = poses[i][1]
			var cv := vis[i]
			var sp: float = p.get("speed", 0.0)
			cv.vel_local = Vector3(p.get("vx", 0.0), 0, sp)
			if p.has("lado"):
				cv.vel_local = Vector3(p["lado"], 0, 0)
				sp = absf(p["lado"])
			cv.mergulho = p.get("mergulho", 0.0)
			cv.vel_y = p.get("vel_y", 0.0)
			cv.sliding = p.get("sliding", false)
			cv.segurando = p.get("segurando", "")
			cv.usando = p.get("usando", "")
			cv.recarga = p.get("recarga", -1.0)
			if cv.rig and p.has("fase"):
				cv.rig._fase = p.fase - 0.01
				cv.rig._mx_fase = p.fase
			if cv.rig and p.has("ar_clipe"):
				cv.rig.nm_forcar["queda"] = p.ar_clipe
			if cv.rig and p.has("sprint_clipe"):
				cv.rig.nm_forcar["correr_rapido"] = p.sprint_clipe
			if cv.rig and p.get("fogo", false):
				cv.rig._fogo = 0.6
				cv.rig._recuo = 0.5 + 0.5 * sin(passo * 1.7)
			if cv.rig and p.has("golpe"):
				cv.rig._golpe = p.golpe + 2.4 / 60.0
			if cv.rig and p.has("t"):
				cv.rig._t = p.t
			cv.update_pose(1.0 / 60.0, sp, p.get("on_floor", true), p.get("state", 3), p.get("stance", 0), p.get("pitch", 0.0), p.get("aiming", false), p.has("arma"), p.get("alive", true))
		await get_tree().process_frame
	for i in vis.size():
		var r: GhostRig = vis[i].rig
		if r:
			var hz: Vector3 = r.G[GhostRig.HEAD].basis.z
			var hy: Vector3 = r.G[GhostRig.HEAD].basis.y
			var cz: Vector3 = r.G[GhostRig.SPINE2].basis.z
			var az: Vector3 = r.arma_global.basis.z
			print("YAW %s cabeça=%.0f (incl %.0f) peito=%.0f arma=%.0f (incl %.0f)" % [poses[i][0], rad_to_deg(atan2(hz.x, hz.z)), rad_to_deg(asin(clampf(hz.y, -1, 1))), rad_to_deg(atan2(cz.x, cz.z)), rad_to_deg(atan2(az.x, az.z)), rad_to_deg(asin(clampf(az.normalized().y, -1, 1)))])
	var cam := Camera3D.new()
	if parte < 0:
		cam.position = Vector3(5.6, 2.2, 7.2)
		cam.fov = 52
		add_child(cam)
		cam.look_at(Vector3(5.6, 0.2, -1.3))
	else:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 4.95 if lado else 4.8
		var cx := 1.4 * 2.5
		var d := Vector3(1.6, 0.6, 6).normalized() if not lado else Vector3(0, 0.3, 6).normalized()
		add_child(cam)
		var cy := 1.2 if parte == 2 else 0.95
		if args.size() > 4:
			# zoom opcional (ex.: paraquedas): tamanho da câmera e centro mais alto
			cam.size = float(args[4])
			cy = cam.size * 0.3
		cam.position = Vector3(cx, cy, 0) + d * 14.0
		cam.look_at(Vector3(cx, cy, 0))
	for k in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	# Aguarda a síntese assíncrona antes de liberar o autoload de áudio.
	var limite := Time.get_ticks_msec() + 5000
	while Sfx.stream("espalhar") == null and Time.get_ticks_msec() < limite:
		await get_tree().process_frame
	get_tree().quit.call_deferred()
