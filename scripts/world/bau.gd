class_name Bau
extends Node3D
## Baú de loot: brilha e faz um som de longe; ao abrir, a tampa levanta, sai uma chuva de
## faíscas douradas e o loot (arma melhor, munição e um item) pula para fora.

const ALCANCE := 120.0
static var _base: ArrayMesh
static var _tampa: ArrayMesh
static var _mat_brilho: StandardMaterial3D
static var _mat_dentro: StandardMaterial3D
static var _mat_facho: StandardMaterial3D

var aberto := false
var _pivo_tampa: Node3D
var _halo: MeshInstance3D
var _dentro: MeshInstance3D
var _facho: MeshInstance3D
var _t := 0.0
var _som := 0.0

func _ready() -> void:
	_t = randf() * 10.0
	_som = randf() * 3.0
	_montar()

func _montar() -> void:
	if _base == null:
		_criar_malhas()
	var mb := MeshInstance3D.new()
	mb.mesh = _base
	mb.material_override = LootPickup.material_item()
	add_child(mb)
	_pivo_tampa = Node3D.new()
	_pivo_tampa.position = Vector3(0, 0.46, -0.28)
	add_child(_pivo_tampa)
	var mt := MeshInstance3D.new()
	mt.mesh = _tampa
	mt.material_override = LootPickup.material_item()
	mt.position = Vector3(0, 0, 0.28)
	_pivo_tampa.add_child(mt)
	# brilho dourado em volta (aparece de longe e pulsa)
	var halo := QuadMesh.new()
	halo.size = Vector2(1.6, 1.3)
	_halo = MeshInstance3D.new()
	_halo.mesh = halo
	if _mat_brilho == null:
		_mat_brilho = StandardMaterial3D.new()
		_mat_brilho.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_brilho.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_brilho.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat_brilho.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_mat_brilho.albedo_texture = _textura_brilho()
		_mat_brilho.albedo_color = Color(1.0, 0.8, 0.3, 0.8)
	_halo.material_override = _mat_brilho
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.position.y = 0.45
	add_child(_halo)
	# tesouro: brilho dourado por dentro e um facho de luz quando abre (sem luz dinâmica)
	if _mat_dentro == null:
		_mat_dentro = StandardMaterial3D.new()
		_mat_dentro.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_dentro.albedo_color = Color(1.0, 0.82, 0.35)
		_mat_facho = StandardMaterial3D.new()
		_mat_facho.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_facho.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_facho.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat_facho.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat_facho.no_depth_test = false
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.0))
		g.set_color(1, Color(1, 1, 1, 0.85))
		var tx := GradientTexture2D.new()
		tx.gradient = g
		tx.fill_from = Vector2(0, 0)
		tx.fill_to = Vector2(0, 1)
		tx.width = 4
		tx.height = 64
		_mat_facho.albedo_texture = tx
		_mat_facho.albedo_color = Color(1.0, 0.78, 0.3, 0.0)
	var pl := PlaneMesh.new()
	pl.size = Vector2(0.8, 0.44)
	_dentro = MeshInstance3D.new()
	_dentro.mesh = pl
	_dentro.material_override = _mat_dentro
	_dentro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dentro.position.y = 0.475
	_dentro.visible = false
	add_child(_dentro)
	var cil := CylinderMesh.new()
	cil.top_radius = 0.42
	cil.bottom_radius = 0.26
	cil.height = 2.4
	cil.radial_segments = 10
	cil.rings = 1
	cil.cap_top = false
	cil.cap_bottom = false
	_facho = MeshInstance3D.new()
	_facho.mesh = cil
	_facho.material_override = _mat_facho.duplicate()
	_facho.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_facho.position.y = 0.46 + 1.2
	_facho.visible = false
	add_child(_facho)
	Toon.set_range(self, ALCANCE)

static func _textura_brilho() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

