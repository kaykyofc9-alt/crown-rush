class_name DropShip
extends Node3D
## Aeronave de transporte que cruza a ilha. Os personagens saltam dela.
## Modelo próprio (gerado no Tripo pelo usuário e reduzido para 30 mil triângulos, cores por vértice),
## com fogo procedural nas duas turbinas e ronco de motor sintetizado.

signal finished

const MODELO := preload("res://assets/veiculos/aeronave.glb")
const MODELO_LOD := preload("res://assets/veiculos/aeronave_lod.glb")
const FOGO_SHADER := preload("res://scripts/world/fogo_turbina.gdshader")

## Medidas do modelo original (1 unidade ≈ comprimento da nave; frente = -X, turbinas em +X).
const ESCALA := 26.0
const ALTURA_MODELO := 0.331
const BOCAIS := [Vector3(0.47, 0.205, -0.108), Vector3(0.47, 0.205, 0.121)]
const RAIO_BOCAL := 0.045
const LOD_DIST := 240.0

var start_point := Vector3.ZERO
var end_point := Vector3.ZERO
var speed := 32.0
var progress := 0.0       # 0..1
var running := false
var _length := 1.0

static var _mat_casco: StandardMaterial3D
var _casco: Node3D
var _fogos: Array[Node3D] = []
var _halos: Array[MeshInstance3D] = []
var _som: AudioStreamPlayer3D
var _t := 0.0

func setup(from: Vector3, to: Vector3, p_speed: float) -> void:
	start_point = from
	end_point = to
	speed = p_speed
	_length = from.distance_to(to)
	global_position = from
	look_at(to, Vector3.UP)
	_build()
	running = true

func _build() -> void:
	# casco: girado para a frente do modelo (-X) olhar para -Z (frente do Node3D)
	_casco = Node3D.new()
	_casco.name = "Casco"
	_casco.rotation.y = -PI * 0.5
	_casco.scale = Vector3.ONE * ESCALA
	_casco.position.y = -ALTURA_MODELO * ESCALA * 0.5
	add_child(_casco)
	_casco.add_child(_instanciar(MODELO, 0.0, LOD_DIST))
	_casco.add_child(_instanciar(MODELO_LOD, LOD_DIST, 0.0))
	# fogo das turbinas (em coordenadas do casco, sai para +X = traseira)
	for b: Vector3 in BOCAIS:
		var bocal := Node3D.new()
		bocal.position = b
		_casco.add_child(bocal)
		_montar_fogo(bocal)
		_montar_fagulhas(_casco.transform * (b + Vector3(RAIO_BOCAL * 2.0, 0, 0)))
	# ronco do motor
	_som = AudioStreamPlayer3D.new()
	_som.stream = Sfx.stream("nave_motor")
	_som.bus = "Efeitos"
	_som.max_distance = 520.0
	_som.unit_size = 34.0
	_som.volume_db = -3.0
	_som.position = Vector3(0, 0, ESCALA * 0.4)
	add_child(_som)
	if _som.stream:
		_som.play()

func _instanciar(cena: PackedScene, de: float, ate: float) -> Node3D:
	var n := cena.instantiate() as Node3D
	if _mat_casco == null:
		_mat_casco = StandardMaterial3D.new()
		_mat_casco.vertex_color_use_as_albedo = true
		_mat_casco.vertex_color_is_srgb = true
		_mat_casco.roughness = 0.55
		_mat_casco.metallic = 0.25
		_mat_casco.rim_enabled = true
		_mat_casco.rim = 0.15
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.material_override = _mat_casco
		m.visibility_range_begin = de
		m.visibility_range_end = ate
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if de == 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

