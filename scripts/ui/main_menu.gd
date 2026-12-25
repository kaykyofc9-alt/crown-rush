extends Node3D
## Lobby do Crown Rush: fundo ilustrado, personagem 3D numa plataforma iluminada,
## barra superior (perfil, moedas, diamantes), menu lateral, modos de jogo e JOGAR.
## As abas (Loja, Personagens, Inventário, Passe, Configurações...) abrem por cima
## mantendo a barra superior; o personagem desliza para o lado conforme a aba.

const TELAS := {
	"loja": "res://scripts/ui/telas/tela_loja.gd",
	"personagens": "res://scripts/ui/telas/tela_personagens.gd",
	"inventario": "res://scripts/ui/telas/tela_inventario.gd",
	"passe": "res://scripts/ui/telas/tela_passe.gd",
	"config": "res://scripts/ui/telas/tela_config.gd",
	"eventos": "res://scripts/ui/telas/tela_info.gd",
	"ranking": "res://scripts/ui/telas/tela_info.gd",
	"missoes": "res://scripts/ui/telas/tela_info.gd",
}

var personagem: CharacterVisual
var entrada: EntradaBenny
var _palco: Node3D
var _cam: Camera3D
var _ui: Control
var _lobby_ui: Array[Control] = []
var _tela: Control
var _arrastando := false
var _giro := 0.0
var _giro_alvo := 0.0
var _x_alvo := 0.0
var _toast: Label
var _lbl_ouro: Label
var _lbl_diam: Label
var _lbl_nome: Label
var _lbl_nivel: Label
var _barra_xp: ProgressBar
var _retrato: TextureRect
var _seletor: Button

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_montar_cena()
	_montar_ui()
	Abertura.mostrar(self)
	Perfil.mudou.connect(atualizar_topo)
	atualizar_topo()
	Diagnostico.mudar_fase("menu")
	MusicManager.transition_to_lobby()
	if Diagnostico.crash_texto != "":
		_mostrar_crash.call_deferred(Diagnostico.crash_texto)
		Diagnostico.crash_texto = ""

# ---------------------------------------------------------------- cena 3D
func _montar_cena() -> void:
	# fundo 2D atrás do 3D: o ambiente usa o canvas (camada -1) como fundo
	var fundo_layer := CanvasLayer.new()
	fundo_layer.layer = -1
	add_child(fundo_layer)
	var fundo := TextureRect.new()
	fundo.texture = load("res://assets/ui/lobby_fundo.jpg")
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fundo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fundo_layer.add_child(fundo)
	var escurece := ColorRect.new()
	escurece.set_anchors_preset(Control.PRESET_FULL_RECT)
	escurece.material = _gradiente_lateral()
	escurece.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fundo_layer.add_child(escurece)
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.75, 1.0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-30, 35, 0)
	sol.light_color = Color(1.0, 0.85, 0.75)
	sol.light_energy = 1.3
	add_child(sol)
	var frente := DirectionalLight3D.new()   # luz de preenchimento vinda da câmera
	frente.rotation_degrees = Vector3(-12, 8, 0)
	frente.light_energy = 0.75
	add_child(frente)
	var contra := DirectionalLight3D.new()   # luz de recorte roxa por trás
	contra.rotation_degrees = Vector3(-15, 200, 0)
	contra.light_color = Color(0.7, 0.4, 1.0)
	contra.light_energy = 1.2
	add_child(contra)
	_palco = Node3D.new()
	add_child(_palco)
	# plataforma circular iluminada em azul
	var base := CylinderMesh.new()
	base.top_radius = 0.78
	base.bottom_radius = 0.86
	base.height = 0.16
	var mb := StandardMaterial3D.new()
	mb.albedo_color = Color(0.08, 0.09, 0.16)
	mb.metallic = 0.6
	mb.roughness = 0.35
	Toon.mesh_instance(base, mb, _palco, Vector3(0, -0.08, 0))
	for i in 2:
		var anel := TorusMesh.new()
		anel.inner_radius = 0.68 - i * 0.24
		anel.outer_radius = 0.75 - i * 0.24
		anel.rings = 48
		var ma := StandardMaterial3D.new()
		ma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ma.albedo_color = Color(0.25, 0.8, 1.0)
		var anel_mi := Toon.mesh_instance(anel, ma, _palco, Vector3(0, 0.005, 0))
		anel_mi.scale = Vector3(1, 0.25, 1)
	var disco := CylinderMesh.new()
	disco.top_radius = 0.68
	disco.bottom_radius = 0.68
	disco.height = 0.01
	var md := StandardMaterial3D.new()
	md.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	md.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	md.albedo_color = Color(0.2, 0.6, 1.0, 0.25)
	Toon.mesh_instance(disco, md, _palco, Vector3(0, 0.004, 0))
	var brilho := OmniLight3D.new()
	brilho.light_color = Color(0.3, 0.7, 1.0)
	brilho.light_energy = 1.6
	brilho.omni_range = 2.2
	brilho.position = Vector3(0, 0.15, 0.4)
	_palco.add_child(brilho)
	personagem = CharacterVisual.new()
	personagem.lobby = true
	_palco.add_child(personagem)
	aplicar_cosmeticos()
	_cam = Camera3D.new()
	_cam.position = Vector3(0, 1.05, 4.1)
	_cam.fov = 36.0
	add_child(_cam)
	_cam.look_at(Vector3(0, 0.86, 0), Vector3.UP)

