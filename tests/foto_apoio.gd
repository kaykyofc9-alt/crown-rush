extends Node3D
## Fotos de construções num ponto do mapa, no chão, para conferir se estão apoiadas.
## Uso: godot --path . res://tests/foto_apoio.tscn -- <pasta> nome,x,z[,dist,rumo,altura] ...
## rumo: para onde a câmera olha (graus, 0 = norte, como na bússola). dist 0 = câmera no ponto.
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	DirAccess.make_dir_recursive_absolute(pasta)
	get_viewport().scaling_3d_scale = 1.0
	var mapa := YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 1)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	cam.fov = 70.0
	cam.far = 3000.0
	add_child(cam)
	cam.current = true
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 1)
	for a in args.slice(1):
		var v := a.split(",")
		if v.size() < 3:
			continue
		var p := Vector3(float(v[1]), 0, float(v[2]))
		var dist := float(v[3]) if v.size() > 3 else 24.0
		var rumo := deg_to_rad(float(v[4]) if v.size() > 4 else 45.0)
		var alt := float(v[5]) if v.size() > 5 else 2.2
		var f := Vector3(sin(rumo), 0, -cos(rumo))
		p.y = mapa.height_at(p.x, p.z)
		var o := p - f * dist
		o.y = maxf(mapa.height_at(o.x, o.z), p.y) + alt
		cam.global_position = o
		if dist > 0.0:
			cam.look_at(p + Vector3.UP * 3.0)
		else:
			cam.rotation = Vector3(deg_to_rad(8.0), -rumo, 0)
		mapa.preload_around(o)
		for k in 25:
			mapa.update_streaming(o)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(pasta.path_join(v[0] + ".jpg"), 0.88)
	print("FOTO_FIM")
	get_tree().quit()
