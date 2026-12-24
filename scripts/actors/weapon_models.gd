class_name WeaponModels
extends RefCounted
## Modelos das armas (originais, feitos em código): visual "futurista realista" —
## corpo de metal fosco e polímero, detalhes da cor da arma e faixas de energia que brilham.
## Cada arma vira UMA malha com 2 superfícies (metal + brilho), guardada em cache por id:
## 50 personagens armados custam poucas chamadas de desenho.
## Convenção: empunhadura na origem, cano apontando para +Z; "Muzzle" marca a boca do cano.

static var _cache := {}     # id -> {mesh: ArrayMesh, muzzle: Vector3}
static var _mat_corpo: StandardMaterial3D
static var _mat_brilho := {}

const METAL := Color(0.16, 0.17, 0.19)
const METAL_CLARO := Color(0.42, 0.44, 0.47)
const POLIMERO := Color(0.1, 0.1, 0.11)
const MADEIRA := Color(0.38, 0.24, 0.13)
const COURO := Color(0.16, 0.11, 0.08)
const ACO := Color(0.62, 0.64, 0.66)

# ------------------------------------------------------------------ versões V1 e V2
## 1 = armas originais (feitas por código, abaixo); 2 = armas V2 (assets/armas_v2, modeladas no
## Blender: tools/armas). Só a versão escolhida é carregada. Vem do projeto
## (crown_rush/armas_versao) e pode ser trocada para teste com "-- --armas=2".
## A picareta e qualquer arma sem V2 continuam com o modelo original.
static var versao := _versao_inicial()

static func _versao_inicial() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--armas="):
			return int(a.get_slice("=", 1))
	return int(ProjectSettings.get_setting("crown_rush/armas_versao", 1))

const PASTA_V2 := "res://assets/armas_v2/"
## Boca do cano: a mesma da V1 (o tiro sai daqui, então não pode mudar com o visual).
const BOCA := {"faisca_ar": Vector3(0, 0.04, 0.68), "vespa_smg": Vector3(0, 0.04, 0.42), "trovao": Vector3(0, 0.05, 0.71),
	"agulha": Vector3(0, 0.04, 1.06), "rojao": Vector3(0, 0.045, 0.21)}
static var _v2 := {}        # id + relevo -> {mesh, mat, brilho}
static var _tem := {}       # id -> bool

static func tem_v2(id: String) -> bool:
	if versao != 2 or not BOCA.has(id):
		return false
	if not _tem.has(id):
		_tem[id] = ResourceLoader.exists(PASTA_V2 + id + ".res")
	return _tem[id]

## Carrega antes da partida, para não engasgar ao pegar a arma pela primeira vez.
static func preparar(armas: Array) -> void:
	for d: WeaponData in armas:
		if tem_v2(d.id):
			_dados_v2(d.id)

static func _dados_v2(id: String) -> Dictionary:
	var relevo := Settings.quality > 0   # no gráfico Baixo o relevo sai (menos uma textura por pixel)
	var chave := id + ("+" if relevo else "")
	if not _v2.has(chave):
		var m := ORMMaterial3D.new()
		m.albedo_texture = load(PASTA_V2 + id + "_albedo.png")
		m.orm_texture = load(PASTA_V2 + id + "_orm.png")
		m.metallic = 1.0
		m.roughness = 1.0
		m.ao_enabled = true
		m.ao_light_affect = 0.35
		m.emission_enabled = true          # preenchimento leve: na sombra a arma continua legível
		m.emission = Color.BLACK
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.3
		if relevo:
			m.normal_enabled = true
			m.normal_texture = load(PASTA_V2 + id + "_normal.png")
		var b := StandardMaterial3D.new()   # filetes de energia: cor viva, sem estourar no branco
		var cor: Color = load("res://resources/weapons/%s.tres" % id).color
		b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b.albedo_color = cor.lightened(0.18)
		_v2[chave] = {"brilho": b, "mesh": load(PASTA_V2 + id + ".res"), "mat": m}
	return _v2[chave]

static func _build_v2(data: WeaponData, detalhe: float) -> Node3D:
	var d := _dados_v2(data.id)
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = d.mesh
	mi.lod_bias = detalhe
	mi.set_surface_override_material(0, d.mat)
	if mi.mesh.get_surface_count() > 1:
		mi.set_surface_override_material(1, d.brilho)
	n.add_child(mi)
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = BOCA[data.id]
	n.add_child(mz)
	return n

