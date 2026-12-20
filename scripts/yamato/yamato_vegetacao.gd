class_name YamatoVegetacao
extends Node3D
## Vegetação do Yamatō em dois níveis:
##  - LONGE: um MultiMesh por espécie em cada área de 500 m (malha de ~30–80 triângulos).
##  - PERTO: células de 125 m em volta da câmera ganham MultiMesh com a malha detalhada e
##    colisão nos troncos; as mesmas árvores somem do MultiMesh de longe (escala zero).
const L := preload("res://scripts/yamato/yamato_layout.gd")
const Veg := preload("res://scripts/yamato/vegetacao_yamato.gd")
const AREA := 500.0
const AREAS := 8
const CELULA := 125.0
const CELULAS := 32
## Raio do detalhe (m) e alcance máximo da vegetação distante, por qualidade (Baixo..Ultra).
const RAIO_PERTO := [75.0, 110.0, 150.0, 200.0]
const ALCANCE_LONGE := [650.0, 1000.0, 1400.0, 2000.0]
## Fração da vegetação mantida por qualidade (Baixo reduz arbustos e pedras pequenas).
const DENSIDADE := [0.6, 0.85, 1.0, 1.0]

var quality := 1
var _dados := {}             # especie -> PackedFloat32Array
var _malha_perto := {}
var _malha_longe := {}
var _mat_tronco: ShaderMaterial
var _mat_folhas: ShaderMaterial
var _longe := {}             # Vector2i(area) -> {especie: MultiMesh}
var _cel := {}               # Vector2i(célula) -> [[especie, área, índice_no_mm, Transform3D, tom], ...]
var _ativas := {}            # Vector2i(célula) -> Node3D
var _timer := 0.0

func setup(dir: String, p_quality: int, extra := {}) -> void:
	quality = p_quality
	_dados = FileAccess.open(dir + "vegetacao.dat", FileAccess.READ).get_var()
	for e in extra:
		if _dados.has(e):
			_dados[e].append_array(extra[e])
	var sh := load("res://shaders/yamato_folhagem.gdshader")
	_mat_tronco = ShaderMaterial.new()
	_mat_tronco.shader = sh
	_mat_tronco.set_shader_parameter("balanca", false)
	_mat_tronco.set_shader_parameter("translucidez", 0.0)
	_mat_tronco.set_shader_parameter("brilho_proprio", 0.08)
	_mat_folhas = ShaderMaterial.new()
	_mat_folhas.shader = sh
	_mat_folhas.set_shader_parameter("vento", 0.0 if quality == 0 else 1.0)
	for e in Veg.ESPECIES:
		_malha_perto[e] = load(dir + "veg/%s_perto.res" % e)
		_malha_longe[e] = load(dir + "veg/%s_longe.res" % e)
		for m: Mesh in [_malha_perto[e], _malha_longe[e]]:
			for s in m.get_surface_count():
				m.surface_set_material(s, _material(m, s))
	_montar_longe()

func _material(m: Mesh, s: int) -> Material:
	return _mat_folhas if m.surface_get_name(s) == "folhas" else _mat_tronco

func _tom(especie: String, t: float) -> Color:
	var d := (t - 0.5) * 0.22
	match especie:
		"sakura": return Color(0.5 + d * 0.2, 0.5 + d * 0.6, 0.5 + d * 0.5, t)
		"pedra": return Color(0.5 + d * 0.3, 0.5 + d * 0.3, 0.5 + d * 0.3, t)
	return Color(0.5 + d * 0.9, 0.5 + d * 0.4, 0.5 - d * 0.3, t)

