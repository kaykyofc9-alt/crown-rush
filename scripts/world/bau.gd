class_name Bau
extends Node3D
## Baú de loot: brilha e faz um som de longe; ao abrir, a tampa levanta, sai uma chuva de
## faíscas douradas e o loot (arma melhor, munição e um item) pula para fora.

const ALCANCE := 120.0
static var _base: ArrayMesh
static var _tampa: ArrayMesh
static var _mat_brilho: StandardMaterial3D

var aberto := false
var _pivo_tampa: Node3D
var _halo: MeshInstance3D
var _t := 0.0
var _som := 0.0

func _ready() -> void:
	_t = randf() * 10.0
	_som = randf() * 3.0
	_montar()

func _montar() -> void:
	if _base == null:
		_criar_malhas()
	var mb := MeshInstance3D.new()
	mb.mesh = _base
	mb.material_override = LootPickup.material_item()
	add_child(mb)
	_pivo_tampa = Node3D.new()
	_pivo_tampa.position = Vector3(0, 0.46, -0.28)
	add_child(_pivo_tampa)
	var mt := MeshInstance3D.new()
	mt.mesh = _tampa
	mt.material_override = LootPickup.material_item()
	mt.position = Vector3(0, 0, 0.28)
	_pivo_tampa.add_child(mt)
	# brilho dourado em volta (aparece de longe e pulsa)
	var halo := QuadMesh.new()
	halo.size = Vector2(1.6, 1.3)
	_halo = MeshInstance3D.new()
	_halo.mesh = halo
	if _mat_brilho == null:
		_mat_brilho = StandardMaterial3D.new()
		_mat_brilho.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_brilho.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_brilho.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat_brilho.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_mat_brilho.albedo_texture = _textura_brilho()
		_mat_brilho.albedo_color = Color(1.0, 0.8, 0.3, 0.8)
	_halo.material_override = _mat_brilho
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.position.y = 0.45
	add_child(_halo)
	Toon.set_range(self, ALCANCE)

static func _textura_brilho() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

static func _criar_malhas() -> void:
	var madeira := Color(0.55, 0.32, 0.15)
	var escura := Color(0.36, 0.2, 0.09)
	var ouro := Color(1.0, 0.78, 0.2)
	var j := LootPickup._Junta.new()
	var bx := func(jj: LootPickup._Junta, c: Vector3, t: Vector3, cor: Color) -> void:
		var b := BoxMesh.new()
		b.size = t
		jj.add(b, cor, Transform3D(Basis(), c))
	bx.call(j, Vector3(0, 0.24, 0), Vector3(0.9, 0.44, 0.56), madeira)
	for z in [-0.29, 0.29]:
		for y in [0.1, 0.38]:
			bx.call(j, Vector3(0, y, z), Vector3(0.92, 0.04, 0.02), escura)   # tábuas
	for x in [-0.38, 0.0, 0.38]:
		bx.call(j, Vector3(x, 0.24, 0), Vector3(0.07, 0.46, 0.58), ouro)      # cintas
	bx.call(j, Vector3(0, 0.02, 0), Vector3(0.94, 0.05, 0.6), escura)
	_base = j.st.commit()
	var k := LootPickup._Junta.new()
	bx.call(k, Vector3(0, 0.08, 0), Vector3(0.92, 0.16, 0.58), madeira)
	var arco := CylinderMesh.new()
	arco.top_radius = 0.29
	arco.bottom_radius = 0.29
	arco.height = 0.92
	arco.radial_segments = 12
	k.add(arco, madeira.lightened(0.05), Transform3D(Basis(Vector3.BACK, PI * 0.5).scaled(Vector3(1, 1, 0.5)), Vector3(0, 0.16, 0)))
	for x in [-0.38, 0.0, 0.38]:
		bx.call(k, Vector3(x, 0.2, 0), Vector3(0.075, 0.26, 0.6), ouro)
	bx.call(k, Vector3(0, 0.02, 0.3), Vector3(0.14, 0.16, 0.05), ouro)          # fechadura
	bx.call(k, Vector3(0, 0.0, 0.33), Vector3(0.05, 0.06, 0.02), escura)
	_tampa = k.st.commit()

## Anima o brilho (chamado pela partida só para baús perto da câmera).
func animar(delta: float, cam: Vector3) -> void:
	if aberto:
		return
	_t += delta
	var pulso := 0.75 + 0.25 * sin(_t * 3.0)
	_halo.scale = Vector3.ONE * pulso
	_pivo_tampa.rotation.x = -absf(sin(_t * 2.2)) * 0.03
	_som -= delta
	if _som <= 0.0:
		_som = 2.6
		if global_position.distance_squared_to(cam) < 18.0 * 18.0:
			Sfx.play_at("bau_brilho", global_position + Vector3.UP * 0.5, -12.0)

## Abre o baú (uma vez). A partida espalha o loot.
func abrir() -> bool:
	if aberto:
		return false
	aberto = true
	_halo.visible = false
	var tw := create_tween()
	tw.tween_property(_pivo_tampa, "rotation:x", -0.25, 0.08)
	tw.tween_property(_pivo_tampa, "rotation:x", -1.95, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play_at("bau_abrir", global_position + Vector3.UP * 0.5, -2.0)
	return true
