class_name EntradaBenny
extends Node
## Entrada do Benny no lobby: um buraco negro roxo dobra a luz do cenário e ele sai andando
## com as mãos nos bolsos. Toca ao selecionar o personagem; um toque pula. Tudo é solto da
## memória no fim. Efeito e som gerados em tools/benny.

signal terminou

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
const FIM := 7.3
const Z_FINAL := 0.0
const PASTA := "res://assets/benny/entrada/"



var m: Node                      # o lobby
var t := 0.0
var _cam0: Vector3
var _q: ShaderMaterial
var _nev: Array[ShaderMaterial] = []
var _fosco: MeshInstance3D
var _luzes: Array = []
var _tras := OmniLight3D.new()
var _lado := OmniLight3D.new()
var _poeira := MultiMeshInstance3D.new()
var _dado: Array = []
var _graos := 160
var _z := 0.0
var _env: Environment
var _env0 := 0.0
var _nos: Array[Node] = []       # tudo o que sai no fim
var _som := AudioStreamPlayer.new()
var _capa: ColorRect
var _quadros := 0
var _acabou := false
var _solta := 1.0                # depois do fim: as mãos saem do bolso
var _rig: GhostRig

static func tocar(lobby: Node) -> EntradaBenny:
	var e := EntradaBenny.new()
	e.m = lobby
	lobby.add_child(e)
	return e

func _ready() -> void:
	m.set_process(false)
	_cam0 = m._cam.position
	_rig = m.personagem.rig
	m.personagem.rotation.y = 0.0
	m.personagem.visible = false
	for c in m.get_children():
		if c is DirectionalLight3D:
			_luzes.append([c, c.light_energy])
		if c is WorldEnvironment:
			_env = c.environment
			_env0 = _env.ambient_light_energy
	var ruido := ImageTexture.create_from_image(load(PASTA + "materia.res"))
	_q = _material("buraco_negro")
	for n: String in ["a", "b", "c"]:
		_q.set_shader_parameter("l" + n, ImageTexture.create_from_image(load(PASTA + "luz_%s.res" % n)))
	_q.set_shader_parameter("ruido", ruido)
	_q.set_shader_parameter("fundo", load("res://assets/ui/lobby_fundo.jpg"))
	_q.set_shader_parameter("unidade", UNIDADE)
	_q.set_shader_parameter("y0", CENTRO_Y)
	_q.set_shader_parameter("detalhe", 0.0 if Settings.quality == 0 else 1.0)
	_q.render_priority = -20
	_quad(Vector2(16, 9), _q, m._palco, Vector3(0, CENTRO_Y, PLANO))
	# a sombra do buraco esconde quem ainda está do outro lado
	var preto := StandardMaterial3D.new()
	preto.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preto.albedo_color = Color.BLACK
	var disco := SphereMesh.new()
	disco.radius = 2.5 * UNIDADE
	disco.height = 0.004
	disco.radial_segments = 64
	disco.rings = 2
	_fosco = MeshInstance3D.new()
	_fosco.mesh = disco
	_fosco.material_override = preto
	_fosco.rotation.x = PI / 2
	_fosco.position = Vector3(0, CENTRO_Y, PLANO - 0.01)
	_por(_fosco)
	for i: int in ([1, 3] if Settings.quality == 0 else [0, 1, 2, 3, 4]):
		var n := _material("nevoa")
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
	_por(_tras)
	_por(_lado)
	if Settings.quality == 0:
		_graos = 70
	_montar_poeira()
	MaosNoBolso.dedos(_rig)
	_z = Z_FINAL - VEL * (PARA - ANDA - 0.3)
	_som.stream = load(PASTA + "entrada.ogg")
	_som.bus = "Efeitos"
	_som.volume_db = -4.0
	add_child(_som)
	# a interface some e um toque em qualquer lugar pula
	_capa = ColorRect.new()
	_capa.color = Color(0.02, 0.0, 0.05, 0.0)
	_capa.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capa.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and t > 0.4:
			pular())
	m._ui.get_parent().add_child(_capa)
	var dica := Tema.rotulo("TOQUE PARA PULAR", 15, Color(1, 1, 1, 0.55))
	dica.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 26)
	dica.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa.add_child(dica)
	create_tween().tween_property(m._ui, "modulate:a", 0.0, 0.2)
	MusicManager.duck_music(0.22, 0.4)

func _notification(o_que: int) -> void:
	if o_que == NOTIFICATION_APPLICATION_PAUSED and not _acabou and _q:
		_fim()

func pular() -> void:
	if _acabou or not _capa or _capa.has_meta("pula"):
		return
	_capa.set_meta("pula", true)
	var w := create_tween()
	w.tween_property(_capa, "color:a", 1.0, 0.12)
	w.parallel().tween_property(_som, "volume_db", -40.0, 0.12)
	w.tween_callback(_fim)