func _gradiente_lateral() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	float l = smoothstep(0.3, 0.0, UV.x) * 0.7;
	float r = smoothstep(0.72, 1.0, UV.x) * 0.55;
	float t = smoothstep(0.12, 0.0, UV.y) * 0.5;
	COLOR = vec4(0.03, 0.02, 0.1, max(max(l, r), t));
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

## Reconstrói o personagem com a skin equipada (cor da roupa).
func aplicar_cosmeticos() -> void:
	var cor := Catalogo.cor_item(Perfil.equipado_em("skins"))
	if _retrato:
		_retrato.texture = Retratos.jogador()
	personagem.rebuild(cor, cor.darkened(0.15), Perfil.personagem)
	personagem.set_weapon(null)

## Personagens com entrada própria (por enquanto, o Benny). Só ao selecionar, nunca ao abrir o jogo.
func entrada_personagem() -> void:
	if entrada != null and is_instance_valid(entrada):
		entrada.queue_free()
		entrada = null
	if Perfil.personagem == "benny" and personagem.rig != null:
		entrada = EntradaBenny.tocar(self)

## Fração horizontal da tela onde o personagem fica (0,5 = centro).
func posicionar_personagem(fracao: float) -> void:
	var meia := tan(deg_to_rad(_cam.fov * 0.5)) * _cam.position.z * get_viewport().get_visible_rect().size.aspect()
	_x_alvo = (fracao - 0.5) * 2.0 * meia

func _process(delta: float) -> void:
	_giro = lerp_angle(_giro, _giro_alvo, clampf(delta * 10.0, 0.0, 1.0))
	if not _arrastando:
		_giro_alvo = lerp_angle(_giro_alvo, 0.0, delta * 0.6)
	personagem.rotation.y = _giro
	_palco.position.x = lerpf(_palco.position.x, _x_alvo, clampf(delta * 7.0, 0.0, 1.0))
	personagem.update_pose(delta, 0.0, true, Actor.State.GROUND, Actor.Stance.STAND, 0.0, false, false, true)

func _unhandled_input(e: InputEvent) -> void:
	# girar o personagem 360° arrastando o dedo/mouse
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_arrastando = e.pressed
	elif e is InputEventScreenTouch:
		_arrastando = e.pressed
	elif (e is InputEventMouseMotion and _arrastando) or e is InputEventScreenDrag:
		_giro_alvo += e.relative.x * 0.012

# ---------------------------------------------------------------- interface
func _montar_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	BuscaRede.atualizar_lista(self)
	_montar_topo()
	_montar_menu_lateral()
	_montar_direita()
	var versao := Tema.rotulo("Crown Rush v%s" % ProjectSettings.get_setting("application/config/version", "0.4.0"), 13, Color(1, 1, 1, 0.6), false)
	versao.anchor_top = 1.0
	versao.anchor_bottom = 1.0
	versao.offset_left = 16
	versao.offset_top = -26
	_ui.add_child(versao)
	_toast = Tema.rotulo("", 22, Tema.AMARELO)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position = Vector2(-300, -110)
	_toast.custom_minimum_size = Vector2(600, 40)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	_ui.add_child(_toast)