## "detalhe" só vale na V2: acima de 1 segura a malha cheia (arma do jogador), abaixo simplifica antes (chão).
static func build(data: WeaponData, detalhe := 1.0) -> Node3D:
	if tem_v2(data.id):
		return _build_v2(data, detalhe)
	if not _cache.has(data.id):
		_cache[data.id] = _montar(data)
	var c: Dictionary = _cache[data.id]
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = c.mesh
	mi.set_surface_override_material(0, _corpo())
	if c.mesh.get_surface_count() > 1:
		mi.set_surface_override_material(1, _brilho(data.color))
	n.add_child(mi)
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = c.muzzle
	n.add_child(mz)
	return n

static func _corpo() -> StandardMaterial3D:
	if _mat_corpo == null:
		_mat_corpo = StandardMaterial3D.new()
		_mat_corpo.vertex_color_use_as_albedo = true
		_mat_corpo.vertex_color_is_srgb = true
		_mat_corpo.metallic = 0.55
		_mat_corpo.roughness = 0.42
		_mat_corpo.metallic_specular = 0.6
	return _mat_corpo

static func _brilho(cor: Color) -> StandardMaterial3D:
	var k := cor.to_html()
	if not _mat_brilho.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor.lightened(0.2)
		m.emission_enabled = true
		m.emission = cor.lightened(0.1)
		m.emission_energy_multiplier = 2.2
		m.roughness = 0.3
		_mat_brilho[k] = m
	return _mat_brilho[k]

# ------------------------------------------------------------------ construtor
class Kit:
	var corpo := SurfaceTool.new()
	var brilho := SurfaceTool.new()
	var tem_brilho := false

	func _init() -> void:
		corpo.begin(Mesh.PRIMITIVE_TRIANGLES)
		brilho.begin(Mesh.PRIMITIVE_TRIANGLES)

	func _st(luz: bool) -> SurfaceTool:
		if luz:
			tem_brilho = true
			return brilho
		return corpo

	## Caixa com cantos chanfrados (bisel) — leitura mais "realista" que um cubo seco.
	func caixa(c: Vector3, s: Vector3, cor: Color, rot := Basis(), luz := false, bisel := 0.18) -> void:
		var st := _st(luz)
		var h := s * 0.5
		var b := minf(minf(h.x, h.y), h.z) * bisel
		var eixos := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
		for ax in 3:
			var nrm0: Vector3 = eixos[ax]
			var u: Vector3 = eixos[(ax + 1) % 3]
			var v: Vector3 = eixos[(ax + 2) % 3]
			var off := (nrm0 * h).length()
			var hu := (u * h).length() - b
			var hv := (v * h).length() - b
			for sg in [1.0, -1.0]:
				var nrm: Vector3 = nrm0 * sg
				var o := nrm * off
				var p := [o - u * hu - v * hv, o + u * hu - v * hv, o + u * hu + v * hv, o - u * hu + v * hv]
				var tom := cor.darkened(0.18) if nrm.y < -0.5 else (cor.lightened(0.05) if nrm.y > 0.5 else cor)
				_quad(st, c, rot, p, nrm, tom)
		if b > 0.0005:
			for ax in 3:
				var e: Vector3 = eixos[ax]
				var u: Vector3 = eixos[(ax + 1) % 3]
				var v: Vector3 = eixos[(ax + 2) % 3]
				var he := (e * h).length() - b
				var hu := (u * h).length()
				var hv := (v * h).length()
				for su in [-1.0, 1.0]:
					for sv in [-1.0, 1.0]:
						var a1: Vector3 = u * su * hu + v * sv * (hv - b)
						var a2: Vector3 = u * su * (hu - b) + v * sv * hv
						var nrm: Vector3 = (u * su + v * sv).normalized()
						_quad(st, c, rot, [a1 - e * he, a1 + e * he, a2 + e * he, a2 - e * he], nrm, cor.darkened(0.08))

	func _quad(st: SurfaceTool, c: Vector3, rot: Basis, p: Array, nrm: Vector3, cor: Color) -> void:
		var n2 := (rot * nrm).normalized()
		var a: Vector3 = rot * p[0]
		var bb: Vector3 = rot * p[1]
		var cc: Vector3 = rot * p[2]
		# Godot: frente = sentido horário visto de fora
		var ordem := [0, 1, 2, 0, 2, 3]
		if (bb - a).cross(cc - a).dot(n2) > 0.0:
			ordem = [0, 2, 1, 0, 3, 2]
		for k in ordem:
			st.set_normal(n2)
			st.set_color(cor)
			st.add_vertex(c + rot * p[k])

	## Cilindro ao longo de +Z (do ponto "de", comprimento "comp"); r1 = raio na ponta.
	func cil(de: Vector3, comp: float, r0: float, cor: Color, lados := 10, r1 := -1.0, luz := false, rot := Basis()) -> void:
		var st := _st(luz)
		if r1 < 0.0:
			r1 = r0
		for i in lados:
			var a0 := TAU * i / lados
			var a1 := TAU * (i + 1) / lados
			var d0 := Vector3(cos(a0), sin(a0), 0)
			var d1 := Vector3(cos(a1), sin(a1), 0)
			_quad_n(st, de, rot, [d0 * r0, d1 * r0, d1 * r1 + Vector3(0, 0, comp), d0 * r1 + Vector3(0, 0, comp)],
				[d0, d1, d1, d0], cor)
			_quad(st, de, rot, [Vector3.ZERO, d1 * r0, d0 * r0, Vector3.ZERO], Vector3.FORWARD, cor.darkened(0.1))
			var zc := Vector3(0, 0, comp)
			_quad(st, de, rot, [zc, d0 * r1 + zc, d1 * r1 + zc, zc], Vector3.BACK, cor.darkened(0.1))

	func _quad_n(st: SurfaceTool, c: Vector3, rot: Basis, p: Array, ns: Array, cor: Color) -> void:
		var media: Vector3 = (rot * (ns[0] + ns[1])).normalized()
		var a: Vector3 = rot * p[0]
		var bb: Vector3 = rot * p[1]
		var cc: Vector3 = rot * p[2]
		var ordem := [0, 1, 2, 0, 2, 3]
		if (bb - a).cross(cc - a).dot(media) > 0.0:
			ordem = [0, 2, 1, 0, 3, 2]
		for k in ordem:
			st.set_normal((rot * ns[k]).normalized())
			st.set_color(cor)
			st.add_vertex(c + rot * p[k])

	func malha() -> ArrayMesh:
		var m := corpo.commit()
		if tem_brilho:
			brilho.commit(m)
		return m

