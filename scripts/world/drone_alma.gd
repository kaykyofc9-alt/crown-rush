class_name DroneAlma
extends Node3D
## Drone coletor: quando alguém é eliminado, um dronezinho desce, lança um feixe, puxa a alma
## (orbe brilhante que sai do corpo) para dentro dele, o corpo se desfaz em luz e o drone vai
## embora. Tudo com primitivas e materiais sem luz (sem OmniLight: barato no celular).

const DURACAO := 5.2
const ALTURA_PAIRAR := 2.7

static var _mats := {}
static var _malhas := {}

var _corpo_morto: Node3D          # visual do eliminado (some no fim)
var _alvo := Vector3.ZERO         # posição do corpo
var _t := 0.0
var _drone: Node3D
var _rotores: Array[MeshInstance3D] = []
var _olho: MeshInstance3D
var _feixe: MeshInstance3D
var _alma: Node3D
var _alma_nucleo: MeshInstance3D
var _alma_halo: MeshInstance3D
var _faiscas: Array[MeshInstance3D] = []
var _faisca_vel: Array[Vector3] = []
var _som: AudioStreamPlayer3D
var _entrada := Vector3.ZERO
var _saida := Vector3.ZERO
var _cor := Color(0.55, 0.85, 1.0)
var _corpo_escala := Vector3.ONE
var _sumiu := false

func _init() -> void:
	# anima em _process (quadro a quadro), não na física
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

## Começa a coleta sobre o corpo. "cor" tinge a alma (cor do time/roupa).
func iniciar(corpo: Node3D, pos: Vector3, cor: Color) -> void:
	_corpo_morto = corpo
	_alvo = pos
	_cor = Color.from_hsv(cor.h, clampf(cor.s * 0.5, 0.2, 0.55), 1.0)
	if corpo:
		_corpo_escala = corpo.scale
	var ang := randf() * TAU
	_entrada = pos + Vector3(cos(ang) * 16.0, 14.0, sin(ang) * 16.0)
	var ang2 := ang + PI + randf_range(-0.8, 0.8)
	_saida = pos + Vector3(cos(ang2) * 22.0, 26.0, sin(ang2) * 22.0)
	_montar()
	_drone.global_position = _entrada
	_som = AudioStreamPlayer3D.new()
	_som.stream = Sfx.stream("drone")
	_som.bus = "Efeitos"
	_som.max_distance = 70.0
	_som.unit_size = 5.0
	_som.volume_db = -9.0
	_drone.add_child(_som)
	if _som.stream:
		_som.play()

