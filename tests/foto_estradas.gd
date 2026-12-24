extends Node3D
## Fotos fixas de pontos críticos das estradas (antes/depois).
## Uso: godot --path . res://tests/foto_estradas.tscn -- <pasta> [--marcas]
## --marcas: desenha os problemas achados pelo validar_estradas (user://estradas_problemas.json).
## [nome, estrada, ponto x, z, recuo (m, <0 = do outro lado), altura da câmera, lado]
const PONTOS := [
	["cruzamento_ponte", 0, 603, -118, 16.0, 5.0, 3.0],
	["ponte_leste", 13, 613, -112, -14.0, 3.0, 0.0],
	["ponte_leste_fim", 13, 688, -99, -16.0, 3.5, 2.0],
	["juncao_e7", 7, 641, 322, 16.0, 5.0, 3.0],
	["juncao_e10", 10, 191, -718, -16.0, 5.0, 3.0],
	["juncao_e6", 0, 540, -600, 16.0, 5.0, 3.0],
	["cidade_kyoto", 13, 264, -200, 14.0, 3.0, 0.0],
	["borda", 1, -800, -735, 7.0, 1.0, 7.5],
	["borda_terra", 9, -100, 490, 7.0, 1.2, 5.5],
	["reta", 0, -291, -682, 14.0, 3.0, 0.0],
	["fim_leste", 13, 938, -97, 12.0, 2.5, 0.0],
	["poste", 7, 735, 591, 12.0, 2.5, 0.0],
	["porto_desvio", 0, -911, 101, 24.0, 7.0, 0.0]]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	DirAccess.make_dir_recursive_absolute(pasta)
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var mapa := YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 1)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	cam.fov = 62.0
	add_child(cam)
	cam.current = true
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 1)
	if "--marcas" in args:
		_marcas()
	var e: Dictionary = FileAccess.open("res://maps/yamato/estradas.dat", FileAccess.READ).get_var()
	for v in PONTOS:
		if args.size() > 1 and args[1].begins_with("--so=") and not v[0] in args[1].split("=")[1].split(","):
			continue
		var alvo := Vector2(v[2], v[3])
		# a estrada é achada pelo lugar (os números mudam quando pedaços são unidos)
		var pts := PackedVector3Array()
		var perto := INF
		for est in e.estradas:
			for q in est.pts:
				var dd := Vector2(q.x, q.z).distance_to(alvo) + (0.0 if est.width > 10.5 or v[1] in [9, 10, 7, 1] else 3.0)
				if dd < perto:
					perto = dd
					pts = est.pts
		var k := 0
		for i in pts.size():
			if Vector2(pts[i].x, pts[i].z).distance_to(alvo) < Vector2(pts[k].x, pts[k].z).distance_to(alvo):
				k = i
		var i := k
		var s := 0.0
		var passo := -1 if v[4] > 0.0 else 1
		while i + passo >= 0 and i + passo < pts.size() and s < absf(v[4]):
			s += Vector2(pts[i].x - pts[i + passo].x, pts[i].z - pts[i + passo].z).length()
			i += passo
		var de := pts[i]
		var ate := pts[k]
		if ate.y < -20.0:
			ate.y += 50.0
		if de.y < -20.0:
			de.y += 50.0
		var lado := (ate - de).cross(Vector3.UP).normalized()
		cam.position = de + lado * float(v[6]) + Vector3.UP * float(v[5])
		cam.position.y = maxf(cam.position.y, mapa.height_at(cam.position.x, cam.position.z) + 0.8)
		cam.look_at(ate + Vector3.UP * 0.4)
		cam.reset_physics_interpolation()
		mapa.preload_around(cam.position)
		for q in 40:
			mapa.update_streaming(cam.position)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(pasta + "/%s.jpg" % v[0], 0.88)
	print("FOTO_ESTRADAS_FIM")
	get_tree().quit()

func _marcas() -> void:
	var lista = JSON.parse_string(FileAccess.get_file_as_string("user://estradas_problemas.json"))
	if lista == null:
		return
	var cores := {"DEGRAU": Color.RED, "QUINA": Color.YELLOW, "RELEVO": Color.GREEN, "OBSTACULO": Color.MAGENTA, "BURACO": Color.CYAN}
	for tipo in cores:
		var g: Array = lista.filter(func(x): return x[0] == tipo)
		if g.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var cx := BoxMesh.new()
		cx.size = Vector3(0.12, 0.9, 0.12)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = cores[tipo]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cx.material = mat
		mm.mesh = cx
		mm.instance_count = g.size()
		for i in g.size():
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(g[i][1], g[i][2] + 0.45, g[i][3])))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		add_child(mi)
