extends Node3D
## Fotos das armas (vista de lado, perspectiva, V1 x V2, níveis de detalhe).
## Uso: godot --path . res://tests/foto_armas.tscn -- <pasta> <modo> [arma ...]
##   modo: v2 | v1v2 | lod
const IDS := ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"]
var cam: Camera3D

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var ids: Array = Array(a.slice(2)) if a.size() > 2 else IDS
	var env := WorldEnvironment.new()
	env.environment = load("res://tests/foto_armas_env.tres") if ResourceLoader.exists("res://tests/foto_armas_env.tres") else Environment.new()
	var e := env.environment
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.22, 0.27)
	var ceu := Sky.new()
	var pm := ProceduralSkyMaterial.new()
	pm.sky_top_color = Color(0.35, 0.5, 0.8)
	pm.sky_horizon_color = Color(0.85, 0.88, 0.95)
	pm.ground_horizon_color = Color(0.5, 0.48, 0.46)
	pm.ground_bottom_color = Color(0.2, 0.2, 0.22)
	ceu.sky_material = pm
	e.sky = ceu
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	for l in [[Vector3(-42, -52, 0), 1.7, Color(1, 0.95, 0.88)], [Vector3(-15, 120, 0), 0.7, Color(0.6, 0.72, 1)]]:
		var s := DirectionalLight3D.new()
		s.rotation_degrees = l[0]
		s.light_energy = l[1]
		s.light_color = l[2]
		add_child(s)
	cam = Camera3D.new()
	cam.fov = 28
	add_child(cam)
	for id in ids:
		var d: WeaponData = load("res://resources/weapons/%s.tres" % id)
		var alvo := Node3D.new()
		add_child(alvo)
		match a[1]:
			"v2":
				WeaponModels.versao = 2
				var m := WeaponModels.build(d)
				alvo.add_child(m)
				await _foto(m, Vector3(-1, 0.12, 0.0), a[0] + "/%s_lado.jpg" % id)
				await _foto(m, Vector3(-0.8, 0.42, 0.75), a[0] + "/%s_persp.jpg" % id)
				await _foto(m, Vector3(1.0, 0.35, -0.75), a[0] + "/%s_atras.jpg" % id)
			"v1v2":
				WeaponModels.versao = 1
				var m1 := WeaponModels.build(d)
				WeaponModels.versao = 2
				var m2 := WeaponModels.build(d)
				alvo.add_child(m1)
				alvo.add_child(m2)
				m1.position.y = 0.17
				m2.position.y = -0.17
				await _foto(alvo, Vector3(-1, 0.25, 0.35), a[0] + "/%s_v1v2.jpg" % id)
			"lod":
				WeaponModels.versao = 2
				var malha: ArrayMesh = WeaponModels._dados_v2(id).mesh
				for i in 3:
					var m := WeaponModels.build(d)
					alvo.add_child(m)
					m.position.y = 0.3 - i * 0.3
					(m.get_child(0) as MeshInstance3D).lod_bias = [100.0, 0.02, 0.0005][i]
				await _foto(alvo, Vector3(-1, 0.2, 0.3), a[0] + "/%s_lod.jpg" % id)
		alvo.queue_free()
		await get_tree().process_frame
	print("FOTO_ARMAS_FIM")
	get_tree().quit()

func _foto(n: Node3D, dir: Vector3, arq: String) -> void:
	var cx := AABB()
	var pri := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.global_transform * mi.get_aabb()
		cx = b if pri else cx.merge(b)
		pri = false
	var c := cx.get_center()
	dir = dir.normalized()
	cam.look_at_from_position(c + dir * 5.0, c)
	var s := get_viewport().get_visible_rect().size
	var tv := tan(deg_to_rad(cam.fov * 0.5))
	var dist := 0.0
	for i in 8:
		var q := cam.global_transform.affine_inverse() * cx.get_endpoint(i) + Vector3(0, 0, 5.0)
		dist = maxf(dist, maxf(absf(q.x) / (tv * s.x / s.y), absf(q.y) / tv) + q.z)
	cam.look_at_from_position(c + dir * dist * 1.04, c)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(arq, 0.92)