func _pilula(icone: String) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Tema.caixa(Color(0.05, 0.05, 0.12, 0.8), 18, 1, Color(1, 1, 1, 0.15), 4))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	h.add_child(Tema.IconeRect.new(icone, Color.WHITE, 26))
	var l := Tema.rotulo("0", 20)
	l.custom_minimum_size = Vector2(80, 0)
	h.add_child(l)
	return [p, l]

func _icone_botao(icone: String, cb: Callable, tam := 40.0) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(tam, tam)
	var ic := Tema.IconeRect.new(icone, Color.WHITE, tam * 0.7)
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(ic)
	b.pressed.connect(func() -> void:
		Sfx.play("ui")
		cb.call())
	return b

func _montar_topo() -> void:
	var barra := PanelContainer.new()
	barra.set_anchors_preset(Control.PRESET_TOP_WIDE)
	barra.custom_minimum_size = Vector2(0, 58)
	barra.add_theme_stylebox_override("panel", Tema.caixa(Color(0.04, 0.03, 0.1, 0.55), 0, 0, Color.TRANSPARENT, 6))
	_ui.add_child(barra)
	var topo := HBoxContainer.new()
	topo.add_theme_constant_override("separation", 14)
	barra.add_child(topo)
	# cartão de perfil (abre Configurações > Conta)
	var perfil := Button.new()
	perfil.focus_mode = Control.FOCUS_NONE
	perfil.custom_minimum_size = Vector2(232, 46)
	var sb := Tema.caixa(Color(0.3, 0.15, 0.55, 0.85), 6)
	for st in ["normal", "hover", "pressed"]:
		perfil.add_theme_stylebox_override(st, sb)
	perfil.pressed.connect(func() -> void: abrir("config", "conta"))
	var ph := HBoxContainer.new()
	ph.set_anchors_preset(Control.PRESET_FULL_RECT)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	perfil.add_child(ph)
	var av := PanelContainer.new()
	av.add_theme_stylebox_override("panel", Tema.caixa(Color(0.85, 0.85, 0.9), 4, 2, Catalogo.cor_item(Perfil.equipado_em("avatares")), 0))
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_retrato = Retratos.rect(Retratos.jogador(), Vector2(42, 42))
	av.add_child(_retrato)
	ph.add_child(av)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", -2)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(pv)
	_lbl_nome = Tema.rotulo("", 18)
	pv.add_child(_lbl_nome)
	_lbl_nivel = Tema.rotulo("", 13, Tema.TEXTO_2, false)
	pv.add_child(_lbl_nivel)
	_barra_xp = ProgressBar.new()
	_barra_xp.show_percentage = false
	_barra_xp.custom_minimum_size = Vector2(160, 5)
	_barra_xp.add_theme_stylebox_override("background", Tema.caixa(Color(0, 0, 0, 0.5), 2))
	_barra_xp.add_theme_stylebox_override("fill", Tema.caixa(Tema.VERMELHO, 2))
	_barra_xp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(_barra_xp)
	topo.add_child(perfil)
	var o := _pilula("moeda")
	topo.add_child(o[0])
	_lbl_ouro = o[1]
	var d := _pilula("diamante")
	topo.add_child(d[0])
	_lbl_diam = d[1]
	var mais := _icone_botao("mais", func() -> void: abrir("loja", "moedas"), 34)
	var smais := Tema.caixa(Color(0.3, 0.3, 0.45, 0.9), 6)
	for st in ["normal", "hover", "pressed"]:
		mais.add_theme_stylebox_override(st, smais)
	topo.add_child(mais)
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	esp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topo.add_child(esp)
	topo.add_child(_icone_botao("carta", func() -> void: mostrar_toast("Nenhuma mensagem nova.")))
	topo.add_child(_icone_botao("amigos", func() -> void: mostrar_toast("Amigos e convites chegam com o modo online.")))
	topo.add_child(_icone_botao("engrenagem", func() -> void: abrir("config")))
	topo.add_child(Tema.IconeRect.new("wifi", Color.WHITE, 32))
	var m := Control.new()
	m.custom_minimum_size = Vector2(6, 0)
	topo.add_child(m)