static func _montar(d: WeaponData) -> Dictionary:
	var k := Kit.new()
	var cor := d.color.darkened(0.15)
	var muzzle: Vector3
	match d.kind:
		WeaponData.Kind.SMG:
			muzzle = _smg(k, cor)
		WeaponData.Kind.SHOTGUN:
			muzzle = _escopeta(k, cor)
		WeaponData.Kind.SNIPER:
			muzzle = _sniper(k, cor)
		WeaponData.Kind.PISTOL:
			muzzle = _pistola(k, cor)
		WeaponData.Kind.MELEE:
			muzzle = _picareta(k)
		_:
			muzzle = _rifle(k, cor)
	return {"mesh": k.malha(), "muzzle": muzzle}

static func _empunhadura(k: Kit, z: float, inclina := 0.28) -> void:
	k.caixa(Vector3(0, -0.075, z), Vector3(0.042, 0.13, 0.055), POLIMERO, Basis(Vector3.RIGHT, inclina))
	k.caixa(Vector3(0, -0.02, z + 0.06), Vector3(0.012, 0.03, 0.06), METAL)   # guarda-mato
	k.caixa(Vector3(0, -0.035, z + 0.09), Vector3(0.012, 0.02, 0.012), METAL)

static func _trilho(k: Kit, z0: float, z1: float, y: float) -> void:
	k.caixa(Vector3(0, y, (z0 + z1) * 0.5), Vector3(0.026, 0.012, z1 - z0), METAL)
	var z := z0 + 0.01
	while z < z1 - 0.01:
		k.caixa(Vector3(0, y + 0.009, z), Vector3(0.03, 0.008, 0.008), METAL, Basis(), false, 0.0)
		z += 0.022

