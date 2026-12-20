class_name IslandBuilder
extends Node3D
## Gera a Ilha da Coroa por código: terreno, vilas, árvores, pedras e pontos de loot.
## Colisores são simplificados (trimesh do terreno, caixas e cilindros).

const VILLAGES := [
	{"name": "Praça da Coroa", "pos": Vector2(0, 0), "radius": 40.0},
	{"name": "Vila Pirulito", "pos": Vector2(-150, -95), "radius": 34.0},
	{"name": "Porto Bolha", "pos": Vector2(150, -120), "radius": 34.0},
	{"name": "Morro do Trovão", "pos": Vector2(-120, 140), "radius": 30.0},
	{"name": "Campo Confete", "pos": Vector2(155, 115), "radius": 34.0},
]
const HOUSE_COLORS := [Color(1, 0.62, 0.72), Color(0.6, 0.85, 1), Color(1, 0.9, 0.5), Color(0.7, 1, 0.7), Color(0.85, 0.7, 1), Color(1, 0.75, 0.5)]
const ROOF_COLORS := [Color(0.9, 0.25, 0.3), Color(0.25, 0.45, 0.95), Color(0.55, 0.3, 0.85), Color(0.15, 0.65, 0.5)]

var rules: MatchConfig
var grid := 100
var cell := 6.0
var half := 300.0
var heights := PackedFloat32Array()
var loot_points: Array[Vector3] = []
var village_info: Array = []
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()

func build(p_rules: MatchConfig, seed_value: int, quality: int) -> void:
	rules = p_rules
	half = rules.map_size * 0.5
	cell = rules.map_size / grid
	_rng.seed = seed_value
	_noise.seed = seed_value
	_noise.frequency = 0.008
	_noise.fractal_octaves = 3
	_compute_heights()
	_build_terrain()
	_build_water()
	for v in VILLAGES:
		_build_village(v)
	_build_trees(rules.tree_count if quality > 0 else int(rules.tree_count * 0.6))
	_build_rocks(rules.rock_count)
	_wild_loot(rules.loot_wild)

# ---------------------------------------------------------------- altura
func _raw_height(x: float, z: float) -> float:
	var r := Vector2(x, z).length() / rules.island_radius
	var land := 1.0 - smoothstep(0.72, 1.05, r)
	var n := _noise.get_noise_2d(x, z) * 0.5 + 0.5
	var h := lerpf(-7.0, 3.0 + n * 15.0, land)
	# Morro alto com a vila no topo.
	var hill := Vector2(x + 120.0, z - 140.0).length()
	h += 16.0 * exp(-hill * hill / (2.0 * 55.0 * 55.0)) * land
	for v in VILLAGES:
		var p: Vector2 = v.pos
		var d := Vector2(x, z).distance_to(p)
		var rad: float = v.radius
		var w := 1.0 - smoothstep(rad, rad + 18.0, d)
		if w > 0.0:
			h = lerpf(h, _village_base(v), w)
	return h

func _village_base(v: Dictionary) -> float:
	var p: Vector2 = v.pos
	if v.name == "Morro do Trovão":
		return 21.0
	var n := _noise.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	return maxf(3.0 + n * 6.0, 3.5)

func _compute_heights() -> void:
	heights.resize((grid + 1) * (grid + 1))
	for j in grid + 1:
		for i in grid + 1:
			heights[j * (grid + 1) + i] = _raw_height(-half + i * cell, -half + j * cell)