func _montar_longe() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var por_area := {}
	for e in _dados:
		var arr: PackedFloat32Array = _dados[e]
		for i in range(0, arr.size(), 6):
			if e in ["arbusto", "pedra"] and rng.randf() > DENSIDADE[quality]:
				continue
			var pos := Vector3(arr[i], arr[i + 1], arr[i + 2])
			var esc := arr[i + 4]
			var xf := Transform3D(Basis(Vector3.UP, arr[i + 3]).scaled(Vector3.ONE * esc), pos)
			var a := Vector2i(clampi(int((pos.x + L.MAP_SIZE * 0.5) / AREA), 0, AREAS - 1),
				clampi(int((pos.z + L.MAP_SIZE * 0.5) / AREA), 0, AREAS - 1))
			if not por_area.has(a):
				por_area[a] = {}
			if not por_area[a].has(e):
				por_area[a][e] = []
			por_area[a][e].append([xf, _tom(e, arr[i + 5])])
	for a in por_area:
		_longe[a] = {}
		for e in por_area[a]:
			var lista: Array = por_area[a][e]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = _malha_longe[e]
			mm.instance_count = lista.size()
			for i in lista.size():
				mm.set_instance_transform(i, lista[i][0])
				mm.set_instance_custom_data(i, lista[i][1])
				var xf: Transform3D = lista[i][0]
				var c := Vector2i(clampi(int((xf.origin.x + L.MAP_SIZE * 0.5) / CELULA), 0, CELULAS - 1),
					clampi(int((xf.origin.z + L.MAP_SIZE * 0.5) / CELULA), 0, CELULAS - 1))
				if not _cel.has(c):
					_cel[c] = []
				_cel[c].append([e, a, i, xf, lista[i][1]])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.name = "Longe_%s_%d_%d" % [e, a.x, a.y]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = ALCANCE_LONGE[quality]
			mmi.visibility_range_end_margin = 60.0
			add_child(mmi)
			_longe[a][e] = mm

func update_streaming(cam: Vector3, high: bool) -> void:
	_timer -= get_process_delta_time()
	if _timer > 0.0:
		return
	_timer = 0.25
	var raio: float = RAIO_PERTO[quality]
	var quer := {}
	if not high:
		var c0 := Vector2i(int((cam.x - raio + L.MAP_SIZE * 0.5) / CELULA), int((cam.z - raio + L.MAP_SIZE * 0.5) / CELULA))
		var c1 := Vector2i(int((cam.x + raio + L.MAP_SIZE * 0.5) / CELULA), int((cam.z + raio + L.MAP_SIZE * 0.5) / CELULA))
		for cz in range(maxi(c0.y, 0), mini(c1.y, CELULAS - 1) + 1):
			for cx in range(maxi(c0.x, 0), mini(c1.x, CELULAS - 1) + 1):
				var rect := Rect2(-L.MAP_SIZE * 0.5 + cx * CELULA, -L.MAP_SIZE * 0.5 + cz * CELULA, CELULA, CELULA)
				var p := Vector2(cam.x, cam.z)
				var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
				if p.distance_to(q) < raio:
					quer[Vector2i(cx, cz)] = true
	for c in _ativas.keys():
		if not quer.has(c):
			_desativar(c)
	for c in quer:
		if not _ativas.has(c) and _cel.has(c):
			_ativar(c)

func _ativar(c: Vector2i) -> void:
	var no := Node3D.new()
	no.name = "Cel_%d_%d" % [c.x, c.y]
	add_child(no)
	_ativas[c] = no
	var por_esp := {}
	var corpo := StaticBody3D.new()
	corpo.collision_layer = 1
	no.add_child(corpo)
	for item in _cel[c]:
		var e: String = item[0]
		var mm: MultiMesh = _longe[item[1]][e]
		mm.set_instance_transform(item[2], Transform3D(Basis().scaled(Vector3.ZERO), item[3].origin))
		if not por_esp.has(e):
			por_esp[e] = []
		por_esp[e].append(item)
		var r := Veg.raio_tronco(e)
		if r > 0.0:
			var xf: Transform3D = item[3]
			var esc := xf.basis.get_scale().x
			var cs := CollisionShape3D.new()
			if e == "pedra":
				var sp := SphereShape3D.new()
				sp.radius = r * esc
				cs.shape = sp
				cs.position = xf.origin + Vector3(0, 0.4 * esc, 0)
			else:
				var cyl := CylinderShape3D.new()
				cyl.radius = r * esc
				cyl.height = 4.0 * esc
				cs.shape = cyl
				cs.position = xf.origin + Vector3(0, 2.0 * esc, 0)
			corpo.add_child(cs)
	for e in por_esp:
		var lista: Array = por_esp[e]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _malha_perto[e]
		mm.instance_count = lista.size()
		for i in lista.size():
			mm.set_instance_transform(i, lista[i][3])
			mm.set_instance_custom_data(i, lista[i][4])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.add_child(mmi)

func _desativar(c: Vector2i) -> void:
	for item in _cel[c]:
		var mm: MultiMesh = _longe[item[1]][item[0]]
		mm.set_instance_transform(item[2], item[3])
	_ativas[c].queue_free()
	_ativas.erase(c)
