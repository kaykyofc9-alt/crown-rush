class_name CharacterVisual
extends Node3D
## Personagem provisório feito de primitivas (estilo cartoon), com animação
## procedural. O controlador (Actor) só chama update_pose(): trocar este nó
## por um modelo .glb com AnimationTree não exige mexer na movimentação.

const SKIN := Color(1.0, 0.82, 0.66)

var hoodie := Color(1.0, 0.54, 0.17)   # laranja da Kora
var pants := Color(0.2, 0.42, 0.95)
var boots := Color(0.97, 0.97, 1.0)

var _root: Node3D        # gira para deitar / queda livre
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _weapon_holder: Node3D
var _weapon_model: Node3D
var _crown: Node3D
var _planador: Node3D
var _asas: Array[MeshInstance3D] = []
var _phase := 0.0
var _land_squash := 0.0
var _recoil := 0.0
var _lie := 0.0
var _current_weapon_id := ""

var skin := SKIN
var dirigindo := false
var volante := 0.0
## Pisadas detectadas na animação: [lado (0 esq, 1 dir), força 0..1]. O Actor consome.
var pisadas: Array = []
var _pe_alto := [false, false]
var _pe_y := [0.0, 0.0]
var _pe_desce := [0.0, 0.0]
var _pe_ant: Array = []
var _pe_base := []          # [tornozelo e, ponta e, tornozelo d, ponta d] no repouso
var estilo := ""

# Ghost com esqueleto (jogador e bots): animação procedural em GhostRig
var rig: GhostRig
var lobby := false
var vel_local := Vector3.ZERO
var vel_y := 0.0
## Queda livre: 0 = de barriga, 1 = mergulho de cabeça.
var mergulho := 0.0
var banco_asa := 0.0
var tempo_abertura := 0.4
var abertura := 0.0
var sliding := false
var nado := 0                      # 0 = não, 1 = na superfície, 2 = mergulhado
## Pulo de obstáculo: progresso 0..1 (negativo = não), onde a mão apoia (espaço local) e se sobe em cima.
var vault := -1.0
var vault_mao := Vector3.ZERO     # no mundo
var rolar := -1.0                 # rolamento de queda alta: tempo do clipe (s)
var rolar_ang := 0.0
var drone := 0.0                  # pendurado no drone (0..1) e alça no espaço do personagem
var drone_mao := Vector3.ZERO
var vault_subir := false
var vault_escalada := false
var segurando := ""
var usando := ""
var recarga := -1.0

## Corpo com proporções humanas (~1,8 m), montado em código. Cada segmento articulado
## (quadril, pernas, tronco, cabeça, braços) é UMA malha com cores por vértice, guardada em
## cache: 50 personagens custam ~7 chamadas de desenho cada.
## estilo "ghost": personagem do jogador (cabelo cacheado escuro, jaqueta roxa de gola alta,
## calça cargo roxa com bolsos, coturnos pretos). Vazio = bots (moletom com capuz e tênis).
const HIPS_Y := 0.95
const HIPS_CROUCH := 0.62
const ARM_LEN := 0.62
static var _seg_cache := {}
static var _mat_corpo: StandardMaterial3D

func build(hoodie_color: Color, pants_color := Color(0.2, 0.42, 0.95), p_estilo := "") -> void:
	hoodie = hoodie_color
	pants = pants_color
	estilo = p_estilo
	if GhostRig.PERSONAGENS.has(estilo.trim_suffix("_bot")) and ResourceLoader.exists(GhostRig.CENA_JOGADOR):
		_montar_rig()
		return
	var tons := [Color(0.94, 0.76, 0.6), Color(0.78, 0.57, 0.42), Color(0.55, 0.37, 0.25), Color(0.36, 0.24, 0.17)]
	skin = tons[absi(hash(hoodie.to_html())) % tons.size()]
	boots = Color(0.92, 0.92, 0.94)
	if estilo == "ghost":
		hoodie = Color(0.25, 0.12, 0.36)
		pants = Color(0.33, 0.2, 0.46)
		boots = Color(0.08, 0.08, 0.09)
		skin = Color(0.62, 0.42, 0.3)
	_root = Node3D.new()
	add_child(_root)
	_hips = Node3D.new()
	_hips.position = Vector3(0, HIPS_Y, 0)
	_root.add_child(_hips)
	_segmento(_hips, "quadril")
	_leg_l = _pivo(_hips, Vector3(-0.1, -0.02, 0), "perna_e")
	_leg_r = _pivo(_hips, Vector3(0.1, -0.02, 0), "perna_d")
	_torso = Node3D.new()
	_hips.add_child(_torso)
	_segmento(_torso, "tronco")
	_head = _pivo(_torso, Vector3(0, 0.62, 0), "cabeca")
	_arm_l = _pivo(_torso, Vector3(-0.215, 0.5, 0), "braco_e")
	_arm_r = _pivo(_torso, Vector3(0.215, 0.5, 0), "braco_d")
	_weapon_holder = Node3D.new()
	_weapon_holder.position = Vector3(0, -ARM_LEN, 0.03)
	# +Z da arma passa a apontar ao longo do braço (que aponta para -Y local).
	_weapon_holder.rotation.x = PI * 0.5
	_arm_r.add_child(_weapon_holder)
	_crown = _make_crown()
	_crown.position = Vector3(0, 0.27, 0)
	_crown.scale = Vector3.ONE * 0.75
	_crown.visible = false
	_head.add_child(_crown)
	_montar_planador(hoodie)

