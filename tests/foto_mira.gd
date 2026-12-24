extends Node3D
## Folha da mira e do tiro como no jogo: linhas = arma/situação; colunas = costas, 3/4 de
## costas (direita), lado direito, 3/4 de frente (direita), frente e lado esquerdo. Mede também
## o cotovelo e o punho direitos: "dentro" = quanto o ponto entra no tronco (0 = fora).
## Uso: godot --path . res://tests/foto_mira.tscn -- <pasta> [grupo]
# nome, arma, mirando, atirando, agachado, vx, vz, pitch
const GRUPOS := {
	"mira": [["fuzil", "faisca_ar", 1, 0, 0, 0, 0, 0], ["smg", "vespa_smg", 1, 0, 0, 0, 0, 0], ["escopeta", "trovao", 1, 0, 0, 0, 0, 0],
		["sniper", "agulha", 1, 0, 0, 0, 0, 0], ["picareta", "martelo", 1, 0, 0, 0, 0, 0], ["pistola", "rojao", 1, 0, 0, 0, 0, 0]],
	"mira_mov": [["frente", "faisca_ar", 1, 0, 0, 0, 2.6, 0], ["esq", "faisca_ar", 1, 0, 0, 2.6, 0, 0], ["dir", "faisca_ar", 1, 0, 0, -2.6, 0, 0],
		["agachado", "faisca_ar", 1, 0, 1, 0, 0, 0], ["cima", "faisca_ar", 1, 0, 0, 0, 0, 0.7], ["baixo", "faisca_ar", 1, 0, 0, 0, 0, -0.6]],
	"tiro": [["sprint sem", "faisca_ar", 0, 0, 0, 0, 6.6, 0], ["sprint tiro", "faisca_ar", 0, 1, 0, 0, 6.6, 0], ["correr tiro", "faisca_ar", 0, 1, 0, 0, 4.6, 0],
		["smg tiro", "vespa_smg", 0, 1, 0, 0, 6.6, 0], ["pistola tiro", "rojao", 0, 1, 0, 0, 6.6, 0], ["lado tiro", "faisca_ar", 0, 1, 0, 4.6, 0, 0], ["parado tiro", "faisca_ar", 0, 1, 0, 0, 0, 0]],
	# 9º valor: momento da recarga (0 a 1) na foto; a medida percorre a recarga inteira
	"recarga": [["fuzil 0,2", "faisca_ar", 0, 0, 0, 0, 0, 0, 0.2], ["fuzil 0,5", "faisca_ar", 0, 0, 0, 0, 0, 0, 0.5], ["smg", "vespa_smg", 0, 0, 0, 0, 0, 0, 0.3], ["escopeta", "trovao", 0, 0, 0, 0, 0, 0, 0.3],
		["sniper", "agulha", 0, 0, 0, 0, 0, 0, 0.3], ["pistola", "rojao", 0, 0, 0, 0, 0, 0, 0.3], ["correndo", "faisca_ar", 0, 0, 0, 0, 4.6, 0, 0.4], ["agachado", "faisca_ar", 0, 0, 1, 0, 0, 0, 0.4]],
}
const VISTAS := [PI, PI - 0.75, PI * 0.5, 0.75, 0.0, -PI * 0.5]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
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
		if args.size() > 1 and args[1] != g:
			continue
		var lst: Array = GRUPOS[g]
		var raiz := Node3D.new()
		add_child(raiz)
		var vis := []
		for j in lst.size():
			for i in VISTAS.size():
				var cv := CharacterVisual.new()
				raiz.add_child(cv)
				cv.position = Vector3(i * 1.55, -j * 1.5, 0)
				cv.rotation.y = VISTAS[i]
				cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, "ghost" if i != 1 else "feminina")
				cv.set_weapon(load("res://resources/weapons/%s.tres" % lst[j][1]))
				cv.set_meta("d", lst[j])
				vis.append(cv)
			var l := Label3D.new()
			l.text = lst[j][0]
			l.font_size = 30
			l.modulate = Color.YELLOW
			l.position = Vector3(-0.75, -j * 1.5 + 1.75, 1.6)
			raiz.add_child(l)
		for p in 70:
			for cv: CharacterVisual in vis:
				_passo(cv, p)
		for j in lst.size():
			_medir(g, vis[j * VISTAS.size()])
		cam.size = lst.size() * 1.5 + 0.5
		cam.position = Vector3(3.85, 1.0 - (lst.size() - 1) * 0.75, 10)
		get_window().size = Vector2i(1250, mini(190 * lst.size(), 1000)) if g != "recarga" else Vector2i(1300, 1500)
		for k in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/mira_%s.png" % [args[0], g])
		raiz.queue_free()
	print("MIRA_FIM")
	get_tree().quit()

func _passo(cv: CharacterVisual, p: int, medida := -1.0) -> void:
	var d: Array = cv.get_meta("d")
	cv.vel_local = Vector3(d[5], 0, d[6])
	if d[3] and p % 8 == 0:
		cv.kick()
	if d.size() > 8:
		cv.recarga = d[8] if medida < 0.0 else medida
	cv.update_pose(1.0 / 60.0, cv.vel_local.length(), true, 3, d[4], d[7], bool(d[2]), true, true)

func _medir(g: String, cv: CharacterVisual) -> void:
	var r := cv.rig
	var pior := 0.0
	var ang := 0.0
	var solta := 0.0
	var solta_e := 0.0
	for q in 60:
		_passo(cv, q, q / 60.0)
		var t: Transform3D = r.G[GhostRig.SPINE2]
		var a: Vector3 = r.G[GhostRig.R_ARM].origin
		var c: Vector3 = r.G[GhostRig.R_FORE].origin
		var m: Vector3 = r.G[GhostRig.R_HAND].origin
		# tronco = cilindro elíptico (0,15 x 0,11) no eixo do peito, da cintura ao pescoço
		for pt: Vector3 in [a.lerp(c, 0.6), c, c.lerp(m, 0.5), m]:
			var l := t.affine_inverse() * pt
			var e := Vector2(l.x / 0.15, l.z / 0.11).length()
			if l.y < 0.2 and l.y > -0.45:
				pior = maxf(pior, 1.0 - e)
		solta = maxf(solta, m.distance_to(r._arma_xf * Vector3(0, -0.06, -0.075)))
		var me: Transform3D = r.G[GhostRig.L_FORE]
		var palma: Vector3 = r.G[GhostRig.L_HAND].origin + (r.G[GhostRig.L_HAND].origin - me.origin).normalized() * GhostRig.PALMA
		# distância da palma ao eixo do guarda-mão (ela pode deslizar ao longo do cano)
		var ap := r._apoio_mao_e()
		var lp := r._arma_xf.affine_inverse() * palma
		solta_e = maxf(solta_e, Vector2(lp.x - ap.x, lp.y - ap.y).length())
		var fz := r._arma_xf.basis.z
		ang = maxf(ang, rad_to_deg(absf(atan2(fz.x, fz.z))))
	print("MIRA %-9s %-12s dentro=%.2f mao_solta=%.2f esq_solta=%.2f desvio_arma=%.0f°" % [g, cv.get_meta("d")[0], pior, solta, solta_e, ang])
