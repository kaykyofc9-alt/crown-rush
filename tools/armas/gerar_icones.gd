extends Node
## Ícones 2D das armas (mochila), fotografados dos modelos 3D com a mesma luz e enquadramento.
## Uso: godot --path . res://tools/armas/gerar_icones.tscn   → assets/ui/armas/<id>.png
const TAM := Vector2i(384, 224)

func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = TAM * 2
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var amb := WorldEnvironment.new()
	amb.environment = Environment.new()
	amb.environment.background_mode = Environment.BG_COLOR
	amb.environment.background_color = Color(0, 0, 0, 0)
	amb.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	amb.environment.ambient_light_color = Color(0.75, 0.8, 1.0)
	amb.environment.ambient_light_energy = 0.9
	vp.add_child(amb)
	for l in [[Vector3(-50, -30, 0), 2.6, Color(1, 0.96, 0.9)], [Vector3(20, 150, 0), 1.6, Color(0.6, 0.7, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		vp.add_child(d)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	for f in DirAccess.get_files_at("res://resources/weapons"):
		var w: WeaponData = load("res://resources/weapons/" + f.trim_suffix(".remap"))
		var m := WeaponModels.build(w)
		vp.add_child(m)
		var cx := AABB()
		var pri := true
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = m.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			cx = b if pri else cx.merge(b)
			pri = false
		# vista de lado (cano para a direita), um pouco de cima e de frente
		var c := cx.get_center()
		var dir := Vector3(-1.0, 0.3, 0.34).normalized()
		cam.look_at_from_position(c + dir * 3.0, c)
		var asp := float(TAM.x) / TAM.y
		var mx := 0.0
		var my := 0.0
		for i in 8:
			var q := cam.global_transform.affine_inverse() * cx.get_endpoint(i)
			mx = maxf(mx, absf(q.x))
			my = maxf(my, absf(q.y))
		cam.size = maxf(my * 2.0, mx * 2.0 / asp) * 1.04
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.resize(TAM.x, TAM.y, Image.INTERPOLATE_LANCZOS)
		img.fix_alpha_edges()
		img.save_png("res://assets/ui/armas/%s.png" % w.id)
		m.queue_free()
		await get_tree().process_frame
	print("ICONES_FIM")
	get_tree().quit()