## Ghost de verdade (modelo do Tripo com esqueleto próprio). Bots usam a malha leve e
## uma skin do catálogo; o jogador usa a skin equipada.
func _montar_rig() -> void:
	var bot := estilo.ends_with("_bot")
	var cor := hoodie
	if bot:
		var skins := Catalogo.da_categoria("skins")
		var it: Dictionary = skins[absi(hash(hoodie.to_html())) % skins.size()]
		cor = it.cor
	var padrao := cor.is_equal_approx(Catalogo.cor_item("skin_ghost"))
	rig = GhostRig.new()
	rig.personagem = estilo.trim_suffix("_bot")
	add_child(rig)
	rig.montar(bot, cor, padrao)
	rig.lobby = lobby
	_weapon_holder = Node3D.new()
	add_child(_weapon_holder)
	_crown = _make_crown()
	_crown.scale = Vector3.ONE * 0.75
	_crown.visible = false
	add_child(_crown)
	_montar_planador(cor)
	_root = rig

## Refaz o corpo com outras cores (skins no lobby).
func rebuild(hoodie_color: Color, pants_color: Color, p_estilo := "") -> void:
	for c in get_children():
		c.queue_free()
	_root = null
	rig = null
	_weapon_model = null
	_current_weapon_id = ""
	build(hoodie_color, pants_color, p_estilo)

func _pivo(parent: Node3D, pos: Vector3, seg: String) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	_segmento(n, seg)
	return n

func _segmento(parent: Node3D, seg: String) -> void:
	var chave := "%s|%s|%s|%s|%s|%s" % [estilo, seg, hoodie.to_html(), pants.to_html(), skin.to_html(), boots.to_html()]
	if not _seg_cache.has(chave):
		_seg_cache[chave] = _montar(seg)
	var mi := MeshInstance3D.new()
	mi.mesh = _seg_cache[chave]
	mi.material_override = _material()
	parent.add_child(mi)

static func _material() -> StandardMaterial3D:
	if _mat_corpo == null:
		_mat_corpo = StandardMaterial3D.new()
		_mat_corpo.vertex_color_use_as_albedo = true
		_mat_corpo.vertex_color_is_srgb = true
		_mat_corpo.roughness = 0.85
		_mat_corpo.rim_enabled = true
		_mat_corpo.rim = 0.15
		_mat_corpo.rim_tint = 0.6
	return _mat_corpo

# ---------------------------------------------------------------- montagem dos segmentos
var _st: SurfaceTool

func _forma(m: PrimitiveMesh, xf: Transform3D, cor: Color) -> void:
	var a := m.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	for i in ix:
		_st.set_normal((nb * ns[i]).normalized())
		_st.set_color(cor)
		_st.add_vertex(xf * vs[i])

func _esfera(c: Vector3, r: Vector3, cor: Color, seg := 12) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = seg
	m.rings = maxi(seg / 2, 4)
	_forma(m, Transform3D(Basis.from_scale(r), c), cor)