func _montar_menu_lateral() -> void:
	var col := VBoxContainer.new()
	col.position = Vector2(14, 70)
	col.add_theme_constant_override("separation", 2)
	_ui.add_child(col)
	_lobby_ui.append(col)
	# banner da temporada
	var banner := Button.new()
	banner.focus_mode = Control.FOCUS_NONE
	banner.custom_minimum_size = Vector2(250, 76)
	var sb := StyleBoxTexture.new()
	sb.texture = _textura_banner()
	for st in ["normal", "hover", "pressed"]:
		banner.add_theme_stylebox_override(st, sb)
	banner.pressed.connect(func() -> void: abrir("passe"))
	var bt := VBoxContainer.new()
	bt.set_anchors_preset(Control.PRESET_FULL_RECT)
	bt.alignment = BoxContainer.ALIGNMENT_CENTER
	bt.add_theme_constant_override("separation", -6)
	bt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(bt)
	var l1 := Tema.rotulo("TEMPORADA 1   ", 16)
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bt.add_child(l1)
	var l2 := Tema.rotulo("YAMATŌ   ", 34)
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bt.add_child(l2)
	var sak := Tema.IconeRect.new("estrela", Color(1, 0.75, 0.9), 44)
	sak.position = Vector2(14, 16)
	banner.add_child(sak)
	col.add_child(banner)
	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 6)
	col.add_child(esp)
	for it in [["carrinho", "LOJA", "loja"], ["pessoa", "PERSONAGENS", "personagens"], ["mochila", "INVENTÁRIO", "inventario"],
			["ingresso", "PASSE", "passe"], ["calendario", "EVENTOS", "eventos"], ["trofeu", "RANKING", "ranking"], ["check", "MISSÕES", "missoes"]]:
		var b := Tema.botao("        " + it[1], "menu", 22)
		b.custom_minimum_size = Vector2(250, 42)
		var ic := Tema.IconeRect.new(it[0], Color.WHITE, 26)
		ic.position = Vector2(8, 8)
		b.add_child(ic)
		var alvo: String = it[2]
		b.pressed.connect(func() -> void: abrir(alvo))
		col.add_child(b)
		if alvo == "passe":
			var n := Perfil.recompensas_disponiveis()
			if n > 0:
				var badge := Tema.rotulo(" %d " % n, 14)
				badge.add_theme_stylebox_override("normal", Tema.caixa(Tema.VERMELHO, 9))
				badge.position = Vector2(140, 10)
				b.add_child(badge)
	Tema.entrar(col, Vector2(-40, 0))

func _textura_banner() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0.9, 0.25, 0.55))
	g.set_color(1, Color(0.32, 0.12, 0.72))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 80
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(1, 1)
	return t