## Altura do terreno em (x, z), interpolada da grade (igual ao colisor).
func height_at(x: float, z: float) -> float:
	var fx := clampf((x + half) / cell, 0.0, grid - 0.001)
	var fz := clampf((z + half) / cell, 0.0, grid - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var w := grid + 1
	var h00 := heights[j * w + i]
	var h10 := heights[j * w + i + 1]
	var h01 := heights[(j + 1) * w + i]
	var h11 := heights[(j + 1) * w + i + 1]
	# Mesma diagonal dos triângulos do terreno.
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

func is_land(x: float, z: float) -> bool:
	return height_at(x, z) > 1.2

func random_land_point(rng: RandomNumberGenerator, max_r := 230.0) -> Vector3:
	for k in 40:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * max_r
		var x := cos(a) * r
		var z := sin(a) * r
		if is_land(x, z):
			return Vector3(x, height_at(x, z), z)
	return Vector3(0, height_at(0, 0), 0)

# ---------------------------------------------------------------- terreno
func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := grid + 1
	for j in w:
		for i in w:
			var x := -half + i * cell
			var z := -half + j * cell
			var h := heights[j * w + i]
			st.set_color(_ground_color(x, z, h))
			st.add_vertex(Vector3(x, h, z))
	for j in grid:
		for i in grid:
			var a := j * w + i
			var b := a + 1
			var c := a + w
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	mi.material_override = m
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _ground_color(x: float, z: float, h: float) -> Color:
	var n := _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5
	if h < 0.6:
		return Color(0.95, 0.82, 0.5)
	if h < 1.8:
		return Color(0.97, 0.85, 0.55)
	for v in VILLAGES:
		var p: Vector2 = v.pos
		if Vector2(x, z).distance_to(p) < v.radius - 4.0:
			return Color(0.93, 0.86, 0.7).lerp(Color(0.85, 0.78, 0.62), n)
	var grass := Color(0.36, 0.82, 0.43).lerp(Color(0.5, 0.88, 0.38), n)
	if h > 22.0:
		grass = grass.lerp(Color(0.62, 0.6, 0.66), 0.5)
	return grass

func _build_water() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(2600, 2600)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.24, 0.78, 0.94)
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = Color(0.1, 0.4, 0.55)
	m.emission_energy_multiplier = 0.4
	var mi := Toon.mesh_instance(p, m, self, Vector3(0, 0.0, 0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------------------------------------------------------------- vilas
func _static_box(size: Vector3, pos: Vector3, rot_y: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	body.position = pos
	body.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	add_child(body)

func _build_village(v: Dictionary) -> void:
	var c: Vector2 = v.pos
	var base := _village_base(v)
	var rad: float = v.radius
	village_info.append({"name": v.name, "pos": Vector3(c.x, base, c.y), "radius": rad})
	var count := 6 + _rng.randi_range(0, 2)
	for k in count:
		var a := TAU * k / count + _rng.randf_range(-0.2, 0.2)
		var r := rad * _rng.randf_range(0.45, 0.75)
		var pos := Vector3(c.x + cos(a) * r, base, c.y + sin(a) * r)
		_house(pos, -a + PI * 0.5)
		# Loot na "porta" (lado virado para a praça).
		var door := pos.lerp(Vector3(c.x, base, c.y), 0.32)
		loot_points.append(Vector3(door.x, base, door.z))
	# Barracas abertas com loot embaixo e caixotes como cobertura.
	for k in 3:
		var a2 := _rng.randf() * TAU
		var r2 := rad * _rng.randf_range(0.1, 0.3)
		var sp := Vector3(c.x + cos(a2) * r2, base, c.y + sin(a2) * r2)
		_stall(sp)
		loot_points.append(sp)
	for k in 6:
		var a3 := _rng.randf() * TAU
		var r3 := rad * _rng.randf_range(0.2, 0.9)
		var cp := Vector3(c.x + cos(a3) * r3, base, c.y + sin(a3) * r3)
		_crate(cp)
	while loot_points.size() < VILLAGES.size() * rules.loot_per_village and _count_near(c) < rules.loot_per_village:
		var a4 := _rng.randf() * TAU
		var r4 := rad * sqrt(_rng.randf())
		loot_points.append(Vector3(c.x + cos(a4) * r4, base, c.y + sin(a4) * r4))

func _count_near(c: Vector2) -> int:
	var n := 0
	for p in loot_points:
		if Vector2(p.x, p.z).distance_to(c) < 50.0:
			n += 1
	return n

func _house(pos: Vector3, rot_y: float) -> void:
	var w := _rng.randf_range(6.0, 8.5)
	var d := _rng.randf_range(6.0, 8.0)
	var h := _rng.randf_range(3.6, 4.8)
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	add_child(root)
	var wall := BoxMesh.new()
	wall.size = Vector3(w, h, d)
	Toon.mesh_instance(wall, Toon.mat(HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()]), root, Vector3(0, h * 0.5, 0))
	var roof := PrismMesh.new()
	roof.size = Vector3(w + 0.8, 2.0, d + 0.8)
	Toon.mesh_instance(roof, Toon.mat(ROOF_COLORS[_rng.randi() % ROOF_COLORS.size()]), root, Vector3(0, h + 1.0, 0))
	var door := BoxMesh.new()
	door.size = Vector3(1.3, 2.2, 0.1)
	var dm := Toon.mesh_instance(door, Toon.mat(Color(0.55, 0.35, 0.25)), root, Vector3(0, 1.1, d * 0.5 + 0.03))
	dm.visibility_range_end = 110.0
	var win := BoxMesh.new()
	win.size = Vector3(1.1, 1.0, 0.1)
	var glass := Toon.mat(Color(0.7, 0.92, 1.0), 0.3, false)
	for x in [-w * 0.3, w * 0.3]:
		var wm := Toon.mesh_instance(win, glass, root, Vector3(x, h * 0.6, d * 0.5 + 0.03))
		wm.visibility_range_end = 90.0
	_static_box(Vector3(w, h, d), pos + Vector3(0, h * 0.5, 0), rot_y)

func _stall(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = _rng.randf() * TAU
	add_child(root)
	var post := CylinderMesh.new()
	post.top_radius = 0.1
	post.bottom_radius = 0.1
	post.height = 2.6
	var wood := Toon.mat(Color(0.75, 0.52, 0.32))
	for x in [-1.4, 1.4]:
		for z in [-1.4, 1.4]:
			Toon.mesh_instance(post, wood, root, Vector3(x, 1.3, z))
	var top := BoxMesh.new()
	top.size = Vector3(3.6, 0.25, 3.6)
	Toon.mesh_instance(top, Toon.mat(HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()].darkened(0.1)), root, Vector3(0, 2.7, 0))

func _crate(pos: Vector3) -> void:
	var s := _rng.randf_range(1.0, 1.5)
	var b := BoxMesh.new()
	b.size = Vector3(s, s, s)
	var rot := _rng.randf() * TAU
	var mi := Toon.mesh_instance(b, Toon.mat(Color(0.85, 0.6, 0.35)), self, pos + Vector3(0, s * 0.5, 0))
	mi.rotation.y = rot
	mi.visibility_range_end = 160.0
	_static_box(Vector3(s, s, s), pos + Vector3(0, s * 0.5, 0), rot)

func _near_village(x: float, z: float, margin: float) -> bool:
	for v in VILLAGES:
		var p: Vector2 = v.pos
		if Vector2(x, z).distance_to(p) < v.radius + margin:
			return true
	return false

# ---------------------------------------------------------------- vegetação
func _instanced_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.rim_enabled = true
	m.rim = 0.15
	return m

func _build_trees(count: int) -> void:
	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.use_colors = true
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.32
	trunk.height = 3.0
	trunk.radial_segments = 6
	trunk_mm.mesh = trunk
	var crown_mm := MultiMesh.new()
	crown_mm.transform_format = MultiMesh.TRANSFORM_3D
	crown_mm.use_colors = true
	var crown := SphereMesh.new()
	crown.radius = 1.8
	crown.height = 3.2
	crown.radial_segments = 10
	crown.rings = 6
	crown_mm.mesh = crown
	var spots: Array[Transform3D] = []
	var tries := 0
	while spots.size() < count and tries < count * 10:
		tries += 1
		var x := _rng.randf_range(-half, half)
		var z := _rng.randf_range(-half, half)
		var h := height_at(x, z)
		if h < 2.2 or _near_village(x, z, 6.0):
			continue
		var s := _rng.randf_range(0.8, 1.35)
		spots.append(Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(x, h, z)))
	trunk_mm.instance_count = spots.size()
	crown_mm.instance_count = spots.size()
	var greens := [Color(0.2, 0.7, 0.35), Color(0.35, 0.8, 0.3), Color(0.15, 0.6, 0.45), Color(0.95, 0.55, 0.7), Color(0.55, 0.85, 0.25)]
	for i in spots.size():
		var t := spots[i]
		var s := t.basis.get_scale().x
		trunk_mm.set_instance_transform(i, Transform3D(t.basis, t.origin + Vector3(0, 1.5 * s, 0)))
		trunk_mm.set_instance_color(i, Color(0.55, 0.36, 0.22))
		crown_mm.set_instance_transform(i, Transform3D(t.basis, t.origin + Vector3(0, 4.2 * s, 0)))
		crown_mm.set_instance_color(i, greens[_rng.randi() % greens.size()] if _rng.randf() > 0.08 else greens[3])
		var body := StaticBody3D.new()
		body.collision_layer = Actor.LAYER_WORLD
		body.position = t.origin + Vector3(0, 1.8 * s, 0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.35 * s
		cyl.height = 3.6 * s
		cs.shape = cyl
		body.add_child(cs)
		add_child(body)
	var mat := _instanced_material()
	for mm in [trunk_mm, crown_mm]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		add_child(mmi)

func _build_rocks(count: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 1.4
	rock.radial_segments = 7
	rock.rings = 4
	mm.mesh = rock
	var list: Array[Transform3D] = []
	var tries := 0
	while list.size() < count and tries < count * 10:
		tries += 1
		var x := _rng.randf_range(-half, half)
		var z := _rng.randf_range(-half, half)
		var h := height_at(x, z)
		if h < 1.5 or _near_village(x, z, 4.0):
			continue
		var s := _rng.randf_range(0.8, 2.2)
		var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.8, s))
		list.append(Transform3D(b, Vector3(x, h + 0.2 * s, z)))
		var body := StaticBody3D.new()
		body.collision_layer = Actor.LAYER_WORLD
		body.position = Vector3(x, h + 0.2 * s, z)
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 0.85 * s
		cs.shape = sp
		body.add_child(cs)
		add_child(body)
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
		mm.set_instance_color(i, Color(0.62, 0.62, 0.7).lerp(Color(0.75, 0.7, 0.8), _rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _instanced_material()
	add_child(mmi)

func _wild_loot(count: int) -> void:
	for k in count:
		var p := random_land_point(_rng, 240.0)
		if not _near_village(p.x, p.z, 0.0):
			loot_points.append(p)

## Nome da região mais próxima (para o HUD).
func region_name(pos: Vector3) -> String:
	for v in village_info:
		var p: Vector3 = v.pos
		if Vector2(pos.x, pos.z).distance_to(Vector2(p.x, p.z)) < v.radius + 25.0:
			return v.name
	return "Ilha da Coroa"