## Fuzil de assalto: receptor anguloso, guarda-mão com ventilação, mira holográfica,
## carregador curvo, coronha ajustável e faixa de energia lateral.
static func _rifle(k: Kit, cor: Color) -> Vector3:
	k.caixa(Vector3(0, 0.03, 0.12), Vector3(0.062, 0.085, 0.3), METAL)                 # receptor
	k.caixa(Vector3(0, 0.055, 0.1), Vector3(0.066, 0.03, 0.22), cor)                   # tampa superior
	k.caixa(Vector3(0, 0.035, 0.38), Vector3(0.058, 0.07, 0.22), POLIMERO)             # guarda-mão
	for i in 4:
		for s in [-1.0, 1.0]:
			k.caixa(Vector3(s * 0.03, 0.035, 0.31 + i * 0.045), Vector3(0.004, 0.035, 0.022), METAL_CLARO, Basis(), false, 0.0)
	k.cil(Vector3(0, 0.04, 0.49), 0.17, 0.011, METAL, 8)                               # cano
	k.cil(Vector3(0, 0.04, 0.63), 0.055, 0.019, METAL, 8, 0.017)                       # quebra-chamas
	k.caixa(Vector3(0, 0.04, 0.665), Vector3(0.03, 0.03, 0.02), METAL_CLARO)
	_trilho(k, 0.0, 0.47, 0.078)
	k.caixa(Vector3(0, 0.105, 0.1), Vector3(0.045, 0.045, 0.07), METAL)                # holográfica
	k.caixa(Vector3(0, 0.112, 0.133), Vector3(0.034, 0.03, 0.004), cor.lightened(0.3), Basis(), true, 0.0)
	k.caixa(Vector3(0, -0.06, 0.2), Vector3(0.034, 0.13, 0.06), METAL, Basis(Vector3.RIGHT, -0.2))  # carregador
	k.caixa(Vector3(0, -0.13, 0.22), Vector3(0.036, 0.04, 0.066), POLIMERO, Basis(Vector3.RIGHT, -0.32))
	_empunhadura(k, 0.0)
	k.caixa(Vector3(0, 0.03, -0.11), Vector3(0.045, 0.06, 0.16), POLIMERO)             # coronha
	k.caixa(Vector3(0, 0.0, -0.2), Vector3(0.048, 0.11, 0.04), POLIMERO)
	k.caixa(Vector3(0, -0.04, -0.12), Vector3(0.03, 0.03, 0.12), METAL)
	for s in [-1.0, 1.0]:                                                              # faixas de energia
		k.caixa(Vector3(s * 0.033, 0.03, 0.15), Vector3(0.004, 0.012, 0.2), cor, Basis(), true, 0.0)
	k.caixa(Vector3(0, -0.005, 0.42), Vector3(0.025, 0.05, 0.03), POLIMERO)            # empunhadura frontal
	return Vector3(0, 0.04, 0.68)

## Submetralhadora compacta: carregador no punho, coronha de arame, anel de energia no cano.
static func _smg(k: Kit, cor: Color) -> Vector3:
	k.caixa(Vector3(0, 0.035, 0.1), Vector3(0.058, 0.09, 0.26), cor)
	k.caixa(Vector3(0, 0.06, 0.1), Vector3(0.062, 0.03, 0.27), METAL)
	k.caixa(Vector3(0, 0.03, 0.27), Vector3(0.05, 0.06, 0.1), METAL)
	k.cil(Vector3(0, 0.04, 0.3), 0.1, 0.02, METAL, 10)                                 # supressor curto
	k.cil(Vector3(0, 0.04, 0.33), 0.018, 0.024, cor, 10, -1.0, true)                    # anel de energia
	_trilho(k, 0.02, 0.2, 0.08)
	k.caixa(Vector3(0, 0.1, 0.07), Vector3(0.03, 0.03, 0.045), METAL)                  # mira ponto vermelho
	k.caixa(Vector3(0, 0.104, 0.093), Vector3(0.022, 0.02, 0.003), Color(1, 0.3, 0.3), Basis(), true, 0.0)
	k.caixa(Vector3(0, -0.08, 0.0), Vector3(0.04, 0.15, 0.05), POLIMERO, Basis(Vector3.RIGHT, 0.15))
	k.caixa(Vector3(0, -0.17, 0.015), Vector3(0.034, 0.08, 0.044), METAL, Basis(Vector3.RIGHT, 0.15))  # carregador
	k.caixa(Vector3(0, -0.02, 0.06), Vector3(0.012, 0.03, 0.06), METAL)
	for y in [0.06, 0.0]:
		k.caixa(Vector3(0, y, -0.1), Vector3(0.012, 0.012, 0.2), METAL_CLARO)           # coronha de arame
	k.caixa(Vector3(0, 0.03, -0.2), Vector3(0.04, 0.08, 0.015), POLIMERO)
	k.caixa(Vector3(0.031, 0.03, 0.12), Vector3(0.004, 0.01, 0.14), cor.lightened(0.2), Basis(), true, 0.0)
	return Vector3(0, 0.04, 0.42)

