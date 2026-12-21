extends SceneTree
func _init() -> void:
	var cena: PackedScene = load(OS.get_cmdline_user_args()[0])
	var r := cena.instantiate()
	_dump(r, 0)
	quit()
func _dump(n: Node, d: int) -> void:
	var info := ""
	if n is MeshInstance3D:
		var m: Mesh = n.mesh
		var tris := 0
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			tris += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size()) / 3
			var mat := m.surface_get_material(s)
			if mat is StandardMaterial3D and mat.albedo_texture:
				info += " tex=%s" % mat.albedo_texture.get_size()
		info += " surf=%d tris=%d aabb=%s skin=%s" % [m.get_surface_count(), tris, n.get_aabb(), n.skin != null]
	if n is Skeleton3D:
		var ns := []
		for i in n.get_bone_count():
			ns.append(n.get_bone_name(i))
		info += " bones=%d %s" % [n.get_bone_count(), ns]
	if n is AnimationPlayer:
		info += " anims=%s" % [n.get_animation_list()]
	print("  ".repeat(d), n.name, " <", n.get_class(), ">", info)
	for c in n.get_children():
		_dump(c, d + 1)