func _capsula(a: Vector3, b: Vector3, r: float, cor: Color, achata := Vector2.ONE) -> void:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(a.distance_to(b) + r * 2.0, r * 2.0 + 0.001)
	m.radial_segments = 10
	m.rings = 3
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK).normalized() if absf(y.dot(Vector3.BACK)) < 0.9 else y.cross(Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var bs := Basis(x * achata.x, y, z * achata.y)
	_forma(m, Transform3D(bs, (a + b) * 0.5), cor)

func _caixa(c: Vector3, s: Vector3, cor: Color, rot := Basis()) -> void:
	var m := BoxMesh.new()
	m.size = s
	_forma(m, Transform3D(rot, c), cor)

func _cilindro(c: Vector3, r0: float, r1: float, h: float, cor: Color, rot := Basis()) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = h
	m.radial_segments = 10
	m.rings = 1
	_forma(m, Transform3D(rot, c), cor)

func _montar(seg: String) -> ArrayMesh:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ghost := estilo == "ghost"
	var escuro := hoodie.darkened(0.25)
	match seg:
		"quadril":
			_caixa(Vector3(0, -0.02, 0), Vector3(0.32, 0.16, 0.2), pants)
			_caixa(Vector3(0, 0.05, 0), Vector3(0.33, 0.04, 0.21), Color(0.12, 0.1, 0.09) if ghost else pants.darkened(0.2))  # cinto
		"perna_e", "perna_d":
			var lado := -1.0 if seg == "perna_e" else 1.0
			_capsula(Vector3(0, -0.02, 0), Vector3(0, -0.46, 0.01), 0.085, pants, Vector2(1.0, 1.05))   # coxa
			_capsula(Vector3(0, -0.5, 0.01), Vector3(0, -0.84, -0.01), 0.064, pants)                     # canela
			_esfera(Vector3(0, -0.48, 0.03), Vector3(0.07, 0.06, 0.06), pants.darkened(0.08), 8)         # joelho
			if ghost:
				_caixa(Vector3(lado * 0.085, -0.3, 0.0), Vector3(0.04, 0.13, 0.12), pants.darkened(0.15))   # bolso cargo
				_caixa(Vector3(lado * 0.1, -0.24, 0.0), Vector3(0.03, 0.03, 0.13), pants.darkened(0.25))    # aba
				_cilindro(Vector3(0, -0.8, 0.0), 0.078, 0.072, 0.18, boots)                               # cano do coturno
				_caixa(Vector3(0, -0.9, 0.04), Vector3(0.11, 0.09, 0.27), boots)
				_caixa(Vector3(0, -0.945, 0.04), Vector3(0.115, 0.025, 0.28), Color(0.03, 0.03, 0.03))     # sola
				for i in 4:
					_caixa(Vector3(0, -0.74 - i * 0.035, 0.07), Vector3(0.05, 0.008, 0.01), Color(0.25, 0.25, 0.27))  # cadarço
			else:
				_caixa(Vector3(0, -0.9, 0.04), Vector3(0.1, 0.085, 0.26), boots)                          # tênis
				_caixa(Vector3(0, -0.94, 0.04), Vector3(0.105, 0.025, 0.27), boots.darkened(0.3))
		"tronco":
			var jaqueta := hoodie
			_capsula(Vector3(0, 0.08, 0), Vector3(0, 0.26, 0), 0.135, jaqueta, Vector2(1.18, 0.85))   # abdômen
			_capsula(Vector3(0, 0.3, 0), Vector3(0, 0.44, 0), 0.165, jaqueta, Vector2(1.3, 0.78))     # peito
			for x in [-0.2, 0.2]:
				_esfera(Vector3(x, 0.49, 0), Vector3(0.075, 0.07, 0.075), jaqueta, 10)               # ombros
			_cilindro(Vector3(0, 0.6, 0), 0.05, 0.045, 0.1, skin)                                    # pescoço
			_caixa(Vector3(0, 0.02, 0), Vector3(0.3, 0.06, 0.2), escuro)                              # barra
			if ghost:
				_cilindro(Vector3(0, 0.59, 0), 0.085, 0.075, 0.12, jaqueta.darkened(0.12))            # gola alta
				_caixa(Vector3(0, 0.3, 0.125), Vector3(0.016, 0.5, 0.012), Color(0.75, 0.75, 0.8))     # zíper
				for x in [-0.09, 0.09]:
					_caixa(Vector3(x, 0.15, 0.115), Vector3(0.1, 0.07, 0.02), jaqueta.darkened(0.1))   # bolsos
			else:
				_esfera(Vector3(0, 0.56, -0.1), Vector3(0.12, 0.1, 0.07), escuro, 10)                  # capuz caído
				_caixa(Vector3(0, 0.14, 0.12), Vector3(0.2, 0.09, 0.02), escuro)                       # bolso canguru
				for x in [-0.04, 0.04]:
					_caixa(Vector3(x, 0.45, 0.14), Vector3(0.008, 0.12, 0.008), Color(0.92, 0.92, 0.92))  # cordões
		"cabeca":
			_esfera(Vector3(0, 0.1, 0), Vector3(0.095, 0.118, 0.105), skin, 14)                       # crânio
			_esfera(Vector3(0, 0.035, 0.03), Vector3(0.075, 0.06, 0.08), skin, 10)                     # mandíbula
			_caixa(Vector3(0, 0.085, 0.105), Vector3(0.024, 0.04, 0.03), skin.darkened(0.06), Basis(Vector3.RIGHT, -0.25))  # nariz
			for x in [-0.098, 0.098]:
				_esfera(Vector3(x, 0.09, 0.0), Vector3(0.016, 0.03, 0.02), skin.darkened(0.08), 6)     # orelhas
			for x in [-0.036, 0.036]:
				_esfera(Vector3(x, 0.115, 0.088), Vector3(0.016, 0.011, 0.01), Color(0.96, 0.96, 0.95), 8)  # olhos
				_esfera(Vector3(x, 0.115, 0.096), Vector3(0.008, 0.008, 0.006), Color(0.1, 0.07, 0.05), 6)
				_caixa(Vector3(x, 0.14, 0.094), Vector3(0.035, 0.008, 0.01), Color(0.08, 0.06, 0.05))  # sobrancelhas
			_caixa(Vector3(0, 0.045, 0.1), Vector3(0.035, 0.006, 0.01), skin.darkened(0.3))           # boca
			var cabelo := Color(0.06, 0.045, 0.04) if ghost else Color(0.2, 0.13, 0.08).lerp(Color(0.05, 0.04, 0.03), fmod(absf(hoodie.h * 7.0), 1.0))
			if ghost:
				var rng := RandomNumberGenerator.new()
				rng.seed = 11
				for i in 70:
					var a := rng.randf() * TAU
					var e := rng.randf_range(0.1, 1.0)
					var d := Vector3(sin(a) * sqrt(1.0 - e * e), e, cos(a) * sqrt(1.0 - e * e))
					if d.z > 0.55 and d.y < 0.6:
						continue   # testa e rosto livres
					var p := Vector3(0, 0.11, -0.005) + d * Vector3(0.1, 0.12, 0.11)
					_esfera(p, Vector3.ONE * rng.randf_range(0.028, 0.04), cabelo, 6)
			else:
				_esfera(Vector3(0, 0.15, -0.012), Vector3(0.1, 0.085, 0.104), cabelo, 12)              # cabelo curto
		"braco_e", "braco_d":
			var manga := hoodie
			_capsula(Vector3(0, -0.02, 0), Vector3(0, -0.29, 0), 0.055, manga)                         # braço
			_capsula(Vector3(0, -0.32, 0), Vector3(0, -0.53, 0.01), 0.046, manga)                      # antebraço
			_cilindro(Vector3(0, -0.55, 0.01), 0.048, 0.05, 0.04, manga.darkened(0.2))                  # punho da manga
			_esfera(Vector3(0, -0.6, 0.015), Vector3(0.04, 0.055, 0.025), skin, 8)                     # mão
			_esfera(Vector3(0.03 if seg == "braco_d" else -0.03, -0.585, 0.03), Vector3(0.015, 0.03, 0.015), skin, 6)  # polegar
	var m := _st.commit()
	_st = null
	return m

func _limb(parent: Node3D, pos: Vector3, radius: float, length: float, color: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = length
	Toon.mesh_instance(c, Toon.mat(color), pivot, Vector3(0, -length * 0.5, 0))
	return pivot

func _make_crown() -> Node3D:
	var n := Node3D.new()
	var gold := Toon.mat(Color(1.0, 0.79, 0.24), 0.6)
	var band := CylinderMesh.new()
	band.top_radius = 0.17
	band.bottom_radius = 0.17
	band.height = 0.1
	Toon.mesh_instance(band, gold, n)
	var spike := PrismMesh.new()
	spike.size = Vector3(0.1, 0.16, 0.05)
	for i in 5:
		var a := TAU * i / 5.0
		var m := Toon.mesh_instance(spike, gold, n, Vector3(sin(a) * 0.16, 0.12, cos(a) * 0.16))
		m.rotation.y = a
	return n

## Duas cópias espelhadas da mesma meia-asa e uma armação. Dobram na
## quilha, sem reconstruir vértices por quadro. +Z é o nariz do planador.
static var _tecidos := {}
static var _armacao: ArrayMesh
static var _material_asa: StandardMaterial3D
const QUILHA := Vector3(0, 2.63, 0)
const CARVAO := Color("191a36")
const OURO := Color("ffb72e")
const GELO := Color("f4fcff")

func _montar_planador(cor: Color) -> void:
	if _material_asa == null:
		_material_asa = StandardMaterial3D.new()
		_material_asa.vertex_color_use_as_albedo = true
		_material_asa.vertex_color_is_srgb = true
		_material_asa.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material_asa.cull_mode = BaseMaterial3D.CULL_DISABLED
		_armacao = _estrutura()
	var chave := cor.to_html()
	if not _tecidos.has(chave):
		_tecidos[chave] = _meia_asa(cor)
	_planador = Node3D.new()
	_planador.visible = false
	add_child(_planador)
	_asas.clear()
	abertura = 0.0
	_parte_asa(_armacao)
	for i in 2:
		var asa := _parte_asa(_tecidos[chave])
		asa.position = QUILHA
		_asas.append(asa)

func _parte_asa(malha: ArrayMesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	mi.material_override = _material_asa
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_planador.add_child(mi)
	return mi

static func _tubo(j: LootPickup._Junta, a: Vector3, b: Vector3, r: float, cor: Color) -> void:
	var d := b - a
	var tubo := CylinderMesh.new()
	tubo.height = d.length()
	tubo.top_radius = r
	tubo.bottom_radius = r
	tubo.radial_segments = 6
	tubo.rings = 0
	j.add(tubo, cor, Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (a + b) * 0.5))

static func _estrutura() -> ArrayMesh:
	var j := LootPickup._Junta.new()
	var barra := GhostRig.BARRA
	_tubo(j, barra - Vector3.RIGHT * 0.65, barra + Vector3.RIGHT * 0.65, 0.033, CARVAO)
	_tubo(j, QUILHA + Vector3(0, -0.13, -1.28), QUILHA + Vector3(0, 0.15, 1.69), 0.055, CARVAO)
	for lado: float in [-1.0, 1.0]:
		var ponta := barra + Vector3.RIGHT * lado * 0.61
		var topo := QUILHA + Vector3(0, 0.015, 0.32)
		_tubo(j, ponta, topo, 0.032, Color("a5bada"))
		_tubo(j, ponta, ponta.lerp(topo, 0.16), 0.049, OURO)
		_tubo(j, barra + Vector3.RIGHT * lado * 0.22, barra + Vector3.RIGHT * lado * 0.44, 0.041, OURO)
		# Tiras da suspensão prendem o tronco à quilha.
		_tubo(j, Vector3(0.14 * lado, 1.24, 0.02), QUILHA + Vector3(0, -0.05, -0.33), 0.026, CARVAO)
	return j.st.commit()

static func _painel(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, cor: Color) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(cor)
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)

static func _meia_asa(cor: Color) -> ArrayMesh:
	var j := LootPickup._Junta.new()
	# Bordo traseiro recortado em três arcos. A costura clara acompanha as pontas.
	var cauda := PackedVector3Array([
		Vector3(0, -0.12, -1.29), Vector3(0.42, -0.09, -0.69),
		Vector3(0.74, -0.12, -0.58), Vector3(1.13, -0.21, -0.98),
		Vector3(1.37, -0.13, -0.66), Vector3(1.68, -0.15, -0.72),
		Vector3(1.94, -0.27, -1.19), Vector3(2.21, -0.17, -0.96),
		Vector3(2.48, -0.19, -1.12), Vector3(2.87, -0.24, -1.46)])
	var nariz := Vector3(0, 0.15, 1.7)
	var ponta := cauda[-1]
	var cotovelo := Vector3(2.21, -0.09, -0.22)
	var tecido := cor.lightened(0.12)
	for i in range(1, cauda.size()):
		var a := cauda[i - 1]
		var b := cauda[i]
		var c := _bordo(nariz, cotovelo, ponta, b.x)
		var d := _bordo(nariz, cotovelo, ponta, a.x)
		var tom := tecido if i % 3 == 1 else (cor if i % 3 == 2 else cor.darkened(0.21))
		# Faixas de cor alinhadas às nervuras, com vinco no meio do tecido.
		var v := a.lerp(d, 0.57) + Vector3.UP * 0.085 * (1.0 - a.x / ponta.x)
		var w := b.lerp(c, 0.57) + Vector3.UP * 0.085 * (1.0 - b.x / ponta.x)
		_painel(j.st, a, b, b.lerp(w, 0.16), a.lerp(v, 0.16), CARVAO)
		_painel(j.st, a.lerp(v, 0.16), b.lerp(w, 0.16), b.lerp(w, 0.28), a.lerp(v, 0.28), OURO)
		_painel(j.st, a.lerp(v, 0.28), b.lerp(w, 0.28), w, v, tom)
		_painel(j.st, v, w, w.lerp(c, 0.62), v.lerp(d, 0.62), tom.lightened(0.11))
		_painel(j.st, v.lerp(d, 0.62), w.lerp(c, 0.62), w.lerp(c, 0.8), v.lerp(d, 0.8), GELO)
		_painel(j.st, v.lerp(d, 0.8), w.lerp(c, 0.8), c, d, CARVAO)
		if i % 3 == 0 and i < cauda.size() - 1:
			_tubo(j, b, w, 0.018, CARVAO)
			_tubo(j, w, c, 0.018, CARVAO)
	_tubo(j, nariz, cotovelo, 0.046, CARVAO)
	_tubo(j, cotovelo, ponta, 0.046, CARVAO)
	_tubo(j, cotovelo.lerp(ponta, 0.72), ponta, 0.055, OURO)
	_tubo(j, nariz, nariz.lerp(cotovelo, 0.1), 0.063, OURO)
	return j.st.commit()

static func _bordo(nariz: Vector3, cotovelo: Vector3, ponta: Vector3, x: float) -> Vector3:
	if x < cotovelo.x:
		return nariz.lerp(cotovelo, x / cotovelo.x)
	return cotovelo.lerp(ponta, inverse_lerp(cotovelo.x, ponta.x, x))

func _animar_planador(delta: float, aberto: bool) -> void:
	if not aberto and abertura <= 0.0:
		return
	abertura = move_toward(abertura, 1.0 if aberto else 0.0, delta / (maxf(tempo_abertura, 0.01) if aberto else 0.26))
	_planador.visible = abertura > 0.0
	# Girar corpo e barra juntos em torno do quadril, inclusive no mergulho.
	var k := smoothstep(0.0, 1.0, abertura)
	var giro := Basis(Vector3.BACK, banco_asa * k) * Basis(Vector3.RIGHT, mergulho * 0.24 if aberto else 0.0)
	var pivo := Vector3.UP * 0.95
	var xf := Transform3D(giro, pivo - giro * pivo)
	if rig:
		rig.transform = xf
	else:
		_root.rotation.z = banco_asa * k
	var escala := lerpf(0.035, 1.0, smoothstep(0.0, 0.56, abertura))
	_planador.transform = xf * Transform3D(Basis.from_scale(Vector3.ONE * escala), pivo * (1.0 - escala))
	var dobra := (1.0 - k) * 1.38 - sin(k * PI) * 0.13
	for i in 2:
		var lado := 1.0 if i == 0 else -1.0
		_asas[i].basis = Basis(Vector3.BACK, lado * dobra) * Basis.from_scale(Vector3(lado, 1, 1))

## Nível de detalhe da arma na mão (o jogador local usa mais; ver Actor).
var detalhe_arma := 1.0

func set_weapon(data: WeaponData) -> void:
	var id := data.id if data != null else ""
	if id == _current_weapon_id:
		return
	_current_weapon_id = id
	if _weapon_model:
		_weapon_model.visible = false
		_weapon_model.queue_free()
		_weapon_model = null
	if data == null:
		_weapon_holder.visible = false
		if rig:
			rig.arma = -1
			rig.arma_visivel = false
		return
	_weapon_model = WeaponModels.build(data, detalhe_arma)
	_weapon_holder.add_child(_weapon_model)
	if rig:
		rig.arma = data.kind

func set_crown(on: bool) -> void:
	if _crown:
		_crown.visible = on

func muzzle_position() -> Vector3:
	if _weapon_model and _weapon_model.has_node("Muzzle"):
		return _weapon_model.get_node("Muzzle").global_position
	return _weapon_holder.global_position

func kick() -> void:
	_recoil = 1.0
	if rig:
		rig.coice()

## Subiu um degrau: o corpo começa um pouco abaixo e alcança a cápsula em poucos quadros
## (sem "teleporte" visual na escada).
var _degrau := 0.0
var degrau_ant := 0.0   # valor no fim do tick de física anterior (o corpo é interpolado entre os dois)
## Desconto do degrau interpolado como o corpo: no tick do degrau o corpo interpolado só
## mostra parte da subida; descontar o degrau inteiro afundava o visual por um quadro.
func _degrau_i() -> float:
	if not is_physics_interpolated_and_enabled() and seguir == null:
		return _degrau
	return lerpf(degrau_ant, _degrau, Engine.get_physics_interpolation_fraction())
var _degrau_h := Vector3.ZERO

## Jogador: o visual fica solto (top_level, sem interpolação própria) e segue a posição
## INTERPOLADA do corpo a cada quadro desenhado, junto com a pose (atualizada em _process).
## Assim arma, kit e corpo não são movidos fora do passo de física com a interpolação ligada
## (isso dava avisos e pequenos trancos a 90/120 Hz).
var seguir: Node3D = null
var _desloc_aplic := Vector3.ZERO   # deslocamento do degrau já somado à posição (bots)

func seguir_corpo() -> void:
	if seguir:
		if seguir is Actor:
			_degrau_h = (seguir as Actor).degrau_adiant_interp()
		var esc := scale   # o drone coletor encolhe o corpo do eliminado: preserva a escala
		global_transform = seguir.get_global_transform_interpolated() * Transform3D(Basis(Vector3.UP, PI), Vector3(0, -_degrau_i(), 0))
		global_position -= _degrau_h
		if esc != Vector3.ONE:
			scale = esc

var _sobe_acc := 0.0   # subida de degrau neste quadro (m)
var _sobe_v := 0.0     # velocidade média de subida da escada (m/s)
func degrau(h: float) -> void:
	_sobe_acc += h
	_degrau = clampf(_degrau + h, 0.0, 0.6)

## Uma vez por passo de física (depois do movimento): o desconto do degrau diminui no mesmo
## ritmo do corpo. No quadro de tela os dois são interpolados juntos (corpo e _degrau_i), então
## o visual sobe liso com qualquer FPS — antes o desconto diminuía por quadro de tela e, abaixo
## de 60 FPS, o visual subia aos trancos.
func degrau_fisica(delta: float) -> void:
	if _degrau <= 0.0 and _sobe_acc <= 0.0 and _sobe_v < 0.01:
		_sobe_v = 0.0
		return
	_sobe_v = lerpf(_sobe_v, _sobe_acc / maxf(delta, 0.001), 1.0 - exp(-delta / 0.3))
	_sobe_acc = 0.0
	_degrau = move_toward(_degrau, 0.0, delta * (_sobe_v + _degrau * 4.0 + 0.15))

func land() -> void:
	_land_squash = 1.0
	if rig:
		rig.aterrissar()

func atingido() -> void:
	if rig:
		rig.atingido()

func arremessar() -> void:
	if rig:
		rig.arremessar()

func emote(nome: String) -> void:
	if rig:
		rig.emote(nome)

func _pose_rig(delta: float, speed: float, on_floor: bool, state: int, stance: int, pitch: float, aiming: bool, alive: bool) -> void:
	rig.speed = speed
	rig.vel_local = vel_local
	rig.vel_y = vel_y
	rig.mergulho = mergulho
	rig.on_floor = on_floor
	rig.state = state
	rig.stance = stance
	rig.pitch = pitch
	rig.aiming = aiming
	rig.alive = alive
	rig.sliding = sliding
	rig.nado = nado
	rig.dirigindo = dirigindo
	rig.volante = volante
	rig.vault = vault
	if rig.skel and vault >= 0.0:
		rig.vault_mao = rig.skel.global_transform.affine_inverse() * vault_mao   # mundo -> esqueleto
	rig.vault_subir = vault_subir
	rig.rolar = rolar
	rig.rolar_ang = rolar_ang
	rig.drone = drone
	rig.drone_mao = drone_mao
	rig.vault_escalada = vault_escalada
	rig.segurando = segurando
	rig.usando = usando
	rig.recarga = recarga
	rig.lobby = lobby
	rig.atualizar(delta)
	_detectar_pisadas(delta, on_floor, state, stance)
	# degrau: o visual sobe na velocidade MÉDIA da escada (média móvel do que o corpo subiu),
	# numa rampa contínua, em vez de um tranco por degrau — sem "pulinhos". O que sobra
	# (início/fim da escada, degrau solto) fecha proporcional ao que falta.
	# (o desconto anda no passo de física: degrau_fisica, chamado pelo Actor)
	# avanço extra do degrau: o visual fica atrás do corpo o quanto ele ainda vai devolver,
	# então o personagem sobe a escada na mesma velocidade em que anda no chão
	var corpo := seguir if seguir else get_parent()
	_degrau_h = (corpo as Actor).degrau_adiant_interp() if corpo is Actor else Vector3.ZERO
	if seguir == null:
		# só desloca o que é do degrau (desfaz o deslocamento anterior): a posição própria
		# do visual (lobby, fotos) fica como está
		var h_local := Vector3.ZERO
		var pai := get_parent() as Node3D
		if _degrau_h != Vector3.ZERO and pai:
			h_local = pai.global_basis.inverse() * _degrau_h
		var desloc := Vector3(0.0, -_degrau_i(), 0.0) - h_local
		position += desloc - _desloc_aplic
		_desloc_aplic = desloc
	else:
		seguir_corpo()
	_weapon_holder.transform = rig.arma_global
	_weapon_holder.visible = rig.arma_visivel
	if _crown.visible:
		_crown.transform = rig.G[GhostRig.HEAD] * Transform3D(Basis.from_scale(Vector3.ONE * 0.75), Vector3(0, 0.3, 0))

## O pé "pisa" quando termina o balanço: vinha avançando no sentido do movimento (no
## espaço do esqueleto o pé apoiado anda para trás junto com o chão) e passa a recuar,
## estando perto do chão. Uma vez por passada de cada pé, em qualquer animação/direção.
## A força vem da velocidade de descida do pé no fim do balanço.
func _detectar_pisadas(delta: float, on_floor: bool, state: int, stance: int) -> void:
	var v := Vector3(vel_local.x, 0.0, vel_local.z)
	if not on_floor or state != Actor.State.GROUND or sliding or dirigindo or stance == Actor.Stance.PRONE \
			or delta <= 0.0 or v.length() < 0.4:
		_pe_alto = [false, false]
		_pe_ant.clear()
		return
	if _pe_base.is_empty():
		for b in [GhostRig.L_FOOT, GhostRig.L_TOE, GhostRig.R_FOOT, GhostRig.R_TOE]:
			_pe_base.append(rig.skel.get_bone_global_rest(b).origin.y)
	var d := (rig.skel.global_basis.inverse() * (global_basis * v)).normalized()
	var vel := v.length()
	for lado in 2:
		var f: Transform3D = rig.G[GhostRig.L_FOOT if lado == 0 else GhostRig.R_FOOT]
		var t: Transform3D = rig.G[GhostRig.L_TOE if lado == 0 else GhostRig.R_TOE]
		var h := minf(f.origin.y - float(_pe_base[lado * 2]), t.origin.y - float(_pe_base[lado * 2 + 1]))
		var p := f.origin
		if _pe_ant.size() < 2:
			_pe_ant.append(p)
			_pe_y[lado] = h
			continue
		var u := (p - (_pe_ant[lado] as Vector3)).dot(d) / delta
		var desce := (float(_pe_y[lado]) - h) / delta
		_pe_ant[lado] = p
		_pe_y[lado] = h
		if u > vel * 0.3:
			_pe_alto[lado] = true            # balançando para a frente
			_pe_desce[lado] = maxf(desce, 0.0)
		elif _pe_alto[lado] and u < 0.0 and h < 0.1:
			_pe_alto[lado] = false
			pisadas.append([lado, clampf(maxf(float(_pe_desce[lado]), desce) / 2.0, 0.0, 1.0)])

## Pose procedural. state/stance usam os enums do Actor.
func update_pose(delta: float, speed: float, on_floor: bool, state: int, stance: int, pitch: float, aiming: bool, has_gun: bool, alive: bool) -> void:
	if _root == null:
		return
	_animar_planador(delta, state == Actor.State.PARACHUTE and alive)
	if rig:
		_pose_rig(delta, speed, on_floor, state, stance, pitch, aiming, alive)
		return
	_weapon_holder.visible = state != Actor.State.PARACHUTE and state != Actor.State.SKYDIVE
	_recoil = move_toward(_recoil, 0.0, delta * 8.0)
	_land_squash = move_toward(_land_squash, 0.0, delta * 5.0)
	var moving := clampf(speed / 7.0, 0.0, 1.0)
	_phase += delta * (4.0 + speed * 1.6) * (1.0 if speed > 0.2 else 0.0)
	var swing := sin(_phase) * 0.9 * moving
	var target_lie := 0.0
	var hips_y := HIPS_Y
	var leg_l := swing
	var leg_r := -swing
	var arm_l := -swing * 0.6
	var arm_r := swing * 0.6
	var arms_side := 0.12

	if not alive:
		target_lie = 1.0
		leg_l = 0.1
		leg_r = -0.1
		arm_l = -2.6
		arm_r = -2.6
	elif state == Actor.State.SKYDIVE:
		target_lie = 0.85
		leg_l = 0.35 + sin(_phase * 0.5) * 0.1
		leg_r = 0.35
		arm_l = -1.4
		arm_r = -1.4
		arms_side = 1.0
		_phase += delta * 3.0
	elif state == Actor.State.PARACHUTE:
		arm_l = -1.91
		arm_r = -1.91
		arms_side = 0.15
		leg_l = 0.75
		leg_r = 0.69
	else:
		if stance == Actor.Stance.CROUCH:
			hips_y = HIPS_CROUCH
			leg_l = -1.1 + swing * 0.5
			leg_r = -1.1 - swing * 0.5
		elif stance == Actor.Stance.PRONE:
			target_lie = 1.0
			leg_l = swing * 0.3
			leg_r = -swing * 0.3
		if not on_floor:
			leg_l = -0.6
			leg_r = 0.3
		if has_gun:
			# Pose de mira: braços apontam para onde a câmera olha.
			var aim_x := -1.45 - pitch * 0.9 + _recoil * 0.25
			arm_r = aim_x
			arm_l = aim_x + 0.15
			arms_side = -0.35

	_lie = lerpf(_lie, target_lie, clampf(delta * 8.0, 0.0, 1.0))
	_root.rotation.x = _lie * PI * 0.5
	_root.position.y = _lie * 0.3
	_hips.position.y = lerpf(_hips.position.y, hips_y, clampf(delta * 12.0, 0.0, 1.0)) - _land_squash * 0.08
	_hips.position.y += absf(sin(_phase)) * 0.04 * moving
	var k := clampf(delta * 14.0, 0.0, 1.0)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, leg_l, k)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, leg_r, k)
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, arm_l, k)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_r, k)
	_arm_l.rotation.z = lerpf(_arm_l.rotation.z, -arms_side, k)
	_arm_r.rotation.z = lerpf(_arm_r.rotation.z, arms_side if not has_gun else 0.1, k)
	_torso.rotation.x = lerpf(_torso.rotation.x, (0.12 * moving if has_gun else 0.06 * moving) - _recoil * 0.05, k)
	_head.rotation.x = lerpf(_head.rotation.x, -pitch * 0.5 * (1.0 - _lie), k)
