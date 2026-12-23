extends Node3D
## Pose no drone (4 vistas) e rolamento de queda alta quadro a quadro.
## Uso: godot --path . res://tests/foto_drone_rolar.tscn -- <pasta>
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.66, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.88, 0.95)
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 30, 0)
	add_child(sol)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.4
	cam.position = Vector3(3.0, 1.45, 10)
	add_child(cam)
	get_window().size = Vector2i(1500, 750)
	var quem := ["ghost", "feminina", "benny", "aurora"]
	var vis: Array[CharacterVisual] = []
	for i in 4:
		var cv := CharacterVisual.new()
		add_child(cv)
		cv.position = Vector3(i * 2.0, 0, 0)
		cv.rotation.y = [0.35, PI * 0.5, PI + 0.3, -PI * 0.5][i]
		cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, quem[i])
		cv.set_weapon(load("res://resources/weapons/faisca_ar.tres"))
		var dr := Node3D.new()
		cv.add_child(dr)
		dr.rotation.x = [0.0, 0.2, 0.0, 0.13][i]
		dr.position = Vector3(-DroneElevacao.LADO, DroneElevacao.ALTO, 0)
		Toon.mesh_instance(LootPickup.malha_pronta("drone"), LootPickup.material_realista(), dr).rotation.y = PI
		for k in 4:
			var a := PI * 0.25 + PI * 0.5 * k
			Toon.mesh_instance(LootPickup.malha_pronta("helice"), LootPickup.material_realista(), dr, Vector3(cos(a) * 0.47, 0.07, sin(a) * 0.47))
		cv.drone_mao = dr.position + dr.basis * DroneElevacao.ALCA
		cv.vel_local = Vector3(0, 0, [0.0, 8.0, 0.0, 4.5][i])
		vis.append(cv)
	for p in 70:
		for cv in vis:
			cv.drone = minf(p / 20.0, 1.0)
			cv.update_pose(1.0 / 60.0, cv.vel_local.z, p < 20, 3, 0, 0.0, false, true, true)
	for i in 4:
		var r := vis[i].rig
		print("DRONE %s mão->alça=%.3f m | mão esq=%s" % [quem[i], (r.G[GhostRig.R_HAND] * Vector3.ZERO).distance_to(r.drone_mao), r.G[GhostRig.L_HAND].origin])
	await _foto(out + "/drone_pose.jpg")
	for cv in vis:
		cv.queue_free()
	# rolamento: 10 momentos, andando como no jogo
	cam.size = 3.0
	cam.position = Vector3(4.6, 0.9, 10)
	get_window().size = Vector2i(1600, 480)
	for i in 10:
		var cv := CharacterVisual.new()
		add_child(cv)
		cv.build(Color(0.42, 0.18, 0.62), Color.WHITE, "ghost" if i % 2 == 0 else "aurora")
		cv.set_weapon(load("res://resources/weapons/faisca_ar.tres"))
		cv.rotation.y = PI * 0.5
		cv.vel_y = -18.0
		cv.vel_local = Vector3(0, 0, 3)
		for p in 40:
			cv.update_pose(1.0 / 60.0, 3.0, false, 3, 0, 0.0, false, true, true)
		var t := 0.5
		var x := 0.0
		var alvo := i * 0.135
		var q := 0.0
		while q < alvo:
			q += 1.0 / 60.0
			t += 1.15 / 60.0
			cv.rolar = t if t < 1.55 else -1.0
			x += (GhostRig.rolar_vel(t) * 1.15 if t < 1.55 else 3.0) / 60.0
			cv.update_pose(1.0 / 60.0, 3.0, true, 3, 0, 0.0, false, true, true)
		cv.position = Vector3(i * 0.98 + 0.1, 0, 0)
		var mn := 9.0
		for b in 22:
			mn = minf(mn, cv.rig.G[b].origin.y)
		print("ROLAR %d t=%.2f x=%.2f osso mais baixo=%.2f" % [i, t, x, mn])
	await _foto(out + "/rolar.jpg")
	print("DRONE_ROLAR_FIM")
	get_tree().quit()

func _foto(f: String) -> void:
	for k in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(f, 0.93)
