class_name WaterEffectsPool
extends Node3D
## Todos os respingos, bolhas, anéis e rastros da água: dois MultiMesh (duas chamadas de
## desenho no total). As partículas são reaproveitadas em rodízio e animadas no shader; a CPU
## só escreve quando uma nasce. Sem corpos físicos, sem luzes.

const GOTAS := [140, 260, 380, 480]     # por qualidade
const ANEIS := [36, 64, 90, 110]
var _gotas: MultiMesh
var _aneis: MultiMesh
var _mg: ShaderMaterial
var _ma: ShaderMaterial
var _pg := 0
var _pa := 0
var _q := 1
var _man: WaterManager
var nascidas := 0                        # para os testes

func setup(man: WaterManager, qualidade: int, ruido: Texture2D) -> void:
	_man = man
	_q = clampi(qualidade, 0, 3)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_mg = ShaderMaterial.new()
	_mg.shader = load("res://shaders/agua_gotas.gdshader")
	_mg.render_priority = 2
	_gotas = _criar(quad, _mg, GOTAS[_q])
	var chao := PlaneMesh.new()
	chao.size = Vector2(2, 2)
	_ma = ShaderMaterial.new()
	_ma.shader = load("res://shaders/agua_anel.gdshader")
	_ma.set_shader_parameter("ruido", ruido)
	_ma.render_priority = 1
	_aneis = _criar(chao, _ma, ANEIS[_q])

func _criar(malha: Mesh, mat: Material, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = malha
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -500, 0)))
		mm.set_instance_custom_data(i, Color(0, 0, 0, -100.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	add_child(mi)
	return mm

func atualizar(tempo: float, luz: Color) -> void:
	_mg.set_shader_parameter("tempo", tempo)
	_ma.set_shader_parameter("tempo", tempo)
	_mg.set_shader_parameter("luz", luz)
	_ma.set_shader_parameter("luz", luz)

func particula(pos: Vector3, v: Vector3, tam: float, dura: float, cor: Color, tipo: float, atraso := 0.0) -> void:
	var i := _pg
	_pg = (_pg + 1) % _gotas.instance_count
	nascidas += 1
	_gotas.set_instance_transform(i, Transform3D(Basis(Vector3(tam, 0, 0), Vector3(0, dura, 0), Vector3(0, 0, 1)), pos))
	_gotas.set_instance_color(i, Color(cor.r, cor.g, cor.b, tipo))
	_gotas.set_instance_custom_data(i, Color(v.x, v.y, v.z, _man.tempo + atraso))

## espuma = false: anel que se abre; true: mancha de espuma que se desfaz.
func anel(pos: Vector3, raio: float, dura: float, forca: float, cor: Color, espuma := false, atraso := 0.0) -> void:
	var i := _pa
	_pa = (_pa + 1) % _aneis.instance_count
	_aneis.set_instance_transform(i, Transform3D(Basis(Vector3(raio, 0, 0), Vector3(0, dura, 0), Vector3(0, 0, 1)), pos + Vector3.UP * (0.05 if espuma else 0.07)))
	_aneis.set_instance_color(i, cor)
	_aneis.set_instance_custom_data(i, Color(1.0 if espuma else 0.0, forca, randf() * TAU, _man.tempo + atraso))

## Respingo de entrada/impacto. forca 0..1 (pessoa andando .. carro a toda), vel = velocidade
## de quem bateu (a coroa abre mais para onde ele ia), raio = tamanho do corpo.
func respingo(pos: Vector3, forca: float, raio: float, cor: Color, vel := Vector3.ZERO) -> void:
	var k := clampf(forca, 0.05, 1.0)
	var n := roundi(lerpf(7.0, [26.0, 46.0, 64.0, 80.0][_q], k))
	var lado := Vector3(vel.x, 0, vel.z) * 0.22
	# coroa: gotas em anel, abrindo para fora
	for i in n:
		var a := TAU * i / n + randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), 0, sin(a))
		var sobe := lerpf(1.6, 6.4, k) * randf_range(0.6, 1.15)
		var v := d * lerpf(0.7, 3.0, k) * randf_range(0.6, 1.2) + Vector3.UP * sobe + lado
		particula(pos + d * raio * randf_range(0.4, 1.0), v, lerpf(0.05, 0.15, k) * randf_range(0.6, 1.4), 2.0 * sobe / 9.8, cor, 0.1)
	# coluna central um instante depois
	if k > 0.4:
		for i in n / 4:
			particula(pos + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)) * raio,
				Vector3(randf_range(-0.6, 0.6), lerpf(4.0, 8.5, k) * randf_range(0.7, 1.0), randf_range(-0.6, 0.6)) + lado * 0.5,
				lerpf(0.08, 0.2, k), 1.3, cor, 0.1, 0.12)
	anel(pos, raio + lerpf(0.9, 5.5, k), lerpf(0.9, 2.2, k), 0.75, cor)
	if k > 0.25:
		anel(pos, raio + lerpf(0.6, 3.6, k), lerpf(1.1, 2.4, k), 0.55, cor, false, 0.22)
		anel(pos, raio + lerpf(0.5, 2.6, k), lerpf(1.6, 3.6, k), 0.9, cor, true)

func bolhas(pos: Vector3, n: int, espalha: float, cor: Color, sobe := 1.2) -> void:
	for i in n:
		particula(pos + Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * espalha,
			Vector3(randf_range(-0.2, 0.2), sobe * randf_range(0.7, 1.3), randf_range(-0.2, 0.2)),
			randf_range(0.03, 0.09), randf_range(0.9, 1.9), cor, 0.5, randf() * 0.35)
