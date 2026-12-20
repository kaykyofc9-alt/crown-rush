class_name Toon
extends RefCounted
## Cache de materiais cartoon (poucos materiais = menos trocas de estado na GPU).

static var _cache := {}

static func mat(color: Color, emission := 0.0, rim := true) -> StandardMaterial3D:
	var key := "%s|%.2f|%s" % [color.to_html(), emission, rim]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	if rim:
		m.rim_enabled = true
		m.rim = 0.18
		m.rim_tint = 0.6
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_cache[key] = m
	return m

static func transparent(color: Color) -> StandardMaterial3D:
	var key := "T" + color.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	_cache[key] = m
	return m

## Esconde as malhas de um nó a partir de uma distância (corta draw calls).
static func set_range(node: Node, end: float) -> void:
	for c in node.get_children():
		if c is GeometryInstance3D:
			c.visibility_range_end = end
		set_range(c, end)

static func mesh_instance(mesh: Mesh, material: Material, parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi
