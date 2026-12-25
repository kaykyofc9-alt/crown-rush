extends Node
## PROTÓTIPO 2 (fora do jogo): o Benny sai andando, mãos nos bolsos, de um buraco negro
## realista. A curvatura da luz foi calculada antes (proto_bn_*.bin): aqui só se lê o resultado.

const PLANO := -1.0              # z do buraco
const CENTRO_Y := 1.0
const UNIDADE := 0.46            # m por raio do buraco
const NASCE := 0.35
const CHEIO := 1.9
const ANDA := 2.15
const VEL := 0.92
const PARA := 4.35
const FECHA := 4.9
const FECHOU := 6.2
const FIM := 8.0
const Z_FINAL := 0.08

const SH := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler2D la : filter_linear, repeat_disable;
uniform sampler2D lb : filter_linear, repeat_disable;
uniform sampler2D lc : filter_linear, repeat_disable;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform sampler2D fundo : source_color, filter_linear, repeat_enable;
uniform float tempo;
uniform float massa = 1.0;       // 0..1: tamanho do buraco
uniform float disco = 1.0;       // brilho do disco
uniform float escuro = 0.0;      // quanto o cenário escurece
uniform float peso = 1.0;
uniform float unidade;
uniform float y0;
uniform vec2 tela;               // m por unidade de UV da tela, nesta distância
uniform float razao;             // proporção da tela / da imagem
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float camada(float r, float a, float t, float s) {
	// cada anel gira na sua velocidade (Kepler): por dentro, mais depressa
	float w = 2.6 / pow(r, 1.5);
	float p = (a - w * t) / 6.2831853;
	vec3 n1 = texture(ruido, vec2(p + s, r * 0.115 + s)).rgb;
	vec3 n2 = texture(ruido, vec2(p * 2.0 - s, r * 0.31)).rgb;
	return n1.r * 0.55 + n2.g * 0.33 + n1.b * 0.25;
}
vec4 materia(vec2 uv, float cos_vis) {
	float r = length(uv);
	if (r < 2.4 || r > 9.0) { return vec4(0.0); }
	float a = atan(uv.y, uv.x);
	// duas fases que se revezam: o giro nunca enrola demais
	float c = 7.0; float t1 = mod(tempo, c); float t2 = mod(tempo + c * 0.5, c);
	float k = abs(t1 / c * 2.0 - 1.0);
	float n = mix(camada(r, a, t1 + 5.0, 0.13), camada(r, a, t2 + 5.0, 0.57), k);
	n = smoothstep(0.36, 0.84, n);
	float borda = smoothstep(2.45, 3.0, r) * (1.0 - smoothstep(4.6, 8.8, r));
	float dens = borda * (0.03 + pow(n, 1.35) * 1.5);
	// efeito Doppler: o lado que vem para a câmera brilha mais
	float beta = sqrt(0.5 / max(r - 1.0, 0.6)) * 0.85;
	float g = sqrt(1.0 - 1.0 / r) / (1.0 - beta * (uv.x / r) * 0.95) * 1.22;
	float quente = pow(3.0 / r, 1.5) * pow(g, 2.4) * (0.12 + n * 1.0);
	vec3 cor = mix(vec3(0.045, 0.0, 0.16), vec3(0.30, 0.02, 0.85), smoothstep(0.02, 0.45, quente));
	cor = mix(cor, vec3(0.80, 0.27, 1.0), smoothstep(0.42, 1.05, quente));
	cor = mix(cor, vec3(1.0, 0.86, 1.0), smoothstep(1.05, 2.5, quente));
	return vec4(cor * (0.10 + quente * 0.95) * disco, (1.0 - exp(-dens * 3.4)) * clamp(disco * 1.4, 0.0, 1.0));
}
void fragment() {
	vec2 q = (wp.xy - vec2(MODEL_MATRIX[3].x, y0)) / (unidade * max(massa, 0.001));
	vec2 l = vec2(q.x, -q.y) / 20.0 + 0.5;
	vec2 perto = smoothstep(vec2(0.0), vec2(0.12), l) * smoothstep(vec2(0.0), vec2(0.12), 1.0 - l);
	float dentro = perto.x * perto.y;
	vec2 luv = clamp(l, 0.001, 0.999);
	vec4 A = texture(la, luv); vec4 B = texture(lb, luv); vec4 C = texture(lc, luv);
	vec2 desvio = B.zw * dentro * unidade * massa;
	vec2 su = SCREEN_UV - 0.5 + vec2(desvio.x, -desvio.y) / tela;
	su = su * vec2(min(razao, 1.0), min(1.0 / razao, 1.0)) + 0.5;
	// fora da imagem: espelha
	su = abs(mod(su + 1.0, 2.0) - 1.0);
	vec3 c = texture(fundo, su).rgb;
	// o mesmo sombreado das laterais que o lobby põe sobre a imagem
	float som = max(max(smoothstep(0.3, 0.0, SCREEN_UV.x) * 0.7, smoothstep(0.72, 1.0, SCREEN_UV.x) * 0.55), smoothstep(0.12, 0.0, SCREEN_UV.y) * 0.5);
	c = pow(mix(pow(c, vec3(1.0 / 2.2)), vec3(0.03, 0.02, 0.1), som), vec3(2.2));
	c *= mix(1.0, 0.10, escuro);
	// raios muito dobrados trazem o céu inteiro espremido: escurecem junto do buraco
	c *= mix(1.0, exp(-length(B.zw) * 0.22), dentro);
	c *= mix(1.0, smoothstep(2.75, 3.5, length(q)), dentro);
	vec4 m2 = materia(A.zw, 0.0); m2.a *= B.y;
	vec4 m1 = materia(A.xy, 0.0); m1.a *= B.x;
	c = mix(c, m2.rgb, m2.a * dentro);
	c = mix(c, m1.rgb, m1.a * dentro);
	c += vec3(0.42, 0.10, 0.95) * C.g * dentro * disco * mix(0.34, 0.05, C.r);
	ALBEDO = c;
	ALPHA = peso;
}"""
const SH_NEVOA := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler2D ruido : filter_linear, repeat_enable;
uniform float tempo; uniform float forca; uniform float s;
void fragment() {
	vec2 p = UV - 0.5;
	float n = texture(ruido, UV * vec2(0.35, 0.5) + vec2(tempo * 0.021 + s, -tempo * 0.012)).b;
	float n2 = texture(ruido, UV * vec2(0.8, 1.1) - vec2(tempo * 0.03, s)).b;
	float f = smoothstep(0.5, 0.08, length(p * vec2(1.0, 1.05)));
	float d = f * smoothstep(0.34, 0.95, n * 0.65 + n2 * 0.5);
	ALBEDO = mix(vec3(0.10, 0.02, 0.24), vec3(0.50, 0.22, 0.85), n * d);
	ALPHA = d * forca;
}"""

var m: Node
var t := -1.0
var _cam0: Vector3
var _q: ShaderMaterial
var _nev: Array[ShaderMaterial] = []
var _fosco: MeshInstance3D
var _luzes: Array = []
var _tras := OmniLight3D.new()
var _lado := OmniLight3D.new()
var _poeira := MultiMeshInstance3D.new()
var _dado: Array = []
var _z := 0.0
var _pe := [1.0, 1.0]
var _env: Environment
var _env0 := 0.0

func _bin(n: String) -> ImageTexture:
	var b := FileAccess.get_file_as_bytes("res://tests/proto_bn_%s.bin" % n)
	return ImageTexture.create_from_image(Image.create_from_data(768, 768, false, Image.FORMAT_RGBAH, b))

func _quad(tam: Vector2, mat: Material, pai: Node3D, pos: Vector3) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi

func _shader(c: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = c
	var r := ShaderMaterial.new()
	r.shader = s
	return r

func _ready() -> void:
	Perfil.personagem = "benny"
	m = load("res://scenes/main_menu.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	for c in m.get_children():
		if c is CanvasLayer and c.layer >= 0:
			c.visible = false
	for l in get_tree().root.find_children("*", "TelaCarregando", true, false):
		l.queue_free()
	m.set_process(false)
	m._palco.position.x = 0.0
	m.personagem.rotation.y = 0.0
	_cam0 = m._cam.position
	for c in m.get_children():
		if c is DirectionalLight3D:
			_luzes.append([c, c.light_energy])
		if c is WorldEnvironment:
			_env = c.environment
			_env0 = _env.ambient_light_energy
	var img := Image.load_from_file("res://tests/proto_bn_ruido.png")
	img.generate_mipmaps()
	var ruido := ImageTexture.create_from_image(img)
	_q = _shader(SH)
	for n: String in ["a", "b", "c"]:
		_q.set_shader_parameter("l" + n, _bin(n))
	_q.set_shader_parameter("ruido", ruido)
	_q.set_shader_parameter("fundo", load("res://assets/ui/lobby_fundo.jpg"))
	_q.set_shader_parameter("unidade", UNIDADE)
	_q.set_shader_parameter("y0", CENTRO_Y)
	_q.render_priority = -20
	_quad(Vector2(16, 9), _q, m._palco, Vector3(0, CENTRO_Y, PLANO))
	# a sombra do buraco esconde quem ainda está do outro lado
	var preto := StandardMaterial3D.new()
	preto.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preto.albedo_color = Color.BLACK
	var disco := SphereMesh.new()
	disco.radius = 2.5 * UNIDADE
	disco.height = 0.004
	disco.radial_segments = 96
	_fosco = MeshInstance3D.new()
	_fosco.mesh = disco
	_fosco.material_override = preto
	_fosco.rotation.x = PI / 2
	_fosco.position = Vector3(0, CENTRO_Y, PLANO - 0.01)
	m._palco.add_child(_fosco)
	for i in 5:
		var n := _shader(SH_NEVOA)
		n.set_shader_parameter("ruido", ruido)
		n.set_shader_parameter("s", i * 0.23)
		n.render_priority = i
		_nev.append(n)
		_quad(Vector2(4.6, 0.9 + i * 0.05), n, m._palco, Vector3([-0.5, 0.6, -0.2, 0.7, -0.7][i], [0.22, 0.18, 0.12, 0.04, 0.0][i], [-0.85, -0.6, -0.3, 0.55, 0.8][i]))
	_tras.light_color = Color(0.62, 0.28, 1.0)
	_tras.omni_range = 4.0
	_tras.position = Vector3(-0.75, 1.55, PLANO + 0.12)
	_lado.light_color = Color(0.78, 0.45, 1.0)
	_lado.omni_range = 4.0
	_lado.position = Vector3(1.15, 0.75, PLANO + 0.2)
	m._palco.add_child(_tras)
	m._palco.add_child(_lado)
	_montar_poeira()
	ProtoBolso.abrir_dedos(m.personagem.rig)
	_z = Z_FINAL - VEL * (PARA - ANDA - 0.3)
	print("PROTO inicio z=%.2f" % _z)
	t = 0.0

func _montar_poeira() -> void:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = g
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = 160
	_poeira.multimesh = mm
	_poeira.material_override = mat
	_poeira.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m._palco.add_child(_poeira)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 160:
		_dado.append([r.randf() * TAU, r.randf(), r.randf_range(0.6, 1.4), r.randf(), r.randf_range(-0.5, 0.5)])

func _process(dt: float) -> void:
	if t < 0.0:
		return
	var nasce := clampf((t - NASCE) / (CHEIO - NASCE), 0.0, 1.0)
	var massa := 1.0 - pow(1.0 - nasce, 2.6)
	var x := clampf((t - FECHA) / (FECHOU - FECHA), 0.0, 1.0)
	massa *= 1.0 - x * x * x
	var brilho := smoothstep(0.9, 2.1, t) * (1.0 + smoothstep(0.0, 0.8, x) * 0.7) * (1.0 - smoothstep(0.82, 1.0, x))
	var escuro := smoothstep(0.1, 1.5, t) * (1.0 - smoothstep(FECHOU - 0.7, FECHOU + 0.7, t))
	_q.set_shader_parameter("tempo", t + 3.0)
	_q.set_shader_parameter("massa", massa)
	_q.set_shader_parameter("disco", brilho * 1.15)
	_q.set_shader_parameter("escuro", escuro)
	_q.set_shader_parameter("peso", smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(FECHOU + 0.6, FECHOU + 0.95, t)))
	_fosco.visible = massa > 0.01
	_fosco.scale = Vector3(massa, 1, massa) * 0.995
	for i in _nev.size():
		_nev[i].set_shader_parameter("tempo", t)
		_nev[i].set_shader_parameter("forca", smoothstep(0.8, 2.4, t) * (1.0 - smoothstep(FECHOU - 0.4, FECHOU + 0.9, t)) * (0.62 if i < 3 else 0.34))
	# luz: silhueta na saída, rosto aceso quando ele chega à frente
	var aceso := smoothstep(ANDA + 0.7, PARA + 0.2, t)
	for l: Array in _luzes:
		l[0].light_energy = l[1] * lerpf(1.0, lerpf(0.06, 0.55, aceso), escuro)
	_env.ambient_light_energy = _env0 * lerpf(1.0, lerpf(0.10, 0.45, aceso), escuro)
	var trem := 0.94 + 0.06 * sin(t * 13.0) * sin(t * 7.3)
	_tras.light_energy = brilho * massa * 5.5 * trem
	_lado.light_energy = brilho * massa * 7.0 * trem
	_mover_poeira(massa, brilho)
	_mover_boneco(dt)
	var chega := smoothstep(1.2, PARA + 0.8, t)
	m._cam.position = Vector3(lerpf(-0.22, 0.0, chega) + sin(t * 0.7) * 0.008, lerpf(0.92, _cam0.y, chega) + sin(t * 0.9) * 0.006, lerpf(_cam0.z + 0.55, _cam0.z - 0.12, chega))
	m._cam.look_at(Vector3(0, lerpf(0.98, 0.88, chega), 0), Vector3.UP)
	var d: float = m._cam.position.z - PLANO
	var alt := 2.0 * d * tan(deg_to_rad(m._cam.fov * 0.5))
	var asp := get_viewport().get_visible_rect().size.aspect()
	_q.set_shader_parameter("tela", Vector2(alt * asp, alt))
	_q.set_shader_parameter("razao", asp / (1600.0 / 900.0))
	t += dt
	if t > FIM:
		get_tree().quit()

func _mover_boneco(dt: float) -> void:
	var b: CharacterVisual = m.personagem
	b.visible = t > ANDA - 0.02
	var v := VEL * (1.0 - smoothstep(PARA - 0.6, PARA, t)) if t > ANDA else VEL
	if t > ANDA:
		_z += v * dt
	b.position = Vector3(0, 0, _z)
	b.vel_local = Vector3(0, 0, v)
	b.update_pose(dt, v, true, Actor.State.GROUND, Actor.Stance.STAND, 0.0, false, false, true)
	ProtoBolso.aplicar(b.rig)
	for i in 2:
		var y: float = b.rig.G[GhostRig.L_FOOT if i == 0 else GhostRig.R_FOOT].origin.y
		if t > ANDA and v > 0.15 and _pe[i] > 0.155 and y <= 0.155:
			print("PASSO %.2f" % t)
		_pe[i] = y
	if absf(t - ANDA - 1.0) < 0.009 or absf(t - PARA) < 0.009:
		print("Z t=%.2f z=%.2f" % [t, _z])

## Poeira fina caindo em espiral para o buraco.
func _mover_poeira(massa: float, brilho: float) -> void:
	var mm := _poeira.multimesh
	_poeira.visible = massa > 0.02
	for i in mm.instance_count:
		var d: Array = _dado[i]
		var vida := fposmod(d[1] + t * 0.16 * d[2], 1.0)
		var r := lerpf(3.4, 1.25, pow(vida, 0.8)) * maxf(massa, 0.05)
		var a: float = d[0] - vida * vida * 5.5
		var p := Vector3(cos(a) * r, CENTRO_Y + sin(a) * r * 0.62, PLANO + 0.05 + d[4] * (1.0 - vida) * 1.6)
		var tam: float = 0.010 + d[3] * d[3] * 0.022
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tam, tam, tam)), p))
		mm.set_instance_color(i, Color(0.75, 0.5 + d[3] * 0.4, 1.0, sin(vida * PI) * 0.75 * minf(brilho, 1.0)))