func _cartao_modo(titulo: String, sub: String, ativo: bool, cor: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(250, 64)
	var sb := Tema.caixa(Color(cor, 0.88), 6, 2, Color(1, 1, 1, 0.8) if ativo else Color(1, 1, 1, 0.12))
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	var v := VBoxContainer.new()
	v.position = Vector2(12, 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -4)
	b.add_child(v)
	v.add_child(Tema.rotulo(titulo, 24))
	v.add_child(Tema.rotulo(sub, 13, Tema.TEXTO_2, false))
	if not ativo:
		b.modulate = Color(1, 1, 1, 0.75)
	return b

var _cartoes_br: VBoxContainer
## Tamanho da partida: clássico (50) ou intenso (100). Toque para escolher.
func _montar_cartoes_br() -> void:
	for c in _cartoes_br.get_children():
		_cartoes_br.remove_child(c)
		c.queue_free()
	for n: int in Settings.TAMANHOS:
		var m: ModoConfig = load(MatchController.MODOS[n])
		var ativo := Settings.participantes == n
		var c := _cartao_modo(m.nome.trim_prefix("BATTLE ROYALE "), m.detalhe, ativo, Color(0.28, 0.2, 0.62) if n == 50 else Color(0.62, 0.16, 0.2))
		c.name = "BR%d" % n
		c.pressed.connect(func() -> void:
			if Settings.participantes == n:
				return
			Settings.participantes = n
			Settings.save_settings()
			_montar_cartoes_br.call_deferred())
		_cartoes_br.add_child(c)

func _montar_direita() -> void:
	var col := VBoxContainer.new()
	col.anchor_left = 1.0
	col.anchor_right = 1.0
	col.anchor_top = 1.0
	col.anchor_bottom = 1.0
	col.offset_left = -282
	col.offset_right = -16
	col.offset_top = -432
	col.add_theme_constant_override("separation", 8)
	_ui.add_child(col)
	_lobby_ui.append(col)
	_cartoes_br = VBoxContainer.new()
	_cartoes_br.add_theme_constant_override("separation", 8)
	col.add_child(_cartoes_br)
	_montar_cartoes_br()
	var c4 := _cartao_modo("4x4", "DOIS TIMES DE 4 • TOQUE PARA JOGAR", true, Color(0.15, 0.3, 0.68))
	c4.name = "Quatro"
	c4.pressed.connect(_jogar_4x4)
	col.add_child(c4)
	_seletor = Tema.botao("", "escuro", 17)
	_seletor.custom_minimum_size = Vector2(250, 52)
	_seletor.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_seletor.pressed.connect(_escolher_mapa)
	var seta := Tema.IconeRect.new("seta_baixo", Color.WHITE, 20)
	seta.position = Vector2(218, 16)
	_seletor.add_child(seta)
	col.add_child(_seletor)
	_atualizar_seletor()
	var emote := Tema.botao("EMOTE", "escuro", 16)
	emote.custom_minimum_size = Vector2(250, 38)
	emote.pressed.connect(func() -> void: personagem.emote(Perfil.equipado_em("emotes")))
	col.add_child(emote)
	var jogar := Tema.botao("JOGAR", "primario", 40)
	jogar.custom_minimum_size = Vector2(250, 72)
	jogar.pressed.connect(_jogar)
	col.add_child(jogar)
	Tema.entrar(col, Vector2(40, 0))

func _atualizar_seletor() -> void:
	_seletor.text = " BR – %s\n %s" % [Settings.MAPS[Settings.map_id], {"solo": "Solo", "duo": "Duo", "squad": "Squad"}.get(Perfil.modo, "Solo")]

func _escolher_mapa() -> void:
	var fundo := ColorRect.new()
	fundo.color = Color(0, 0, 0, 0.35)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(fundo)
	var pop := Tema.painel(14)
	pop.anchor_left = 1.0
	pop.anchor_right = 1.0
	pop.anchor_top = 1.0
	pop.anchor_bottom = 1.0
	pop.offset_left = -560
	pop.offset_top = -430
	pop.custom_minimum_size = Vector2(280, 0)
	fundo.add_child(pop)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	pop.add_child(v)
	v.add_child(Tema.rotulo("MAPA", 18, Tema.AMARELO))
	for id in Settings.MAPS:
		var b := Tema.botao(Settings.MAPS[id], "aba", 18)
		Tema.selecionar(b, id == Settings.map_id)
		var mid: String = id
		b.pressed.connect(func() -> void:
			Settings.map_id = mid
			Settings.save_settings()
			_atualizar_seletor()
			fundo.queue_free())
		v.add_child(b)
	v.add_child(Tema.rotulo("MODO", 18, Tema.AMARELO))
	for m in [["solo", "Solo"], ["duo", "Duo • em breve"], ["squad", "Squad • em breve"]]:
		var b := Tema.botao(m[1], "aba", 18)
		Tema.selecionar(b, m[0] == Perfil.modo)
		var mm: String = m[0]
		b.disabled = mm != "solo"
		b.pressed.connect(func() -> void:
			Perfil.modo = mm
			Perfil.salvar()
			_atualizar_seletor()
			fundo.queue_free())
		v.add_child(b)
	var fechar := Tema.botao("FECHAR", "escuro", 16)
	fechar.pressed.connect(fundo.queue_free)
	v.add_child(fechar)
	Tema.entrar(pop, Vector2(0, 20))

func atualizar_topo() -> void:
	_lbl_nome.text = Perfil.nome
	_lbl_nivel.text = "Nv. %d" % Perfil.nivel
	_barra_xp.max_value = Perfil.XP_POR_NIVEL
	_barra_xp.value = Perfil.xp
	_lbl_ouro.text = milhar(Perfil.ouro)
	_lbl_diam.text = milhar(Perfil.diamantes)

static func milhar(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

func mostrar_toast(t: String) -> void:
	_toast.text = t
	var tw := _toast.create_tween()
	tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.0)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)

