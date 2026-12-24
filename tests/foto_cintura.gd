extends Node3D
## Cintura dos quatro personagens andando, correndo e pulando, com e sem arma: foto de perto
## e medida. Medida = arestas da malha entre a coxa e o peito: quanto esticam/encolhem na pose
## em relação ao repouso (pele calculada na CPU, igual à da placa). Compara com Ghost e Aya.
## Uso: godot --path . res://tests/foto_cintura.tscn -- <pasta> [sem_foto]
# nome, arma, vx, vz, no ar, agachado, giro da vista
const POSES := [["anda arma", "faisca_ar", 0, 2.6, 0, 0, 0.5], ["corre arma", "faisca_ar", 0, 4.6, 0, 0, 0.5], ["lado arma", "faisca_ar", 3.0, 0, 0, 0, 0.0],
	["pula arma", "faisca_ar", 0, 4.6, 1, 0, 0.5], ["pula", "", 0, 4.6, 1, 0, 0.5], ["agachado arma", "faisca_ar", 0, 1.5, 0, 1, 0.5],
	["anda", "", 0, 2.6, 0, 0, 0.5], ["corre costas", "", 0, 6.6, 0, 0, PI + 0.4]]
const QUEM := ["ghost", "benny", "feminina", "aurora"]
var _dados := {}

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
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
	get_window().size = Vector2i(1800, 900)
	var vis := []
	for j in QUEM.size():
		for i in POSES.size():
			var cv := CharacterVisual.new()
			add_child(cv)
			cv.position = Vector3(i * 1.0, -j * 1.0, -j * 3.0)
			cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, QUEM[j])
			cv.rotation.y = POSES[i][6]
			cv.set_weapon(load("res://resources/weapons/%s.tres" % POSES[i][1]) if POSES[i][1] != "" else null)
			vis.append(cv)
		_preparar(QUEM[j], vis[-1])
	var pior := {}
	for p in 110:
		for n in vis.size():
			var cv: CharacterVisual = vis[n]
			var d: Array = POSES[n % POSES.size()]
			cv.vel_local = Vector3(d[2], 0, d[3])
			var no_ar: bool = d[4] and p > 60
			cv.update_pose(1.0 / 60.0, cv.vel_local.length(), not no_ar, 3, d[5], 0.0, false, d[1] != "", true)
			if p > 40 and p % 6 == 0:
				var q: String = QUEM[n / POSES.size()]
				var r := _medir(q, cv)
				var ch := q + "|" + str(d[0])
				var v: Array = pior.get(ch, [1.0, 1.0, 1.0])
				pior[ch] = [maxf(v[0], r[0]), minf(v[1], r[1]), maxf(v[2], r[2])]
	for d: Array in POSES:
		var t := "CINTURA %-17s" % d[0]
		for q: String in QUEM:
			var v: Array = pior[q + "|" + str(d[0])]
			t += " | %s p99=%.2f p1=%.2f max=%.1f" % [q, v[0], v[1], v[2]]
		print(t)
	if args.size() < 2:
		# de perto: a cintura de cada um, frente e costas da mesma pose
		get_window().size = Vector2i(1800, 420)
		cam.size = 0.9
		for j in QUEM.size():
			for n in vis.size():
				vis[n].visible = n / POSES.size() == j
				vis[n].position = Vector3((n % POSES.size()) * 0.78, 0, 0)
			for lado in 2:
				for n in vis.size():
					vis[n].rotation.y = 0.5 + PI * lado
				cam.position = Vector3(1.56 + 0.0, 0.98, 10)
				for k in 5:
					await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/cint_%s_%d.png" % [args[0], QUEM[j], lado])
	print("CINTURA_FIM")
	get_tree().quit()

func _preparar(q: String, cv: CharacterVisual) -> void:
	var a := cv.rig.corpo.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var ar := {}
	for t in range(0, idx.size(), 3):
		for k in 3:
			var i := idx[t + k]
			var j := idx[t + (k + 1) % 3]
			var m := (vs[i] + vs[j]) * 0.5
			if m.y > 0.78 and m.y < 1.3 and absf(m.x) < 0.2 and vs[i].distance_to(vs[j]) > 0.004:
				ar[Vector2i(mini(i, j), maxi(i, j))] = true
	var l: Array = ar.keys()
	var usa := []
	for k in range(0, l.size(), maxi(l.size() / 1500, 1)):
		usa.append(l[k])
	_dados[q] = [vs, a[Mesh.ARRAY_BONES], a[Mesh.ARRAY_WEIGHTS], usa]

func _medir(q: String, cv: CharacterVisual) -> Array:
	var d: Array = _dados[q]
	var sk := cv.rig.skel
	var m: Array[Transform3D] = []
	for b in sk.get_bone_count():
		m.append(sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse())
	var rs := PackedFloat32Array()
	for e: Vector2i in d[3]:
		rs.append(_pele(d, m, e.x).distance_to(_pele(d, m, e.y)) / (d[0][e.x] as Vector3).distance_to(d[0][e.y]))
	rs.sort()
	return [rs[int(rs.size() * 0.99)], rs[int(rs.size() * 0.01)], rs[-1]]

func _pele(d: Array, m: Array[Transform3D], i: int) -> Vector3:
	var n: int = d[1].size() / d[0].size()
	var o := Vector3.ZERO
	for k in n:
		var w: float = d[2][i * n + k]
		if w > 0.0:
			o += (m[d[1][i * n + k]] * (d[0][i] as Vector3)) * w
	return o