## Devolve o lobby exatamente como estava.
func _fim() -> void:
	if _acabou:
		return
	_acabou = true
	for l: Array in _luzes:
		l[0].light_energy = l[1]
	_env.ambient_light_energy = _env0
	for n in _nos:
		n.queue_free()
	_nos.clear()
	_nev.clear()
	_q = null
	m._cam.position = _cam0
	m._cam.look_at(Vector3(0, 0.86, 0), Vector3.UP)
	m.personagem.position = Vector3.ZERO
	m.personagem.vel_local = Vector3.ZERO
	m.personagem.visible = true
	m._giro = 0.0
	m._giro_alvo = 0.0
	m._arrastando = false
	m.set_process(true)
	_capa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa.get_child(0).queue_free()
	var w := create_tween().set_parallel()
	w.tween_property(_capa, "color:a", 0.0, 0.2)
	w.tween_property(m._ui, "modulate:a", 1.0, 0.25)
	MusicManager.fade_in_music(1.2)
	terminou.emit()

func _exit_tree() -> void:
	if is_instance_valid(_capa):
		_capa.queue_free()
	if _acabou and is_instance_valid(m) and is_instance_valid(m._ui):
		m._ui.modulate.a = 1.0      # trocou de personagem com a interface ainda voltando

func _por(n: Node3D) -> void:
	m._palco.add_child(n)
	_nos.append(n)

func _material(nome: String) -> ShaderMaterial:
	var r := ShaderMaterial.new()
	r.shader = load(PASTA + nome + ".gdshader")
	return r

func _quad(tam: Vector2, mat: Material, pai: Node3D, pos: Vector3) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	_nos.append(mi)
	return mi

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
	mm.instance_count = _graos
	_poeira.multimesh = mm
	_poeira.material_override = mat
	_poeira.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_por(_poeira)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in _graos:
		_dado.append([r.randf() * TAU, r.randf(), r.randf_range(0.6, 1.4), r.randf(), r.randf_range(-0.5, 0.5)])

func _process(dt: float) -> void:
	if _acabou:
		_tirar_maos(dt)
		return
	# os primeiros quadros só preparam os shaders: o tempo e o som começam juntos depois
	_quadros += 1
	if _quadros < 4:
		dt = 0.0
	elif _quadros == 4:
		dt = 0.0
		_som.play()
	t += minf(dt, 0.1)
	m._palco.position.x = lerpf(m._palco.position.x, 0.0, clampf(dt * 14.0, 0.0, 1.0))
	if t > FIM:
		_fim()
		return
	_desenhar(dt)

## O lobby já voltou: as mãos saem do bolso devagar e este nó se desfaz.
func _tirar_maos(dt: float) -> void:
	_solta -= dt / 0.7
	if _solta <= 0.0 or not is_instance_valid(_rig) or m.personagem.rig != _rig:
		if is_instance_valid(_rig) and m.personagem.rig == _rig:
			MaosNoBolso.dedos(_rig, 0.0)
		if _capa.color.a < 0.01 and m._ui.modulate.a > 0.99:
			queue_free()
		return
	var p := smoothstep(0.0, 1.0, _solta)
	MaosNoBolso.dedos(_rig, p)
	MaosNoBolso.aplicar(_rig, p)

func _desenhar(dt: float) -> void:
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
	var volta := maxf(smoothstep(FECHOU, FIM, t), 1.0 - smoothstep(0.0, 1.1, t))
	var olho := Vector3(lerpf(-0.22, 0.0, chega) + sin(t * 0.7) * 0.008, lerpf(0.92, _cam0.y, chega) + sin(t * 0.9) * 0.006, lerpf(_cam0.z + 0.55, _cam0.z - 0.12, chega))
	m._cam.position = olho.lerp(_cam0, volta)
	m._cam.look_at(Vector3(0, lerpf(lerpf(0.98, 0.88, chega), 0.86, volta), 0), Vector3.UP)
	var d: float = m._cam.position.z - PLANO
	var alt := 2.0 * d * tan(deg_to_rad(m._cam.fov * 0.5))
	var asp := get_viewport().get_visible_rect().size.aspect()
	_q.set_shader_parameter("tela", Vector2(alt * asp, alt))
	_q.set_shader_parameter("razao", asp / (1600.0 / 900.0))

func _mover_boneco(dt: float) -> void:
	var b: CharacterVisual = m.personagem
	b.visible = t > ANDA - 0.02
	var v := VEL * (1.0 - smoothstep(PARA - 0.6, PARA, t)) if t > ANDA else VEL
	if t > ANDA:
		_z += v * dt
	b.position = Vector3(0, 0, _z)
	b.vel_local = Vector3(0, 0, v)
	b.update_pose(dt, v, true, Actor.State.GROUND, Actor.Stance.STAND, 0.0, false, false, true)
	MaosNoBolso.aplicar(b.rig)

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