## Escopeta pesada: cano grosso, tubo de cartuchos, telha de bombeamento, bobinas de energia.
static func _escopeta(k: Kit, cor: Color) -> Vector3:
	k.caixa(Vector3(0, 0.03, 0.12), Vector3(0.07, 0.09, 0.28), METAL)
	k.caixa(Vector3(0, 0.07, 0.12), Vector3(0.05, 0.02, 0.26), cor)
	k.cil(Vector3(0, 0.05, 0.26), 0.44, 0.021, METAL, 10)                              # cano
	k.cil(Vector3(0, 0.0, 0.26), 0.36, 0.017, METAL_CLARO, 8)                          # tubo
	k.caixa(Vector3(0, 0.01, 0.42), Vector3(0.06, 0.06, 0.16), POLIMERO)               # telha (pump)
	for i in 5:
		k.caixa(Vector3(0, 0.01, 0.36 + i * 0.03), Vector3(0.064, 0.064, 0.008), METAL, Basis(), false, 0.1)
	for i in 3:
		k.cil(Vector3(0, 0.05, 0.56 + i * 0.045), 0.016, 0.027, cor, 10, -1.0, true)   # bobinas
	k.cil(Vector3(0, 0.05, 0.69), 0.02, 0.027, METAL, 10)
	_empunhadura(k, 0.0, 0.35)
	k.caixa(Vector3(0, 0.02, -0.13), Vector3(0.05, 0.08, 0.2), MADEIRA)                # coronha
	k.caixa(Vector3(0, -0.01, -0.24), Vector3(0.052, 0.12, 0.03), COURO)
	k.caixa(Vector3(0, 0.095, 0.03), Vector3(0.01, 0.025, 0.01), METAL)                # mira
	k.caixa(Vector3(0, 0.08, 0.66), Vector3(0.008, 0.02, 0.008), cor, Basis(), true, 0.0)
	return Vector3(0, 0.05, 0.71)

## Rifle de precisão: cano canelado longo, luneta grande com lente, bipé, apoio de rosto.
static func _sniper(k: Kit, cor: Color) -> Vector3:
	k.caixa(Vector3(0, 0.03, 0.15), Vector3(0.06, 0.08, 0.36), METAL)
	k.caixa(Vector3(0, 0.015, 0.45), Vector3(0.056, 0.06, 0.26), cor)                  # guarda-mão
	k.cil(Vector3(0, 0.04, 0.58), 0.4, 0.012, METAL, 8)
	for i in 6:
		k.caixa(Vector3(0, 0.04, 0.62 + i * 0.05), Vector3(0.03, 0.03, 0.02), METAL_CLARO, Basis(Vector3.BACK, PI * 0.25), false, 0.0)
	k.cil(Vector3(0, 0.04, 0.98), 0.07, 0.02, METAL, 8)                                # freio de boca
	k.cil(Vector3(0, 0.13, 0.02), 0.3, 0.026, METAL, 12)                               # luneta
	k.cil(Vector3(0, 0.13, 0.27), 0.08, 0.026, METAL, 12, 0.038)
	k.cil(Vector3(0, 0.13, 0.35), 0.006, 0.036, cor.lightened(0.4), 12, -1.0, true)    # lente
	k.cil(Vector3(0, 0.13, -0.04), 0.06, 0.03, METAL, 12, 0.026)
	k.caixa(Vector3(0, 0.09, 0.08), Vector3(0.02, 0.05, 0.03), METAL)
	k.caixa(Vector3(0, 0.09, 0.22), Vector3(0.02, 0.05, 0.03), METAL)
	k.caixa(Vector3(0.03, 0.13, 0.15), Vector3(0.02, 0.025, 0.025), METAL_CLARO)       # torre de ajuste
	k.caixa(Vector3(0, -0.06, 0.2), Vector3(0.03, 0.08, 0.07), METAL)                  # carregador
	_empunhadura(k, 0.0, 0.42)
	k.caixa(Vector3(0, 0.02, -0.15), Vector3(0.05, 0.09, 0.26), POLIMERO)              # coronha
	k.caixa(Vector3(0, 0.075, -0.1), Vector3(0.04, 0.02, 0.12), cor)                   # apoio de rosto
	k.caixa(Vector3(0, -0.02, -0.27), Vector3(0.05, 0.14, 0.03), COURO)
	for s in [-1.0, 1.0]:                                                              # bipé recolhido
		k.caixa(Vector3(s * 0.02, -0.03, 0.66), Vector3(0.01, 0.01, 0.18), METAL_CLARO)
	k.caixa(Vector3(0.03, 0.02, 0.45), Vector3(0.004, 0.01, 0.2), cor.lightened(0.3), Basis(), true, 0.0)
	return Vector3(0, 0.04, 1.06)

