class_name ProtoEntradaBenny
extends Node3D
## PROTÓTIPO (fora do jogo): entrada do Benny saindo de um buraco negro roxo.
## Tudo depende só do tempo "t": chame avancar(t, delta) a cada quadro.

const CENTRO := Vector3(0, 0.98, -0.62)
const RAIO := 1.16
const ABRE := 0.35               # s em que a fenda começa
const ABERTO := 1.55
const SAI := 1.75                # começa a atravessar
const FORA := 3.05               # já do lado de cá, flutuando
const POUSA := 3.42
const FECHA := 3.75
const FECHOU := 4.55
const FIM := 6.6

const SH_DISCO := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float tempo;
uniform float forca = 1.0;
uniform float nucleo = 0.34;     // raio do miolo preto, em UV (0,5 = borda)
uniform float giro = 1.0;
uniform float semente = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + semente) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	float fora = smoothstep(0.5, nucleo, r);          // 1 na beira do miolo, 0 na borda
	float ang = atan(p.y, p.x);
	// a matéria gira mais depressa quanto mais perto do centro
	float a = ang + giro * (tempo * 1.7 + 0.55 / max(r, 0.05));
	vec2 q = vec2(cos(a), sin(a));
	float f = n(q * 3.2 + r * 9.0) * 0.6 + n(q * 7.5 - r * 22.0) * 0.4;
	float braco = pow(0.5 + 0.5 * sin(a * 3.0 + f * 4.5), 1.6);
	float fio = smoothstep(0.60, 0.9, n(vec2(a * 3.0, r * 60.0 + tempo * 2.0)));
	float luz = fora * (braco * 0.75 + fio * 0.65) * (0.35 + f * 1.1);
	float anel = exp(-pow((r - nucleo) * 95.0, 2.0));
	float perto = pow(fora, 4.0);
	vec3 c = mix(vec3(0.05, 0.0, 0.16), vec3(0.42, 0.05, 0.95), smoothstep(0.05, 0.5, luz));
	c = mix(c, vec3(0.86, 0.38, 1.0), smoothstep(0.42, 0.85, luz + perto * 0.25));
	c = mix(c, vec3(1.0, 0.88, 1.0), clamp(smoothstep(0.95, 1.45, luz + perto * 0.3) + anel, 0.0, 1.0));
	ALBEDO = c;
	// bem cheia junto do miolo, desfiada na borda
	ALPHA = clamp(smoothstep(0.0, 0.55, fora) * (0.35 + luz * 1.5) + anel, 0.0, 1.0) * clamp(forca, 0.0, 1.0) * step(nucleo * 0.97, r + 0.004) * smoothstep(0.5, 0.44, r);
}"""
const SH_MIOLO := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float tempo;
uniform float onda = 0.0;        // ondulação quando alguém atravessa
void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0;
	if (r > 1.0) { discard; }
	float a = atan(p.y, p.x) + tempo * 1.2 + 2.0 / max(r, 0.12);
	float esp = pow(0.5 + 0.5 * sin(a * 2.0), 5.0) * smoothstep(0.35, 1.0, r) * 0.22;
	float an = sin(r * 17.0 - tempo * 13.0 + sin(a * 3.0) * 1.3) * 0.5 + 0.5;
	ALBEDO = vec3(0.30, 0.03, 0.62) * esp + vec3(0.55, 0.15, 1.0) * pow(an, 7.0) * onda * smoothstep(1.0, 0.3, r) * smoothstep(0.10, 0.42, r) * 0.30 + vec3(0.006, 0.0, 0.016);
}"""
const SH_ONDA := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform float v = 0.0;           // 0..1
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = exp(-pow((r - v) * 13.0, 2.0)) + exp(-pow((r - v * 0.72) * 20.0, 2.0)) * 0.5;
	ALBEDO = vec3(0.75, 0.3, 1.0) * a * (1.0 - v) * 2.4 * step(r, 1.0);
}"""
const SH_AURA := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float forca = 0.0;
uniform float tempo;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float x = 0.75 + 0.25 * sin(tempo * 9.0 + VERTEX.y * 14.0);
	ALBEDO = vec3(0.62, 0.18, 1.0) * (f * 1.15 + 0.015) * forca * x;
}"""

