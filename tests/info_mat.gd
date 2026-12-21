extends SceneTree
func _init() -> void:
	var r: Node3D = load("res://assets/ghost/ghost.fbx").instantiate()
	var mi: MeshInstance3D = r.get_child(0)
	print("xf ", mi.global_transform if mi.is_inside_tree() else mi.transform, " root ", r.transform)
	var m: BaseMaterial3D = mi.mesh.surface_get_material(0)
	print(m.get_class(), " metal ", m.metallic, " rough ", m.roughness, " normal ", m.normal_enabled, " tex ", m.metallic_texture, m.roughness_texture, m.albedo_color)
	var a := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	print("verts ", vs.size(), " uv ", a[Mesh.ARRAY_TEX_UV] != null, " tangents ", a[Mesh.ARRAY_TANGENT] != null)
	quit()