## Pistola: ferrolho serrilhado, armação de polímero, mira com ponto luminoso.
static func _pistola(k: Kit, cor: Color) -> Vector3:
	k.caixa(Vector3(0, 0.045, 0.09), Vector3(0.034, 0.04, 0.2), METAL)                 # ferrolho
	for i in 4:
		k.caixa(Vector3(0, 0.045, 0.01 + i * 0.012), Vector3(0.036, 0.034, 0.004), METAL_CLARO, Basis(), false, 0.0)
	k.caixa(Vector3(0, 0.015, 0.1), Vector3(0.03, 0.025, 0.18), cor)                   # armação
	k.cil(Vector3(0, 0.04, 0.19), 0.02, 0.008, METAL_CLARO, 8)
	k.caixa(Vector3(0, -0.05, 0.0), Vector3(0.032, 0.11, 0.045), POLIMERO, Basis(Vector3.RIGHT, 0.25))
	k.caixa(Vector3(0, -0.01, 0.05), Vector3(0.01, 0.025, 0.05), METAL)
	k.caixa(Vector3(0, 0.07, 0.17), Vector3(0.006, 0.01, 0.006), cor.lightened(0.4), Basis(), true, 0.0)
	k.caixa(Vector3(0, 0.07, 0.0), Vector3(0.02, 0.01, 0.006), cor.lightened(0.4), Basis(), true, 0.0)
	k.caixa(Vector3(0.018, 0.015, 0.1), Vector3(0.003, 0.006, 0.12), cor.lightened(0.3), Basis(), true, 0.0)
	return Vector3(0, 0.045, 0.21)

## Picareta: cabo de madeira com fita de couro, colar de aço e cabeça forjada com
## ponta afiada de um lado e lâmina chata (enxó) do outro.
static func _picareta(k: Kit) -> Vector3:
	k.cil(Vector3(0, 0, -0.12), 0.78, 0.019, MADEIRA, 8, 0.022)                        # cabo
	for i in 6:
		k.cil(Vector3(0, 0, -0.1 + i * 0.035), 0.03, 0.022, COURO, 8)                  # fita do punho
	k.cil(Vector3(0, 0, -0.13), 0.02, 0.024, METAL, 8)                                 # pomo
	var z := 0.6
	k.cil(Vector3(0, 0, z), 0.07, 0.03, METAL, 10)                                     # colar (olho)
	# braço da ponta: sobe e afina, levemente curvado para trás
	var segs := 5
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var a := Vector3(0, 0.02 + t0 * 0.26, z + 0.035 - t0 * t0 * 0.06)
		var b := Vector3(0, 0.02 + t1 * 0.26, z + 0.035 - t1 * t1 * 0.06)
		var dirv := b - a
		var rot := Basis.looking_at(-dirv.normalized(), Vector3.BACK)
		var esp := lerpf(0.032, 0.006, t1)
		k.caixa((a + b) * 0.5, Vector3(esp, esp * 1.2, dirv.length() + 0.004), ACO if i < segs - 1 else ACO.lightened(0.15), rot, false, 0.1)
	# lâmina chata do outro lado: desce e alarga
	for i in 4:
		var t0 := float(i) / 4.0
		var t1 := float(i + 1) / 4.0
		var a := Vector3(0, -0.02 - t0 * 0.2, z + 0.035 - t0 * t0 * 0.05)
		var b := Vector3(0, -0.02 - t1 * 0.2, z + 0.035 - t1 * t1 * 0.05)
		var dirv := b - a
		var rot := Basis.looking_at(-dirv.normalized(), Vector3.BACK)
		k.caixa((a + b) * 0.5, Vector3(lerpf(0.03, 0.065, t1), lerpf(0.03, 0.008, t1), dirv.length() + 0.004), ACO, rot, false, 0.1)
	k.caixa(Vector3(0, -0.225, z), Vector3(0.068, 0.012, 0.012), ACO.lightened(0.25), Basis(), false, 0.0)   # fio
	return Vector3(0, 0, z + 0.05)