## Caixa com as arestas chanfradas (silhueta macia, estilo cartum), sombreamento por face.
static func caixa_chanfrada(st: SurfaceTool, c: Vector3, t: Vector3, cor: Color, b := 0.02, base := Basis()) -> void:
	var h := t * 0.5
	b = minf(b, minf(h.x, minf(h.y, h.z)) * 0.9)
	var polis: Array = []
	# faces
	for eixo in 3:
		for sg in [-1.0, 1.0]:
			var q: Array = []
			for k in 4:
				var u := -1.0 if k == 0 or k == 3 else 1.0
				var v := -1.0 if k < 2 else 1.0
				var p := Vector3.ZERO
				p[eixo] = sg * h[eixo]
				p[(eixo + 1) % 3] = u * (h[(eixo + 1) % 3] - b)
				p[(eixo + 2) % 3] = v * (h[(eixo + 2) % 3] - b)
				q.append(p)
			polis.append(q)
	# arestas
	for eixo in 3:
		var a1 := (eixo + 1) % 3
		var a2 := (eixo + 2) % 3
		for s1 in [-1.0, 1.0]:
			for s2 in [-1.0, 1.0]:
				var q: Array = []
				for se in [-1.0, 1.0]:
					var p1 := Vector3.ZERO
					p1[eixo] = se * (h[eixo] - b)
					p1[a1] = s1 * h[a1]
					p1[a2] = s2 * (h[a2] - b)
					var p2 := Vector3.ZERO
					p2[eixo] = se * (h[eixo] - b)
					p2[a1] = s1 * (h[a1] - b)
					p2[a2] = s2 * h[a2]
					q.append(p1)
					q.append(p2)
				polis.append([q[0], q[1], q[3], q[2]])
	# cantos
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				polis.append([Vector3(sx * h.x, sy * (h.y - b), sz * (h.z - b)), Vector3(sx * (h.x - b), sy * h.y, sz * (h.z - b)),
					Vector3(sx * (h.x - b), sy * (h.y - b), sz * h.z)])
	for q in polis:
		var m := Vector3.ZERO
		for p: Vector3 in q:
			m += p
		m /= q.size()
		var n: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
		if n.dot(m) > 0.0:
			q.reverse()
			n = -n
		var nw := (base * -n).normalized()
		var tom := cor.darkened(0.18) if nw.y < -0.6 else (cor.lightened(0.06) if nw.y > 0.6 else cor)
		for k in range(1, q.size() - 1):
			for p: Vector3 in [q[0], q[k], q[k + 1]]:
				st.set_color(tom)
				st.set_normal(nw)
				st.add_vertex(c + base * p)