var boneco: CharacterVisual
var _portal := Node3D.new()
var _discos: Array[MeshInstance3D] = []
var _miolo: MeshInstance3D
var _onda: MeshInstance3D
var _onda_ar: MeshInstance3D
var _aura: ShaderMaterial
var _luz := OmniLight3D.new()
var _luz_frente := OmniLight3D.new()
var _riscos := MultiMeshInstance3D.new()
var _pedras := MultiMeshInstance3D.new()
var _faiscas := MultiMeshInstance3D.new()
var _raios: MeshInstance3D
var _raio_t := -1
var _clarao: MeshInstance3D
var _pousou := false
var _sombra: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _dado: Array = []

func _mat(cod: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = cod
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func _quad(lado: float, m: Material, pai: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * lado
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi

func _brilho(cor: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = cor
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _multi(no: MultiMeshInstance3D, malha: Mesh, m: Material, n: int, pai: Node3D) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = malha
	mm.instance_count = n
	no.multimesh = mm
	no.material_override = m
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(no)

func preparar(b: CharacterVisual) -> void:
	boneco = b
	_rng.seed = 7
	add_child(_portal)
	# o cenário escurece atrás do efeito
	var ms := StandardMaterial3D.new()
	ms.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ms.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ms.albedo_color = Color(0.02, 0.0, 0.07, 0.0)
	ms.render_priority = -10
	_sombra = _quad(40.0, ms, self, Vector3(0, 1, -4.0))
	_portal.position = CENTRO
	_miolo = _quad(RAIO * 2.0, _mat(SH_MIOLO), _portal)
	# camadas em profundidades diferentes: o disco tem volume quando a câmera se mexe
	for i in 3:
		var m := _mat(SH_DISCO)
		var lado: float = RAIO * 2.0 / (0.34 * 2.0) * [1.0, 1.14, 0.93][i]
		m.set_shader_parameter("giro", [1.0, 0.62, 1.45][i])
		m.set_shader_parameter("semente", i * 3.7)
		m.set_shader_parameter("nucleo", 0.34 / [1.0, 1.14, 0.93][i])
		_discos.append(_quad(lado, m, _portal, Vector3(0, 0, [0.015, -0.16, 0.10][i])))
	var risco := BoxMesh.new()
	risco.size = Vector3(1, 0.012, 0.012)
	_multi(_riscos, risco, _brilho(Color(0.85, 0.45, 1.0)), 110, _portal)
	var pedra := SphereMesh.new()
	pedra.radius = 0.5
	pedra.height = 1.0
	pedra.radial_segments = 5
	pedra.rings = 2
	var mp := StandardMaterial3D.new()
	mp.albedo_color = Color(0.13, 0.08, 0.2)
	mp.roughness = 0.7
	mp.emission_enabled = true
	mp.emission = Color(0.12, 0.02, 0.3)
	_multi(_pedras, pedra, mp, 26, _portal)
	var fa := SphereMesh.new()
	fa.radius = 0.011
	fa.height = 0.022
	fa.radial_segments = 6
	fa.rings = 3
	_multi(_faiscas, fa, _brilho(Color(0.9, 0.5, 1.0)), 70, self)
	for i in 110:
		_dado.append([_rng.randf() * TAU, _rng.randf(), _rng.randf_range(0.55, 1.3), _rng.randf_range(-0.25, 0.3), _rng.randf()])
	_raios = MeshInstance3D.new()
	_raios.mesh = ImmediateMesh.new()
	_raios.material_override = _brilho(Color(0.95, 0.75, 1.0))
	_portal.add_child(_raios)
	_onda = _quad(4.6, _mat(SH_ONDA), self, Vector3(0, 0.03, 0))
	_onda.rotation.x = -PI / 2
	_onda_ar = _quad(5.6, _mat(SH_ONDA), self, CENTRO + Vector3(0, 0, 0.12))
	_clarao = _quad(1.0, _brilho(Color(1, 0.85, 1)), self, CENTRO + Vector3(0, 0, 0.2))
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
	g.gradient.colors = PackedColorArray([Color.WHITE, Color(0.8, 0.4, 1.0, 0.75), Color(0.3, 0, 0.6, 0)])
	(_clarao.material_override as StandardMaterial3D).albedo_texture = g
	for l: OmniLight3D in [_luz, _luz_frente]:
		l.light_color = Color(0.66, 0.25, 1.0)
		l.omni_range = 5.0
		add_child(l)
	_luz.position = CENTRO + Vector3(0, 0.35, 0.25)
	_luz_frente.position = Vector3(0, 0.25, 0.9)
	_aura = _mat(SH_AURA)
	for mi: MeshInstance3D in boneco.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = _aura

## 0..1 com saída suave.
static func faixa(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)

func abertura(t: float) -> float:
	var x := clampf((t - ABRE) / (ABERTO - ABRE), 0.0, 1.0)
	var e := 1.0 - pow(1.0 - x, 3.0)
	e += sin(x * PI) * 0.10                                  # passa um pouco do tamanho e volta
	e *= 1.0 + sin(t * 11.0) * 0.012
	if t > FECHA:
		var y := clampf((t - FECHA) / (FECHOU - FECHA), 0.0, 1.0)
		e *= (1.0 + sin(y * PI) * 0.10) * (1.0 - y * y * y)
	return maxf(e, 0.0)

func avancar(t: float, dt: float) -> void:
	var ab := abertura(t)
	_portal.visible = ab > 0.002
	_portal.scale = Vector3(ab, ab, maxf(ab, 0.05)) if _portal.visible else Vector3.ONE * 0.01
	_portal.rotation.z = sin(t * 0.9) * 0.05
	(_sombra.material_override as StandardMaterial3D).albedo_color.a = 0.66 * faixa(t, 0.1, ABERTO) * (1.0 - faixa(t, FECHOU - 0.15, FECHOU + 0.9))
	var passando := faixa(t, SAI, SAI + 0.35) * (1.0 - faixa(t, FORA - 0.2, FORA + 0.3))
	(_miolo.material_override as ShaderMaterial).set_shader_parameter("tempo", t)
	(_miolo.material_override as ShaderMaterial).set_shader_parameter("onda", passando)
	for d in _discos:
		(d.material_override as ShaderMaterial).set_shader_parameter("tempo", t)
		(d.material_override as ShaderMaterial).set_shader_parameter("forca", (0.75 + passando * 0.4 + (0.6 if t > FECHA else 0.0)) * minf(ab * 1.6, 1.0))
	_mover_riscos(t)
	_mover_pedras(t)
	_mover_faiscas(t)
	_desenhar_raios(t, ab)
	# clarões: a fenda nasce, e o buraco se fecha num ponto
	var c1 := maxf(0.0, 1.0 - absf(t - ABRE - 0.12) / 0.3)
	var c2 := maxf(0.0, 1.0 - absf(t - FECHOU + 0.03) / 0.22)
	var c := maxf(c1 * 0.7, c2)
	_clarao.visible = c > 0.0
	_clarao.scale = Vector3.ONE * maxf(0.01, c * (1.3 if c1 > c2 else 3.0))
	(_clarao.material_override as StandardMaterial3D).albedo_color.a = c
	var v1 := clampf((t - POUSA) / 0.75, 0.0, 1.0)
	_onda.visible = v1 > 0.0 and v1 < 1.0
	(_onda.material_override as ShaderMaterial).set_shader_parameter("v", 1.0 - pow(1.0 - v1, 2.0))
	var v2 := clampf((t - FECHOU) / 0.6, 0.0, 1.0)
	_onda_ar.visible = v2 > 0.0 and v2 < 1.0
	(_onda_ar.material_override as ShaderMaterial).set_shader_parameter("v", 1.0 - pow(1.0 - v2, 2.0))
	_luz.light_energy = ab * (2.4 + sin(t * 23.0) * 0.5) + c2 * 6.0
	_luz_frente.light_energy = passando * 1.2 + maxf(0.0, 1.0 - absf(t - POUSA - 0.05) / 0.35) * 3.0
	_mover_boneco(t, dt)

func _mover_boneco(t: float, dt: float) -> void:
	boneco.visible = t > SAI - 0.1
	var x := clampf((t - SAI) / (FORA - SAI), 0.0, 1.0)
	x = x * x * (3.0 - 2.0 * x)
	var z := lerpf(CENTRO.z - 0.75, 0.0, x)
	var y := 0.30 + sin(t * 3.2) * 0.02
	if t > FORA:
		var q := clampf((t - FORA) / (POUSA - FORA), 0.0, 1.0)
		y = lerpf(y, 0.0, q * q)
	boneco.position = Vector3(0, y, z)
	var no_ar := t < POUSA
	if not no_ar and not _pousou:
		_pousou = true
		boneco.rig.aterrissar()
	boneco.update_pose(dt, 0.0, not no_ar, Actor.State.GROUND, Actor.Stance.STAND, 0.0, false, false, true)
	_aura.set_shader_parameter("tempo", t)
	_aura.set_shader_parameter("forca", 1.0 - faixa(t, FORA, FECHOU + 0.7))

## Matéria sugada em espiral.
func _mover_riscos(t: float) -> void:
	var mm := _riscos.multimesh
	for i in mm.instance_count:
		var d: Array = _dado[i]
		var vida := fposmod(d[1] + t * d[2] * 0.75, 1.0)
		var r := lerpf(2.3, 1.02, pow(vida, 0.7)) * RAIO
		var a: float = d[0] + vida * 4.2 + t * 0.5
		var p := Vector3(cos(a) * r, sin(a) * r, d[3] * (1.0 - vida))
		var tang := Vector3(-sin(a), cos(a), 0.0) - Vector3(cos(a), sin(a), 0.0) * 0.45
		tang = tang.normalized()
		var comp := lerpf(0.06, 0.30, vida)
		mm.set_instance_transform(i, Transform3D(Basis(tang * comp, Vector3(0, 0, 1).cross(tang), Vector3(0, 0, 1)), p))
		var k: float = sin(vida * PI) * (0.35 + d[4] * 0.65)
		mm.set_instance_color(i, Color(0.65 + d[4] * 0.35, 0.35 + d[4] * 0.4, 1.0, k))

func _mover_pedras(t: float) -> void:
	var mm := _pedras.multimesh
	for i in mm.instance_count:
		var d: Array = _dado[i + 60]
		var a: float = d[0] + t * (0.7 + d[2] * 0.5)
		var r: float = RAIO * (1.12 + d[4] * 0.45)
		var p := Vector3(cos(a) * r, sin(a) * r, sin(a * 2.0 + d[0]) * 0.28)
		var tam: float = 0.045 + d[1] * 0.085
		mm.set_instance_transform(i, Transform3D(Basis(Vector3(d[3], 1, d[4]).normalized(), t * (1.0 + d[2] * 2.0)).scaled(Vector3(tam, tam * 0.7, tam * 1.2)), p))
		mm.set_instance_color(i, Color.WHITE)

## Centelhas do pouso: saltam da plataforma e caem.
func _mover_faiscas(t: float) -> void:
	var mm := _faiscas.multimesh
	var q := t - POUSA
	_faiscas.visible = q > 0.0 and q < 1.5
	if not _faiscas.visible:
		return
	for i in mm.instance_count:
		var d: Array = _dado[i]
		var vel: float = 0.9 + d[2] * 1.3
		var p := Vector3(cos(d[0]) * (0.2 + vel * q * (1.0 - q * 0.3)), 0.04 + (1.2 + d[4] * 2.0) * q - 2.6 * q * q, sin(d[0]) * (0.2 + vel * q * (1.0 - q * 0.3)))
		p.y = maxf(p.y, 0.02)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * (0.5 + d[1])), p))
		mm.set_instance_color(i, Color(0.8, 0.5 + d[4] * 0.4, 1.0, clampf(1.2 - q, 0.0, 1.0)))

