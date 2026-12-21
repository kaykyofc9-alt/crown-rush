class_name EfeitoQueda
extends Node3D
## Efeitos da queda livre do jogador (só dele, para ficar leve no celular):
##  - linhas de vento passando pela câmera (mais fortes no mergulho);
##  - rastro colorido saindo das mãos;
##  - camada de nuvens para atravessar no meio da queda;
##  - vento (som em laço) que aumenta com a velocidade e tecido tremulando no paraquedas.

const LINHAS := 28
const RASTRO_PONTOS := 22
const NUVENS := 16

var arena: Node
var _linhas: Array[MeshInstance3D] = []
var _linha_vida: Array[float] = []
var _rastro: MeshInstance3D
var _rastro_im: ImmediateMesh
var _pontos_e: Array[Vector3] = []
var _pontos_d: Array[Vector3] = []
var _rastro_t := 0.0
var _nuvens: Array[MeshInstance3D] = []
var _camada_y := -1.0e9
var _som_vento: AudioStreamPlayer
var _som_tecido: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()

func setup(p_arena: Node) -> void:
	arena = p_arena
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.randomize()
	# linhas de vento: quads finos, brancos e transparentes
	var q := QuadMesh.new()
	q.size = Vector2(0.014, 3.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(1, 1, 1, 0.28)
	mat.vertex_color_use_as_albedo = false
	for i in LINHAS:
		var m := MeshInstance3D.new()
		m.mesh = q
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_linhas.append(m)
		_linha_vida.append(0.0)
	# rastro das mãos
	_rastro_im = ImmediateMesh.new()
	_rastro = MeshInstance3D.new()
	_rastro.mesh = _rastro_im
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.vertex_color_use_as_albedo = true
	_rastro.material_override = rm
	_rastro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rastro)
	# nuvens: tufos redondos (textura radial suave), viradas para a câmera
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.95))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.55, Color(1, 1, 1, 0.6))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var nm := StandardMaterial3D.new()
	nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	nm.albedo_texture = tex
	nm.albedo_color = Color(1, 1, 1, 0.85)
	nm.billboard_keep_scale = true   # sem isso a escala do tufo é ignorada (ficava 1 m)
	var nq := QuadMesh.new()
	nq.size = Vector2(1, 1)
	for i in NUVENS:
		var m := MeshInstance3D.new()
		m.mesh = nq
		m.material_override = nm
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_nuvens.append(m)
	# sons em laço
	_som_vento = AudioStreamPlayer.new()
	_som_vento.bus = "Efeitos"
	add_child(_som_vento)
	_som_tecido = AudioStreamPlayer.new()
	_som_tecido.bus = "Efeitos"
	add_child(_som_tecido)

## Monta a camada de nuvens abaixo do jogador quando ele salta.
func ao_saltar(pos: Vector3, chao: float) -> void:
	_camada_y = lerpf(chao, pos.y, 0.5)
	for i in NUVENS:
		var m := _nuvens[i]
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * 70.0
		m.global_position = Vector3(pos.x + cos(a) * r, _camada_y + _rng.randf_range(-12.0, 12.0), pos.z + sin(a) * r)
		var s := _rng.randf_range(16.0, 34.0)
		m.scale = Vector3(s, s * 0.6, 1)
		m.visible = true
	_pontos_e.clear()
	_pontos_d.clear()

func _process(delta: float) -> void:
	var p: Actor = arena.player
	var cam: Camera3D = arena.rig.camera
	var no_ar := p.alive and (p.state == Actor.State.SKYDIVE or p.state == Actor.State.PARACHUTE)
	var vel := p.velocity.length() if no_ar else 0.0
	var forca := clampf((vel - 8.0) / 30.0, 0.0, 1.0) if p.state == Actor.State.SKYDIVE else 0.0
	_vento(delta, cam, forca, p)
	_atualizar_rastro(delta, p, p.state == Actor.State.SKYDIVE and p.alive)
	_sons(p, vel, no_ar)
	# nuvens somem quando o jogador já pousou e está longe da camada
	if not no_ar and p.state != Actor.State.IN_SHIP:
		for m in _nuvens:
			m.visible = false
	# câmera: campo de visão abre com a velocidade e treme de leve no mergulho
	if p.state == Actor.State.SKYDIVE and p.alive:
		arena.rig.shake = maxf(arena.rig.shake, p.mergulho * 0.12)