func _process(delta: float) -> void:
	_t += delta
	var t := _t
	# --- drone: chega em curva, paira balançando, sai acelerando ---------------
	var pairar := _alvo + Vector3(0, ALTURA_PAIRAR, 0)
	var pos: Vector3
	if t < 1.3:
		var k := _suave(t / 1.3)
		var meio := (_entrada + pairar) * 0.5 + Vector3(0, -2.0, 0)
		pos = _bezier(_entrada, meio, pairar, k)
	elif t < 3.9:
		pos = pairar + Vector3(sin(t * 1.7) * 0.08, sin(t * 2.6) * 0.1, cos(t * 1.3) * 0.08)
	else:
		var k := clampf((t - 3.9) / 1.3, 0.0, 1.0)
		pos = pairar.lerp(_saida, k * k * k)
	var antes := _drone.global_position
	_drone.global_position = pos
	var vel := (pos - antes) / maxf(delta, 0.001)
	# inclina na direção do movimento (como drone de verdade)
	var hv := Vector3(vel.x, 0, vel.z)
	var inc := clampf(hv.length() * 0.035, 0.0, 0.5)
	var giro := Basis(Vector3.UP, t * 0.6)
	if hv.length() > 0.2:
		var eixo := hv.normalized().cross(Vector3.UP)
		giro = Basis(eixo, -inc) * giro
	_drone.basis = giro
	for i in _rotores.size():
		_rotores[i].rotation.y = t * (42.0 if i % 2 == 0 else -42.0)
	if _som:
		_som.pitch_scale = 1.0 + clampf(vel.length() * 0.02, 0.0, 0.35)
	# olho pisca mais rápido durante a coleta
	var pulso := 0.6 + 0.4 * sin(t * (14.0 if t > 1.3 and t < 3.6 else 4.0))
	(_olho.material_override as StandardMaterial3D).albedo_color = Color(_cor.r, _cor.g, _cor.b) * (0.6 + pulso * 0.6)

	# --- alma: sai do corpo, flutua, é puxada em espiral para o drone ------------
	var nasce := clampf((t - 0.35) / 0.6, 0.0, 1.0)
	var flut := _alvo + Vector3(0, 0.55 + nasce * 0.75 + sin(t * 3.0) * 0.06, 0)
	var puxa := clampf((t - 1.7) / 1.4, 0.0, 1.0)
	var pk := puxa * puxa * (3.0 - 2.0 * puxa)
	var espiral := Vector3(cos(t * 9.0), 0, sin(t * 9.0)) * 0.35 * sin(pk * PI)
	_alma.global_position = flut.lerp(pos + Vector3(0, -0.12, 0), pk) + espiral
	var tam := nasce * (1.0 - smoothstep(0.85, 1.0, puxa))
	_alma.scale = Vector3.ONE * maxf(tam * (1.0 + sin(t * 11.0) * 0.08), 0.001)
	_alma.visible = tam > 0.01
	_alma_halo.rotation.z = t * 2.0
	# --- feixe: liga quando o drone chega, segue o drone, apaga quando a alma entra
	var luz := smoothstep(1.2, 1.5, t) * (1.0 - smoothstep(3.0, 3.35, t))
	_feixe.visible = luz > 0.01
	if _feixe.visible:
		var topo := pos + Vector3(0, -0.15, 0)
		var alt := maxf(topo.y - _alvo.y, 0.3)
		_feixe.global_position = Vector3(topo.x, topo.y - alt * 0.5, topo.z)
		_feixe.scale = Vector3(1.0 + sin(t * 20.0) * 0.04, alt, 1.0 + sin(t * 20.0) * 0.04)
		_feixe.basis = Basis(Vector3.UP, t * 1.5).scaled(_feixe.scale)
		var fm := _feixe.material_override as StandardMaterial3D
		fm.albedo_color = Color(_cor.r, _cor.g, _cor.b, 0.22 * luz)
	# --- corpo: com o feixe, encolhe e se desfaz em faíscas --------------------
	if _corpo_morto and is_instance_valid(_corpo_morto) and not _sumiu:
		var s := clampf((t - 2.2) / 0.8, 0.0, 1.0)
		if s > 0.0:
			var e := 1.0 - s * s
			_corpo_morto.scale = Vector3(_corpo_escala.x * maxf(e, 0.02), _corpo_escala.y * maxf(e * e, 0.02), _corpo_escala.z * maxf(e, 0.02))
		if s >= 1.0:
			_corpo_morto.visible = false
			_corpo_morto.scale = _corpo_escala
			_sumiu = true
	# faíscas: sobem do corpo para o feixe enquanto ele se desfaz
	for i in _faiscas.size():
		var f := _faiscas[i]
		var nasc := 1.9 + float(i) * 0.06
		var vida := t - nasc
		if vida < 0.0 or vida > 1.1:
			f.visible = false
			continue
		f.visible = true
		var v := _faisca_vel[i]
		var p0 := _alvo + Vector3(v.x * 0.5, 0.15 + float(i % 5) * 0.3, v.z * 0.5)
		var sobe := pos.lerp(p0, 1.0 - smoothstep(0.0, 1.1, vida))
		f.global_position = p0.lerp(sobe, smoothstep(0.0, 1.0, vida)) + v * vida * 0.6
		f.scale = Vector3.ONE * (1.0 - vida / 1.1) * 0.9
	if t >= 3.05 and t - delta < 3.05:
		Sfx.play_at("alma", pos, -2.0)
	if t >= 3.9 and t - delta < 3.9:
		Sfx.play_at("drone_sai", pos, -4.0)
	# some ao longe
	var fim := smoothstep(4.6, DURACAO, t)
	if fim > 0.0:
		_drone.scale = Vector3.ONE * maxf(1.0 - fim, 0.001)
		if _som:
			_som.volume_db = -9.0 - fim * 30.0
	if t >= DURACAO:
		if _corpo_morto and is_instance_valid(_corpo_morto) and not _sumiu:
			_corpo_morto.visible = false
			_corpo_morto.scale = _corpo_escala
		queue_free()

static func _suave(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)

static func _bezier(a: Vector3, b: Vector3, c: Vector3, k: float) -> Vector3:
	return a.lerp(b, k).lerp(b.lerp(c, k), k)

# ---------------------------------------------------------------- modelo
static func _mat(nome: String, cor: Color, brilho: bool, alfa := false) -> StandardMaterial3D:
	if _mats.has(nome) and not alfa:
		return _mats[nome]
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	if brilho:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.metallic = 0.55
		m.roughness = 0.35
	if alfa:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		return m
	_mats[nome] = m
	return m