static func _criar_malhas() -> void:
	# o material lê a cor do vértice como linear: converter da paleta (sRGB)
	var madeiras := [Color("9a6234").srgb_to_linear(), Color("85512a").srgb_to_linear(), Color("a8703d").srgb_to_linear(), Color("7a4a26").srgb_to_linear()]
	var miolo := Color("2e1b0f").srgb_to_linear()
	var escura := Color("5a3519").srgb_to_linear()
	var ouro := Color("f5c040").srgb_to_linear()
	var ouro_esc := Color("c98a1c").srgb_to_linear()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var W := 0.92
	var H := 0.46
	var D := 0.56
	# miolo escuro (aparece nas frestas entre as tábuas)
	caixa_chanfrada(st, Vector3(0, H * 0.5 + 0.03, 0), Vector3(W - 0.04, H - 0.04, D - 0.04), miolo, 0.01)
	# rodapé e pés
	caixa_chanfrada(st, Vector3(0, 0.055, 0), Vector3(W + 0.04, 0.07, D + 0.04), escura, 0.02)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			caixa_chanfrada(st, Vector3(sx * (W * 0.5 - 0.06), 0.012, sz * (D * 0.5 - 0.06)), Vector3(0.12, 0.03, 0.12), escura, 0.01)
	# tábuas horizontais na frente/trás e nas laterais, com frestas
	var nt := 3
	var alt := (H - 0.08) / nt
	for i in nt:
		var y := 0.09 + alt * (i + 0.5)
		for sz in [-1.0, 1.0]:
			caixa_chanfrada(st, Vector3(0, y, sz * (D * 0.5 - 0.005)), Vector3(W - 0.1, alt - 0.016, 0.05), madeiras[(i + (1 if sz > 0 else 2)) % 4], 0.018)
		for sx in [-1.0, 1.0]:
			caixa_chanfrada(st, Vector3(sx * (W * 0.5 - 0.005), y, 0), Vector3(0.05, alt - 0.016, D - 0.1), madeiras[(i + (3 if sx > 0 else 0)) % 4], 0.018)
	# borda de metal no topo da caixa
	for sz in [-1.0, 1.0]:
		caixa_chanfrada(st, Vector3(0, H - 0.005, sz * (D * 0.5 - 0.01)), Vector3(W + 0.02, 0.05, 0.06), ouro_esc, 0.015)
	for sx in [-1.0, 1.0]:
		caixa_chanfrada(st, Vector3(sx * (W * 0.5 - 0.01), H - 0.005, 0), Vector3(0.06, 0.05, D + 0.02), ouro_esc, 0.015)
	# cantoneiras douradas com rebites
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(sx * (W * 0.5 - 0.03), H * 0.5 + 0.04, sz * (D * 0.5 - 0.03))
			caixa_chanfrada(st, c, Vector3(0.1, H - 0.06, 0.1), ouro, 0.02)
			for y in [0.14, 0.3, 0.44]:
				caixa_chanfrada(st, Vector3(c.x, y, sz * (D * 0.5 + 0.026)) - Vector3(sx * 0.02, 0, 0), Vector3(0.03, 0.03, 0.02), ouro_esc, 0.008)
				caixa_chanfrada(st, Vector3(sx * (W * 0.5 + 0.026), y, c.z - sz * 0.02), Vector3(0.02, 0.03, 0.03), ouro_esc, 0.008)
	# espelho da fechadura com a coroa (Crown Rush) e o buraco da chave
	var fz := D * 0.5 + 0.035
	caixa_chanfrada(st, Vector3(0, 0.3, fz), Vector3(0.2, 0.22, 0.04), ouro, 0.03)
	caixa_chanfrada(st, Vector3(0, 0.3, fz + 0.012), Vector3(0.16, 0.18, 0.03), ouro_esc, 0.02)
	caixa_chanfrada(st, Vector3(0, 0.27, fz + 0.03), Vector3(0.035, 0.07, 0.01), miolo, 0.008)
	caixa_chanfrada(st, Vector3(0, 0.31, fz + 0.03), Vector3(0.05, 0.05, 0.01), miolo, 0.015)
	_base = st.commit()
	# ---- tampa: ripas num arco de círculo, tampas laterais, cintas
	var k := SurfaceTool.new()
	k.begin(Mesh.PRIMITIVE_TRIANGLES)
	var R := 0.3
	var yc := 0.02 - R * 0.42
	var amax := acos(0.42)
	var nr := 5
	for i in nr:
		var a := lerpf(-amax, amax, (float(i) + 0.5) / nr)
		var bas := Basis(Vector3.RIGHT, a)
		var c := Vector3(0, yc, 0) + bas * Vector3(0, R - 0.025, 0)
		caixa_chanfrada(k, c, Vector3(W - 0.07, 0.05, 2.0 * amax * R / nr + 0.01), madeiras[(i + 1) % 4], 0.016, bas)
	# tampas laterais (segmento de círculo), madeira escura
	for sx in [-1.0, 1.0]:
		var xs: float = sx * (W * 0.5 - 0.035)
		var pts: Array = [Vector3(xs, 0.02, 0)]
		for i in 13:
			var a := lerpf(-amax, amax, float(i) / 12.0)
			pts.append(Vector3(xs, yc + cos(a) * (R - 0.01), sin(a) * (R - 0.01)))
		for i in range(1, pts.size() - 1):
			# dos dois lados (é uma chapa fina)
			for lado in [1.0, -1.0]:
				var tri := [pts[0], pts[i], pts[i + 1]] if lado > 0 else [pts[0], pts[i + 1], pts[i]]
				for q in tri:
					k.set_color(escura)
					k.set_normal(Vector3(sx * lado, 0, 0))
					k.add_vertex(q)
	caixa_chanfrada(k, Vector3(0, 0.012, 0), Vector3(W - 0.04, 0.024, D - 0.04), escura.darkened(0.25), 0.008)
	for sz in [-1.0, 1.0]:
		caixa_chanfrada(k, Vector3(0, 0.025, sz * (D * 0.5 - 0.01)), Vector3(W + 0.02, 0.05, 0.06), ouro_esc, 0.015)
	for sx in [-1.0, 1.0]:
		caixa_chanfrada(k, Vector3(sx * (W * 0.5 - 0.01), 0.025, 0), Vector3(0.06, 0.05, D + 0.02), ouro_esc, 0.015)
	# cintas douradas acompanhando o arco, com rebites
	for x in [-(W * 0.5 - 0.075), 0.0, W * 0.5 - 0.075]:
		var larg := 0.07 if x == 0.0 else 0.1
		for i in 7:
			var a := lerpf(-amax, amax, (float(i) + 0.5) / 7.0)
			var bas := Basis(Vector3.RIGHT, a)
			var c := Vector3(x, yc, 0) + bas * Vector3(0, R + 0.008, 0)
			caixa_chanfrada(k, c, Vector3(larg, 0.03, 2.0 * amax * R / 7.0 + 0.012), ouro, 0.01, bas)
			if i % 2 == 1 and x != 0.0:
				caixa_chanfrada(k, Vector3(x, yc, 0) + bas * Vector3(0, R + 0.03, 0), Vector3(0.03, 0.02, 0.03), ouro_esc, 0.008, bas)
	# ferrolho que desce sobre a fechadura
	caixa_chanfrada(k, Vector3(0, 0.0, D * 0.5 + 0.04), Vector3(0.12, 0.12, 0.035), ouro, 0.02)
	caixa_chanfrada(k, Vector3(0, -0.02, D * 0.5 + 0.06), Vector3(0.05, 0.05, 0.02), ouro_esc, 0.012)
	_tampa = k.commit()

