extends Node3D
## Folha da locomoção como no jogo (CharacterVisual completo): linhas = direção/velocidade,
## colunas = 7 momentos da passada, vistos em 3/4 de costas. Mede também o quanto o pé
## apoiado escorrega (m/s; 0 = não patina).
## Uso: godot --path . res://tests/foto_locomocao.tscn -- <pasta>
# nome, arma, agachado, velocidade x (+ = esquerda), velocidade z (+ = frente)
const GRUPOS := {
	"livre": [["sprint", "", 0, 0, 6.6], ["correr", "", 0, 0, 4], ["correr esq", "", 0, 4, 0], ["correr dir", "", 0, -4, 0],
		["correr trás", "", 0, 0, -4], ["andar esq", "", 0, 1.8, 0], ["andar trás", "", 0, 0, -1.8]],
	"agachado": [["ag parado", "", 1, 0, 0], ["ag frente", "", 1, 0, 2], ["ag trás", "", 1, 0, -2], ["ag esq", "", 1, 2, 0], ["ag dir", "", 1, -2, 0], ["ag trás-esq", "", 1, 1.4, -1.4]],
	"arma": [["sprint", "faisca_ar", 0, 0, 6.6], ["correr esq", "faisca_ar", 0, 4, 0], ["correr dir", "faisca_ar", 0, -4, 0], ["correr trás", "faisca_ar", 0, 0, -4],
		["ag trás", "faisca_ar", 1, 0, -2], ["ag esq", "faisca_ar", 1, 2, 0], ["ag dir", "faisca_ar", 1, -2, 0]],
}
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.9, 0.9, 0.95)
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 30, 0)
	add_child(sol)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(cam)
	cam.make_current()
	for g: String in GRUPOS:
		var lst: Array = GRUPOS[g]
		var raiz := Node3D.new()
		add_child(raiz)
		var vis := []
		for j in lst.size():
			for i in 7:
				var cv := CharacterVisual.new()
				raiz.add_child(cv)
				cv.position = Vector3(i * 1.45, -j * 2.0, 0)
				# 4 de costas (como na câmera do jogo), 3 de lado
				cv.rotation.y = PI if i < 4 else -PI * 0.5
				cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, "ghost")
				if lst[j][1] != "":
					cv.set_weapon(load("res://resources/weapons/%s.tres" % lst[j][1]))
				cv.set_meta("d", lst[j])
				cv.set_meta("f", i / 4.0 if i < 4 else (i - 4) / 3.0)
				vis.append(cv)
			var l := Label3D.new()
			l.text = lst[j][0]
			l.font_size = 40
			l.modulate = Color.YELLOW
			l.position = Vector3(-1.1, -j * 2.0 + 1.0, 0.6)
			raiz.add_child(l)
		for p in 50:
			for cv: CharacterVisual in vis:
				_passo(cv, true)
		for j in lst.size():
			_medir(g, vis[j * 7])
		for p in 3:
			for cv: CharacterVisual in vis:
				_passo(cv, true)
		cam.size = lst.size() * 2.0 + 0.2
		cam.position = Vector3(4.0, 1.0 - (lst.size() - 1) + 0.05, 10)
		get_window().size = Vector2i(1200, mini(145 * lst.size(), 1000))
		for k in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/loc_%s.png" % [out, g])
		raiz.queue_free()
	print("LOCOMOCAO_FIM")
	get_tree().quit()

func _passo(cv: CharacterVisual, fixa: bool) -> void:
	var d: Array = cv.get_meta("d")
	cv.vel_local = Vector3(d[3], 0, d[4])
	if fixa:
		cv.rig._mx_fase = cv.get_meta("f")
	cv.update_pose(1.0 / 60.0, cv.vel_local.length(), true, 3, d[2], 0.0, false, d[1] != "", true)

func _medir(g: String, cv: CharacterVisual) -> void:
	var v := cv.vel_local
	var soma := 0.0
	var n := 0
	var ant := [Vector3.ZERO, Vector3.ZERO]
	for q in 120:
		_passo(cv, false)
		var p := [cv.rig.G[GhostRig.L_TOE].origin, cv.rig.G[GhostRig.R_TOE].origin]
		if q > 0:
			var a := 0 if p[0].y < p[1].y else 1
			var vp: Vector3 = (p[a] - ant[a]) * 60.0 + v
			vp.y = 0.0
			soma += vp.length()
			n += 1
		ant = p
	var me: Vector3 = cv.rig.G[GhostRig.L_HAND].origin
	var md: Vector3 = cv.rig.G[GhostRig.R_HAND].origin
	print("LOC %-9s %-12s escorrega=%.2f m/s de %.1f | distância entre as mãos=%.2f" % [g, cv.get_meta("d")[0], soma / n, v.length(), me.distance_to(md)])
