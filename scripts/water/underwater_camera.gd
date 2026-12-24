class_name UnderwaterCamera
extends Node
## Aparência com a CÂMERA debaixo d'água (o fôlego depende da boca do personagem, não daqui).
## Usa a neblina do cenário e um véu na tela; ao sair, tudo volta como estava.

var submersa := false
var forca := 0.0
var _man: WaterManager
var _arena: Node
var _env: Environment
var _tela: ColorRect
var _mat: ShaderMaterial
var _salvo := {}
var _perfil: WaterProfile

func setup(man: WaterManager, arena: Node, env: Environment, ruido: Texture2D) -> void:
	_man = man
	_arena = arena
	_env = env
	process_priority = 50      # depois da câmera e do ciclo de dia e noite
	var camada := CanvasLayer.new()
	camada.layer = 0           # embaixo do HUD
	add_child(camada)
	_tela = ColorRect.new()
	_tela.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/agua_tela.gdshader")
	_mat.set_shader_parameter("ruido", ruido)
	_tela.material = _mat
	_tela.visible = false
	camada.add_child(_tela)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var dentro := false
	var y := -INF
	if p.y < _man.nivel_max + 1.0:
		y = _man.superficie(p.x, p.z)
		if y > -INF:
			y += _man.onda(p.x, p.z)
			# folga de 5 cm nos dois sentidos: na linha d'água o efeito não fica piscando
			dentro = p.y < y + (0.05 if submersa else -0.05)
	if dentro and not submersa:
		_entrar(p)
	elif not dentro and submersa:
		_sair()
	forca = move_toward(forca, 1.0 if submersa else 0.0, delta * (7.0 if submersa else 5.0))
	_tela.visible = forca > 0.01
	if forca <= 0.01:
		return
	_mat.set_shader_parameter("forca", forca)
	_mat.set_shader_parameter("tempo", _man.tempo)
	if submersa:
		# trocou de espectador direto para outra água
		var c := _man.corpo_em(p.x, p.z)
		if c:
			_perfil = c.perfil
		var luz := _luz()
		var fundo := clampf((y - p.y) / 9.0, 0.0, 1.0)
		var cor := _perfil.cor_submersa * luz * lerpf(1.0, 0.55, fundo)
		cor.a = 1.0
		_mat.set_shader_parameter("cor", cor)
		_mat.set_shader_parameter("fundo", fundo)
		_env.fog_light_color = cor
		_env.fog_density = 2.3 / _perfil.visibilidade
		_env.background_color = cor

func _luz() -> float:
	var ciclo: DayNightCycleManager = _arena.get("ciclo")
	if ciclo == null:
		return 1.0
	return clampf(ciclo.cor_ceu("ceu_horizonte").get_luminance() * 1.5, 0.18, 1.0)

func _entrar(p: Vector3) -> void:
	submersa = true
	var c := _man.corpo_em(p.x, p.z)
	_perfil = c.perfil if c else _man.corpos[0].perfil
	for k in ["fog_enabled", "fog_light_color", "fog_density", "fog_sky_affect", "fog_light_energy", "fog_sun_scatter", "background_mode", "background_color", "background_energy_multiplier"]:
		_salvo[k] = _env.get(k)
	_env.fog_enabled = true
	_env.fog_sky_affect = 1.0
	_env.fog_light_energy = 1.0
	_env.fog_sun_scatter = 0.0
	_env.background_mode = Environment.BG_COLOR
	var ciclo: DayNightCycleManager = _arena.get("ciclo")
	if ciclo:
		ciclo.mostrar_ceu(false)
	Sfx.abafar(true)

func _sair() -> void:
	submersa = false
	for k: String in _salvo:
		_env.set(k, _salvo[k])
	var ciclo: DayNightCycleManager = _arena.get("ciclo")
	if ciclo:
		ciclo.mostrar_ceu(true)
		ciclo.atualizar_agora()
	Sfx.abafar(false)

func _exit_tree() -> void:
	if submersa:
		_sair()