## Descargas na beira do buraco: trocam de forma 20 vezes por segundo.
func _desenhar_raios(t: float, ab: float) -> void:
	var passo := int(t * 20.0)
	if passo == _raio_t:
		return
	_raio_t = passo
	var im := _raios.mesh as ImmediateMesh
	im.clear_surfaces()
	if ab < 0.15:
		return
	_rng.seed = passo * 977
	for k in 4:
		if _rng.randf() < 0.35:
			continue
		var a0 := _rng.randf() * TAU
		var arco := _rng.randf_range(0.5, 1.2)
		var pts := PackedVector3Array()
		for i in 12:
			var u := i / 11.0
			var r := RAIO * (1.03 + _rng.randf_range(-0.05, 0.09) + sin(u * PI) * 0.12)
			pts.append(Vector3(cos(a0 + arco * u) * r, sin(a0 + arco * u) * r, 0.12))
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in pts.size():
			var dir := (pts[mini(i + 1, 11)] - pts[maxi(i - 1, 0)]).normalized()
			var lado := Vector3(-dir.y, dir.x, 0) * 0.011 * sin((i + 0.5) / 12.0 * PI)
			for s: float in [1.0, -1.0]:
				im.surface_set_color(Color(0.95, 0.8, 1.0, 0.95))
				im.surface_add_vertex(pts[i] + lado * s)
		im.surface_end()

func limpar() -> void:
	for mi: MeshInstance3D in boneco.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = null