## Anima o brilho (chamado pela partida só para baús perto da câmera).
func animar(delta: float, cam: Vector3) -> void:
	if aberto:
		return
	_t += delta
	var pulso := 0.75 + 0.25 * sin(_t * 3.0)
	_halo.scale = Vector3.ONE * pulso
	_pivo_tampa.rotation.x = -absf(sin(_t * 2.2)) * 0.03
	_som -= delta
	if _som <= 0.0:
		_som = 2.6
		if global_position.distance_squared_to(cam) < 18.0 * 18.0:
			Sfx.play_at("bau_brilho", global_position + Vector3.UP * 0.5, -12.0)

## Abre o baú (uma vez). A partida espalha o loot.
func abrir() -> bool:
	if aberto:
		return false
	aberto = true
	_halo.visible = false
	var tw := create_tween()
	tw.tween_property(_pivo_tampa, "rotation:x", -0.25, 0.08)
	tw.tween_property(_pivo_tampa, "rotation:x", -1.95, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play_at("bau_abrir", global_position + Vector3.UP * 0.5, -2.0)
	_dentro.visible = true
	_facho.visible = true
	var mf: StandardMaterial3D = _facho.material_override
	var tf := create_tween()
	tf.tween_property(mf, "albedo_color:a", 0.55, 0.15)
	tf.tween_property(mf, "albedo_color:a", 0.0, 1.4).set_ease(Tween.EASE_IN)
	tf.tween_callback(func() -> void: _facho.visible = false)
	var td := create_tween()
	td.tween_interval(2.5)
	td.tween_property(_mat_dentro_local(), "albedo_color", Color(0.55, 0.42, 0.2), 1.5)
	return true

func _mat_dentro_local() -> StandardMaterial3D:
	# cada baú aberto apaga o próprio brilho (cópia só quando abre)
	if _dentro.material_override == _mat_dentro:
		_dentro.material_override = _mat_dentro.duplicate()
	return _dentro.material_override