func _mi(pai: Node3D, malha: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi

static func _malha(nome: String) -> Mesh:
	if _malhas.has(nome):
		return _malhas[nome]
	var m: Mesh
	match nome:
		"casco":
			var s := SphereMesh.new()
			s.radius = 0.24
			s.height = 0.3
			s.radial_segments = 14
			s.rings = 7
			m = s
		"cupula":
			var s := SphereMesh.new()
			s.radius = 0.15
			s.height = 0.15
			s.is_hemisphere = true
			s.radial_segments = 12
			s.rings = 4
			m = s
		"braco":
			var b := BoxMesh.new()
			b.size = Vector3(0.36, 0.035, 0.05)
			m = b
		"motor":
			var c := CylinderMesh.new()
			c.top_radius = 0.045
			c.bottom_radius = 0.05
			c.height = 0.07
			c.radial_segments = 8
			m = c
		"rotor":
			var c := CylinderMesh.new()
			c.top_radius = 0.15
			c.bottom_radius = 0.15
			c.height = 0.006
			c.radial_segments = 14
			m = c
		"anel":
			var tr := TorusMesh.new()
			tr.inner_radius = 0.145
			tr.outer_radius = 0.165
			tr.rings = 14
			tr.ring_segments = 4
			m = tr
		"olho":
			var s := SphereMesh.new()
			s.radius = 0.06
			s.height = 0.12
			s.radial_segments = 10
			s.rings = 5
			m = s
		"garra":
			var b := BoxMesh.new()
			b.size = Vector3(0.025, 0.13, 0.025)
			m = b
		"feixe":
			var c := CylinderMesh.new()
			c.top_radius = 0.12
			c.bottom_radius = 0.75
			c.height = 1.0
			c.radial_segments = 16
			c.cap_top = false
			c.cap_bottom = false
			m = c
		"orbe":
			var s := SphereMesh.new()
			s.radius = 0.13
			s.height = 0.26
			s.radial_segments = 12
			s.rings = 6
			m = s
		"halo":
			var q := QuadMesh.new()
			q.size = Vector2(0.75, 0.75)
			m = q
		"faisca":
			var q := QuadMesh.new()
			q.size = Vector2(0.07, 0.07)
			m = q
	_malhas[nome] = m
	return m

func _montar() -> void:
	_drone = Node3D.new()
	add_child(_drone)
	var casco := _mat("casco", Color(0.93, 0.94, 0.97), false)
	var escuro := _mat("escuro", Color(0.16, 0.17, 0.22), false)
	var dourado := _mat("dourado", Color(1.0, 0.78, 0.25), false)
	# corpo arredondado branco com faixa dourada e cúpula escura em cima
	_mi(_drone, _malha("casco"), casco, Vector3.ZERO)
	var faixa := _mi(_drone, _malha("anel"), dourado, Vector3(0, -0.01, 0))
	faixa.scale = Vector3(1.48, 1.0, 1.48)
	_mi(_drone, _malha("cupula"), escuro, Vector3(0, 0.1, 0))
	# 4 braços em X com motores e hélices (discos translúcidos girando)
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		var d := Vector3(cos(a), 0, sin(a))
		var braco := _mi(_drone, _malha("braco"), escuro, d * 0.3 + Vector3(0, 0.03, 0))
		braco.rotation.y = -a
		_mi(_drone, _malha("motor"), escuro, d * 0.47 + Vector3(0, 0.06, 0))
		var rotor := _mi(_drone, _malha("rotor"), _mat("helice", Color(0.85, 0.9, 1.0, 0.28), true, true), d * 0.47 + Vector3(0, 0.1, 0))
		_rotores.append(rotor)
		_mi(_drone, _malha("anel"), dourado, d * 0.47 + Vector3(0, 0.1, 0))
	# olho/lente embaixo (pisca) e duas garrinhas
	_olho = _mi(_drone, _malha("olho"), _mat("olho_%d" % get_instance_id(), _cor, true, true), Vector3(0, -0.14, 0))
	(_olho.material_override as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	for s in [-1.0, 1.0]:
		_mi(_drone, _malha("garra"), escuro, Vector3(0.09 * s, -0.17, 0), Vector3(0, 0, 0.35 * s))
	# feixe de luz (cone translúcido aditivo)
	_feixe = _mi(self, _malha("feixe"), _mat("feixe", Color(_cor.r, _cor.g, _cor.b, 0.0), true, true), Vector3.ZERO)
	_feixe.visible = false
	# alma: núcleo brilhante + halo em billboard
	_alma = Node3D.new()
	add_child(_alma)
	_alma_nucleo = _mi(_alma, _malha("orbe"), _mat("nucleo", Color(1, 1, 1, 0.95), true, true), Vector3.ZERO)
	var hm := _mat("halo", Color(_cor.r, _cor.g, _cor.b, 0.55), true, true)
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = _textura_brilho()
	_alma_halo = _mi(_alma, _malha("halo"), hm, Vector3.ZERO)
	_alma.visible = false
	# faíscas do corpo se desfazendo
	var fmat := _mat("faisca", Color(_cor.r, _cor.g, _cor.b, 0.9), true, true)
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmat.albedo_texture = _textura_brilho()
	for i in 16:
		var f := _mi(self, _malha("faisca"), fmat, Vector3.ZERO)
		f.visible = false
		_faiscas.append(f)
		var a := randf() * TAU
		_faisca_vel.append(Vector3(cos(a), randf_range(0.6, 1.4), sin(a)) * randf_range(0.3, 0.8))

static var _tex_brilho: Texture2D
## Mancha radial suave (gerada uma vez) para o halo e as faíscas.
static func _textura_brilho() -> Texture2D:
	if _tex_brilho:
		return _tex_brilho
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_tex_brilho = ImageTexture.create_from_image(img)
	return _tex_brilho