## Fogo realista: núcleo azul-branco curto + labareda laranja longa (shader aditivo com ruído
## rolando e cintilação) e halo de calor no bocal. Sem luz dinâmica.
func _montar_fogo(bocal: Node3D) -> void:
	var r := RAIO_BOCAL
	# [raio no bocal, raio na ponta, comprimento, intensidade, cor do núcleo, cor do meio, cor da ponta]
	var camadas := [
		[r * 1.05, r * 0.35, 0.30, 1.5, Color(1.0, 0.62, 0.22), Color(1.0, 0.36, 0.08), Color(0.7, 0.12, 0.03)],
		[r * 0.75, r * 0.12, 0.13, 2.4, Color(0.75, 0.86, 1.0), Color(0.55, 0.7, 1.0), Color(1.0, 0.6, 0.25)],
	]
	for c: Array in camadas:
		var cil := CylinderMesh.new()
		cil.top_radius = c[0]
		cil.bottom_radius = c[1]
		cil.height = c[2]
		cil.radial_segments = 12
		cil.rings = 6
		cil.cap_top = false
		cil.cap_bottom = false
		var mat := ShaderMaterial.new()
		mat.shader = FOGO_SHADER
		mat.set_shader_parameter("intensidade", c[3])
		mat.set_shader_parameter("cor_nucleo", c[4])
		mat.set_shader_parameter("cor_meio", c[5])
		mat.set_shader_parameter("cor_ponta", c[6])
		mat.set_shader_parameter("altura", c[2])
		# pivô no bocal: o "pulso" do empuxo estica a chama para trás sem descolar do bocal
		var piv := Node3D.new()
		bocal.add_child(piv)
		var mi := MeshInstance3D.new()
		mi.mesh = cil
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# topo (+Y, boca larga) no bocal; corpo apontando para +X (para trás)
		mi.rotation.z = PI * 0.5
		mi.position = Vector3(float(c[2]) * 0.5, 0, 0)
		piv.add_child(mi)
		_fogos.append(piv)
	# halo de calor no bocal (sempre de frente para a câmera)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r * 4.2
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.billboard_keep_scale = true
	hm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hm.albedo_color = Color(1.0, 0.7, 0.3, 0.4)
	hm.albedo_texture = _textura_radial()
	var halo := MeshInstance3D.new()
	halo.mesh = q
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = Vector3(0.012, 0, 0)
	bocal.add_child(halo)
	_halos.append(halo)

## Poucas fagulhas que ficam no mundo (viram rastro atrás da nave). Fora do casco escalado.
func _montar_fagulhas(pos_local: Vector3) -> void:
	var fag := CPUParticles3D.new()
	fag.amount = 10
	fag.lifetime = 0.55
	fag.local_coords = false
	fag.direction = Vector3(0, 0, 1)
	fag.spread = 10.0
	fag.initial_velocity_min = 8.0
	fag.initial_velocity_max = 16.0
	fag.gravity = Vector3(0, -3, 0)
	fag.scale_amount_min = 0.12
	fag.scale_amount_max = 0.25
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.5, 1.0))
	g.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	fag.color_ramp = g
	var fq := QuadMesh.new()
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = _textura_radial()
	fq.material = fm
	fag.mesh = fq
	fag.position = pos_local
	add_child(fag)

static var _radial: GradientTexture2D
static func _textura_radial() -> GradientTexture2D:
	if _radial == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_radial = GradientTexture2D.new()
		_radial.gradient = g
		_radial.fill = GradientTexture2D.FILL_RADIAL
		_radial.fill_from = Vector2(0.5, 0.5)
		_radial.fill_to = Vector2(1.0, 0.5)
		_radial.width = 64
		_radial.height = 64
	return _radial

func drop_position() -> Vector3:
	return global_position + Vector3(0, -4.5, 0)

func _process(delta: float) -> void:
	_t += delta
	# pulso do empuxo (a cintilação fina fica no shader)
	for k in _fogos.size():
		_fogos[k].scale = Vector3(1.0 + 0.07 * sin(_t * 23.0 + k * 1.7) + 0.04 * sin(_t * 41.0 + k), 1.0, 1.0)
	for k in _halos.size():
		_halos[k].scale = Vector3.ONE * (0.92 + 0.1 * sin(_t * 31.0 + k * 2.3))
	# leve balanço da nave no ar
	if _casco:
		_casco.rotation.x = 0.02 * sin(_t * 0.9)
		_casco.position.y = -ALTURA_MODELO * ESCALA * 0.5 + 0.35 * sin(_t * 1.3)
	if not running:
		return
	progress = minf(progress + speed * delta / _length, 1.0)
	global_position = start_point.lerp(end_point, progress)
	if progress >= 1.0:
		running = false
		finished.emit()
		var tw := create_tween()
		tw.tween_property(self, "global_position", end_point + (end_point - start_point).normalized() * 250.0, 8.0)
		tw.tween_callback(queue_free)