## Janela de confirmação (compras etc.).
func confirmar(texto: String, ok: Callable) -> void:
	var fundo := ColorRect.new()
	fundo.color = Color(0, 0, 0, 0.55)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(fundo)
	var p := Tema.painel(22)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -230
	p.offset_top = -110
	p.custom_minimum_size = Vector2(460, 0)
	fundo.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	var l := Tema.rotulo(texto, 20, Color.WHITE, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(410, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var nao := Tema.botao("CANCELAR", "escuro", 18)
	nao.custom_minimum_size = Vector2(170, 48)
	nao.pressed.connect(fundo.queue_free)
	h.add_child(nao)
	var sim := Tema.botao("CONFIRMAR", "primario", 18)
	sim.custom_minimum_size = Vector2(170, 48)
	sim.pressed.connect(func() -> void:
		fundo.queue_free()
		ok.call())
	h.add_child(sim)
	Tema.entrar(p, Vector2(0, 20))

## Diagnóstico: o jogo fechou sozinho na última vez. Mostra o registro para o jogador copiar.
func _mostrar_crash(texto: String) -> void:
	var fundo := ColorRect.new()
	fundo.color = Color(0, 0, 0, 0.7)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(fundo)
	var p := Tema.painel(18)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 60
	p.offset_right = -60
	p.offset_top = 30
	p.offset_bottom = -30
	fundo.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(Tema.rotulo("O JOGO FECHOU SOZINHO NA ÚLTIMA VEZ", 20, Tema.AMARELO))
	var dica := Tema.rotulo("Toque em COPIAR e cole na conversa (ou tire um print desta tela).", 15, Color.WHITE, false)
	v.add_child(dica)
	var caixa := TextEdit.new()
	caixa.text = texto
	caixa.editable = false
	caixa.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caixa.add_theme_font_size_override("font_size", 14)
	caixa.add_theme_color_override("font_readonly_color", Color(0.92, 0.94, 1.0))
	caixa.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(caixa)
	caixa.scroll_vertical = 99999
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var copiar := Tema.botao("COPIAR", "primario", 18)
	copiar.custom_minimum_size = Vector2(200, 48)
	copiar.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(texto)
		mostrar_toast("Copiado!"))
	h.add_child(copiar)
	var fechar := Tema.botao("FECHAR", "escuro", 18)
	fechar.custom_minimum_size = Vector2(200, 48)
	fechar.pressed.connect(fundo.queue_free)
	h.add_child(fechar)

# ---------------------------------------------------------------- navegação
func abrir(nome: String, sub := "") -> void:
	if nome == "missoes":
		nome = "passe"
		sub = "missoes"
	fechar_tela()
	var scr: GDScript = load(TELAS[nome])
	_tela = scr.new()
	_tela.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tela.offset_top = 62
	_tela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_tela)
	_ui.move_child(_tela, 1)
	for c in _lobby_ui:
		c.visible = false
	_tela.call("setup", self, nome, sub)
	Tema.entrar(_tela, Vector2(30, 0))

func fechar_tela() -> void:
	if _tela:
		_tela.queue_free()
		_tela = null
	for c in _lobby_ui:
		c.visible = true
	posicionar_personagem(0.5)
	_palco.visible = true

## Mostra/esconde o personagem 3D (algumas abas não o usam).
func mostrar_personagem(on: bool) -> void:
	_palco.visible = on

## Procura jogadores; sem servidor ou sem ninguém, vira a partida com bots (ver BuscaPartida).
## O modo de 100 só existe com bots.
func _jogar() -> void:
	if Settings.participantes == 50 and Settings.map_id == "yamato":
		_ui.add_child(BuscaPartida.new())
	else:
		TelaCarregando.iniciar(get_tree(), "res://scenes/match.tscn")

func _jogar_4x4() -> void:
	var b := BuscaPartida.new()
	b.modo = "4x4"
	_ui.add_child(b)

## Botão voltar do Android: fecha a aba aberta; no lobby, sai do jogo.
func voltar() -> void:
	if is_instance_valid(entrada) and not entrada._acabou:
		entrada.pular()
		return
	for c in _ui.get_children():
		if c is BuscaPartida:
			c.cancelar()
			return
	if _tela:
		fechar_tela()
	else:
		get_tree().quit()