func _vento(delta: float, cam: Camera3D, forca: float, p: Actor) -> void:
	var cpos := cam.global_position
	for i in LINHAS:
		var m := _linhas[i]
		_linha_vida[i] -= delta
		if _linha_vida[i] <= 0.0:
			if forca <= 0.02 or _rng.randf() > forca + 0.2:
				m.visible = false
				_linha_vida[i] = 0.05
				continue
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(4.0, 9.0)
			m.global_position = cpos + Vector3(cos(a) * r, _rng.randf_range(-6.0, -2.0), sin(a) * r) + cam.global_basis.z * -_rng.randf_range(1.0, 4.0)
			_linha_vida[i] = _rng.randf_range(0.18, 0.35)
			m.visible = true
		var t := _linha_vida[i]
		m.transparency = 1.0 - clampf(t * 5.0, 0.0, 1.0) * (0.3 + forca * 0.7)

func _atualizar_rastro(delta: float, p: Actor, ativo: bool) -> void:
	_rastro_t -= delta
	if _rastro_t <= 0.0:
		_rastro_t = 0.04
		if ativo:
			var xf := p.visual.global_transform
			# mãos abertas: ~0,8 m para cada lado do corpo (mais juntas no mergulho)
			var lado := lerpf(0.85, 0.3, p.mergulho)
			_pontos_e.push_front(xf * Vector3(lado, 0.95, 0.1))
			_pontos_d.push_front(xf * Vector3(-lado, 0.95, 0.1))
		elif not _pontos_e.is_empty():
			_pontos_e.pop_back()
			_pontos_d.pop_back()
		while _pontos_e.size() > RASTRO_PONTOS:
			_pontos_e.pop_back()
			_pontos_d.pop_back()
	_rastro_im.clear_surfaces()
	if _pontos_e.size() < 2:
		return
	var cor: Color = p.visual.hoodie.lightened(0.35)
	var cam_pos: Vector3 = arena.rig.camera.global_position
	for lista in [_pontos_e, _pontos_d]:
		_rastro_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var n: int = lista.size()
		for i in n:
			var pt: Vector3 = lista[i]
			var prox: Vector3 = lista[mini(i + 1, n - 1)] if i < n - 1 else pt + (pt - lista[i - 1])
			var dir := (prox - pt).normalized()
			var lateral := dir.cross((cam_pos - pt).normalized()).normalized()
			var k := 1.0 - float(i) / float(n)
			var larg := 0.2 * k + 0.03
			var c := Color(cor.r, cor.g, cor.b, 0.8 * k)
			_rastro_im.surface_set_color(c)
			_rastro_im.surface_add_vertex(pt + lateral * larg)
			_rastro_im.surface_set_color(c)
			_rastro_im.surface_add_vertex(pt - lateral * larg)
		_rastro_im.surface_end()

func _sons(p: Actor, vel: float, no_ar: bool) -> void:
	var vento: AudioStream = Sfx.stream("vento")
	var tecido: AudioStream = Sfx.stream("tecido")
	if vento != null and _som_vento.stream != vento:
		_som_vento.stream = vento
	if tecido != null and _som_tecido.stream != tecido:
		_som_tecido.stream = tecido
	var quer_vento := no_ar and p.state == Actor.State.SKYDIVE and _som_vento.stream != null
	if quer_vento:
		if not _som_vento.playing:
			_som_vento.play()
		var k := clampf(vel / 40.0, 0.0, 1.0)
		_som_vento.volume_db = lerpf(-16.0, 0.0, k)
		_som_vento.pitch_scale = lerpf(0.8, 1.35, k)
	elif _som_vento.playing:
		_som_vento.volume_db -= 2.0
		if _som_vento.volume_db < -40.0:
			_som_vento.stop()
	var quer_tecido := no_ar and p.state == Actor.State.PARACHUTE and _som_tecido.stream != null
	if quer_tecido and not _som_tecido.playing:
		_som_tecido.volume_db = -10.0
		_som_tecido.play()
	elif not quer_tecido and _som_tecido.playing:
		_som_tecido.stop()
