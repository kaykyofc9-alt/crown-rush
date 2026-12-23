extends Node3D
## Fotos aéreas de pontos do Yamatō (auditoria do mapa).
## Uso: godot --path . res://tests/foto_pontos_mapa.tscn -- <pasta> x,z[,alt[,fov]] [x,z...]
## Cada ponto vira <pasta>/p_<x>_<z>.png (oblíqua, de sudoeste) e <pasta>/t_<x>_<z>.png (de cima).
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		get_tree().quit(1)
		return
	var pasta: String = args[0]
	get_viewport().scaling_3d_scale = 1.0
	var mapa := YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 1)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	cam.far = 3000.0
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 1)
	for a in args.slice(1):
		var v := (a as String).split(",")
		var x := float(v[0])
		var z := float(v[1])
		var alt := float(v[2]) if v.size() > 2 else 70.0
		var fov := float(v[3]) if v.size() > 3 else 55.0
		var y := mapa.height_at(x, z) if mapa.has_method("height_at") else 20.0
		for modo in ["p", "t"]:
			var alvo := Vector3(x, y, z)
			if modo == "p":
				cam.position = alvo + Vector3(-alt * 0.55, alt * 0.75, alt * 0.55)
				cam.look_at(alvo)
			else:
				cam.position = alvo + Vector3(0, alt * 1.3, 0.01)
				cam.look_at(alvo, Vector3.FORWARD)
			cam.fov = fov
			mapa.preload_around(alvo)
			for quadro in 50:
				mapa.update_streaming(alvo)
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%d_%d.png" % [pasta, modo, int(x), int(z)])
			print("FOTO %s %d %d y=%.1f" % [modo, x, z, y])
	get_tree().quit()
