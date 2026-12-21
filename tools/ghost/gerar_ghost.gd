extends SceneTree
## Prepara o Ghost (Tripo, malha estática em pose T) para o jogo, com esqueleto próprio:
##  - põe em pé, pés no chão, 1,8 m, olhando para +Z (esquerda do personagem = +X);
##  - mede as juntas na própria malha (ombro, cotovelo, punho, quadril, joelho, tornozelo...);
##  - cria 22 ossos (nomes no padrão Mixamo) e pesos de pele com segmentos RÍGIDOS e
##    transições curtas só nas juntas (nada de "borracha": braço, antebraço, coxa e canela
##    não esticam nem torcem; só a junta dobra);
##  - salva a cena do jogador (malha completa + LODs) e a dos bots (~8 mil triângulos);
##  - reduz as texturas: jogador 1024 px (cor + relevo), bots 512 px (só cor).
## Uso: godot --headless --path . --script res://tools/ghost/gerar_ghost.gd
## Depois: godot --headless --path . --import

const ORIGEM := "res://assets/ghost/ghost.fbx"
const SAIDA := "res://assets/ghost/"
const ALTURA := 1.8

const OSSOS := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
const PAI := [-1, 0, 1, 2, 3, 4, 3, 6, 7, 8, 3, 10, 11, 12, 0, 14, 15, 16, 0, 18, 19, 20]

var vs: PackedVector3Array

func _init() -> void:
	var cena: Node3D = load(ORIGEM).instantiate()
	var mi: MeshInstance3D = cena.get_child(0)
	var xf: Transform3D = mi.transform
	var mat: StandardMaterial3D = mi.mesh.surface_get_material(0)
	var a := mi.mesh.surface_get_arrays(0)
	vs = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ts: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
	_endireitar(xf, ns, ts)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_TANGENT] = ts
	var j := _medir()
	var pos := _posicoes(j)
	_pesos(a, j)
	for bot in [false, true]:
		var arr := a.duplicate()
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
		im.generate_lods(25.0, 60.0, [])
		if bot:
			var escolhido := -1
			for l in im.get_surface_lod_count(0):
				if im.get_surface_lod_indices(0, l).size() / 3 <= 8500:
					escolhido = l
					break
			arr[Mesh.ARRAY_INDEX] = im.get_surface_lod_indices(0, maxi(escolhido, 0))
			arr[Mesh.ARRAY_TANGENT] = null
			im = ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
			im.generate_lods(25.0, 60.0, [])
		var malha := im.get_mesh()
		print("%s: %d tris, %d LODs" % ["bot" if bot else "jogador", (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, im.get_surface_lod_count(0)])
		_salvar_cena(malha, pos, SAIDA + ("ghost_bot.scn" if bot else "ghost_jogador.scn"))
	_texturas(mat)
	print("PRONTO")
	quit()

# ---------------------------------------------------------------- 1) em pé, 1,8 m
func _endireitar(xf: Transform3D, ns: PackedVector3Array, ts: PackedFloat32Array) -> void:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in vs.size():
		vs[i] = xf * vs[i]
		lo = lo.min(vs[i])
		hi = hi.max(vs[i])
	var k := ALTURA / (hi.y - lo.y)
	var cx := (lo.x + hi.x) * 0.5
	var soma := 0.0
	var n := 0
	for i in vs.size():
		vs[i] = Vector3((vs[i].x - cx) * k, (vs[i].y - lo.y) * k, vs[i].z * k)
		if vs[i].y > 1.0 and vs[i].y < 1.4 and absf(vs[i].x) < 0.15:
			soma += vs[i].z
			n += 1
	var cz := soma / maxf(n, 1)
	var b := xf.basis.orthonormalized()
	for i in vs.size():
		vs[i].z -= cz
		ns[i] = (b * ns[i]).normalized()
		if ts.size() >= vs.size() * 4:
			var t := (b * Vector3(ts[i * 4], ts[i * 4 + 1], ts[i * 4 + 2])).normalized()
			ts[i * 4] = t.x
			ts[i * 4 + 1] = t.y
			ts[i * 4 + 2] = t.z

# ---------------------------------------------------------------- 2) medidas
func _media(filtro: Callable) -> Vector3:
	var s := Vector3.ZERO
	var n := 0
	for p in vs:
		if filtro.call(p):
			s += p
			n += 1
	return s / maxf(n, 1)

func _medir() -> Dictionary:
	var j := {}
	var ys := PackedFloat32Array()
	var zs := PackedFloat32Array()
	var xmax := 0.0
	for p in vs:
		if absf(p.x) > 0.45:
			ys.append(p.y)
			zs.append(p.z)
		xmax = maxf(xmax, absf(p.x))
	ys.sort()
	zs.sort()
	j.braco_y = ys[ys.size() / 2]
	j.braco_z = zs[zs.size() / 2]
	j.mao_fim = xmax
	var hw := 0.0
	for p in vs:
		if absf(p.y - (float(j.braco_y) - 0.2)) < 0.03 and absf(p.x) < 0.4:
			hw = maxf(hw, absf(p.x))
	j.tronco_hw = hw
	j.ombro_x = clampf(hw + 0.01, 0.15, 0.22)
	# punho: onde a espessura vertical do braço cai (manga -> mão)
	var esp := {}
	for p in vs:
		var ax := absf(p.x)
		if ax > 0.3 and absf(p.y - float(j.braco_y)) < 0.12:
			var bkt := int(ax * 100.0)
			if not esp.has(bkt):
				esp[bkt] = [INF, -INF]
			esp[bkt][0] = minf(esp[bkt][0], p.y)
			esp[bkt][1] = maxf(esp[bkt][1], p.y)
	var linha := ""
	var ks := esp.keys()
	ks.sort()
	for bkt in ks:
		linha += "%d:%.3f " % [bkt, esp[bkt][1] - esp[bkt][0]]
	print("  espessura do braço por x(cm): ", linha)
	var punho := xmax - 0.16
	var maior := 0.0
	for bkt in range(30, 50):
		if esp.has(bkt):
			maior = maxf(maior, esp[bkt][1] - esp[bkt][0])
	for bkt in range(50, int(xmax * 100.0)):
		if esp.has(bkt) and esp[bkt][1] - esp[bkt][0] < maior * 0.6:
			punho = bkt / 100.0
			break
	j.punho_x = punho
	j.cotovelo_x = float(j.ombro_x) + (punho - float(j.ombro_x)) * 0.52
	var cab := 0.0
	var ncab := 0
	for p in vs:
		if p.y > 1.65:
			cab += p.z
			ncab += 1
	j.cabeca_z = cab / maxf(ncab, 1)
	j.joelho_y = 0.285 * ALTURA
	j.quadril_y = 0.495 * ALTURA
	j.tornozelo_y = 0.075 * ALTURA
	for lado in [1.0, -1.0]:
		var s := "e" if lado > 0.0 else "d"
		var jy: float = j.joelho_y
		var ty: float = j.tornozelo_y
		j["coxa_" + s] = _media(func(p: Vector3) -> bool: return p.x * lado > 0.02 and absf(p.y - 0.75) < 0.03)
		j["joelho_" + s] = _media(func(p: Vector3) -> bool: return p.x * lado > 0.02 and absf(p.y - jy) < 0.03)
		j["tornozelo_" + s] = _media(func(p: Vector3) -> bool: return p.x * lado > 0.02 and absf(p.y - ty) < 0.02)
		var zmin := INF
		var zmax := -INF
		for p in vs:
			if p.x * lado > 0.02 and p.y < 0.06:
				zmin = minf(zmin, p.z)
				zmax = maxf(zmax, p.z)
		j["dedos_z_" + s] = zmin + (zmax - zmin) * 0.72
	for k in j:
		print("  ", k, " = ", j[k])
	return j

func _posicoes(j: Dictionary) -> Array:
	var p := []
	p.resize(OSSOS.size())
	var by: float = j.braco_y
	var bz: float = j.braco_z
	p[0] = Vector3(0, 0.97, 0)
	p[1] = Vector3(0, 1.08, 0)
	p[2] = Vector3(0, 1.2, 0)
	p[3] = Vector3(0, 1.32, 0)
	p[4] = Vector3(0, 0.835 * ALTURA, float(j.cabeca_z) * 0.5)
	p[5] = Vector3(0, 0.868 * ALTURA, float(j.cabeca_z))
	for lado in [1.0, -1.0]:
		var o := 6 if lado > 0.0 else 10
		p[o] = Vector3(lado * 0.04, by - 0.02, bz)
		p[o + 1] = Vector3(lado * float(j.ombro_x), by, bz)
		p[o + 2] = Vector3(lado * float(j.cotovelo_x), by, bz)
		p[o + 3] = Vector3(lado * float(j.punho_x), by, bz)
		var s := "e" if lado > 0.0 else "d"
		var l := 14 if lado > 0.0 else 18
		var coxa: Vector3 = j["coxa_" + s]
		var joelho: Vector3 = j["joelho_" + s]
		var torn: Vector3 = j["tornozelo_" + s]
		p[l] = Vector3(coxa.x, float(j.quadril_y), coxa.z)
		p[l + 1] = Vector3(joelho.x, float(j.joelho_y), joelho.z)
		p[l + 2] = Vector3(torn.x, float(j.tornozelo_y), torn.z)
		p[l + 3] = Vector3(torn.x, 0.03, float(j["dedos_z_" + s]))
	for i in OSSOS.size():
		print("  osso %-14s %s" % [OSSOS[i], p[i]])
	return p

# ---------------------------------------------------------------- 3) pesos
static func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)

## Pesos ao longo de uma cadeia: juntas em t = js[i] com meia-largura ws[i].
static func _cadeia(t: float, js: Array, ws: Array) -> Array:
	var s := [1.0]
	for i in js.size():
		s.append(_ss(float(js[i]) - float(ws[i]), float(js[i]) + float(ws[i]), t))
	s.append(0.0)
	var out := []
	for i in js.size() + 1:
		out.append(maxf(float(s[i]) - float(s[i + 1]), 0.0))
	return out

func _pesos(a: Array, j: Dictionary) -> void:
	var ossos := PackedInt32Array()
	var pesos := PackedFloat32Array()
	ossos.resize(vs.size() * 4)
	pesos.resize(vs.size() * 4)
	var by: float = j.braco_y
	var shx: float = j.ombro_x
	var qy: float = j.quadril_y
	var cz: float = j.cabeca_z
	var cont := {}
	for i in vs.size():
		var p := vs[i]
		var w := {}
		var ax := absf(p.x)
		var esq := p.x > 0.0
		var wa := 0.0
		if p.y > 1.1:
			wa = _ss(shx - 0.05, shx + 0.04, ax) * (1.0 - _ss(0.11, 0.17, absf(p.y - by)))
		var wl := 1.0 - _ss(qy - 0.14, qy + 0.04, p.y)
		var tronco := (1.0 - wa) * (1.0 - wl)
		var wc := tronco * _ss(0.07, 0.15, ax) * _ss(by - 0.1, by, p.y) * (1.0 - _ss(by + 0.1, by + 0.16, p.y)) * 0.8
		tronco -= wc
		_soma(w, 6 if esq else 10, wc)
		var col := _cadeia(p.y, [1.05, 1.17, 1.29, 1.48, 1.565], [0.05, 0.05, 0.05, 0.035, 0.025])
		var r := Vector2(p.x, p.z - cz).length()
		if p.y < 1.66:
			var dentro := 1.0 - _ss(0.085, 0.11, r)
			col[4] = float(col[4]) + float(col[5]) * (1.0 - dentro)
			col[5] = float(col[5]) * dentro
		for k in 6:
			_soma(w, k, float(col[k]) * tronco)
		if wa > 0.0:
			var ca := _cadeia(ax, [j.cotovelo_x, j.punho_x], [0.04, 0.025])
			var o := 7 if esq else 11
			for k in 3:
				_soma(w, o + k, float(ca[k]) * wa)
		if wl > 0.0:
			var cl := _cadeia(-p.y, [-float(j.joelho_y), -float(j.tornozelo_y)], [0.045, 0.03])
			var lados := []
			if p.y > 0.79:
				var se := _ss(-0.03, 0.03, p.x)
				lados = [[14, se], [18, 1.0 - se]]
			else:
				lados = [[14 if esq else 18, 1.0]]
			for ld in lados:
				var base: int = ld[0]
				var f: float = float(ld[1]) * wl
				if f <= 0.0:
					continue
				var dz: float = j["dedos_z_" + ("e" if base == 14 else "d")]
				var dedo := _ss(dz - 0.02, dz + 0.02, p.z) * (1.0 - _ss(0.07, 0.11, p.y))
				_soma(w, base, float(cl[0]) * f)
				_soma(w, base + 1, float(cl[1]) * f)
				_soma(w, base + 2, float(cl[2]) * f * (1.0 - dedo))
				_soma(w, base + 3, float(cl[2]) * f * dedo)
		var lista := w.keys().filter(func(x: int) -> bool: return w[x] > 0.001)
		lista.sort_custom(func(x: int, y: int) -> bool: return w[x] > w[y])
		var tot := 0.0
		for k in mini(lista.size(), 4):
			tot += float(w[lista[k]])
		for k in 4:
			if k < lista.size() and tot > 0.0:
				ossos[i * 4 + k] = lista[k]
				pesos[i * 4 + k] = float(w[lista[k]]) / tot
			else:
				ossos[i * 4 + k] = 0
				pesos[i * 4 + k] = 1.0 if (k == 0 and tot <= 0.0) else 0.0
		if lista.size() > 0:
			cont[lista[0]] = int(cont.get(lista[0], 0)) + 1
	a[Mesh.ARRAY_BONES] = ossos
	a[Mesh.ARRAY_WEIGHTS] = pesos
	for k in cont:
		print("  vértices dominados por %-14s %d" % [OSSOS[k], cont[k]])

static func _soma(w: Dictionary, k: int, v: float) -> void:
	if v > 0.0:
		w[k] = float(w.get(k, 0.0)) + v

# ---------------------------------------------------------------- 4) cena
func _salvar_cena(malha: ArrayMesh, pos: Array, caminho: String) -> void:
	var raiz := Node3D.new()
	raiz.name = "Ghost"
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	raiz.add_child(sk)
	sk.owner = raiz
	var skin := Skin.new()
	for i in OSSOS.size():
		sk.add_bone(OSSOS[i])
		if PAI[i] >= 0:
			sk.set_bone_parent(i, PAI[i])
		var origem: Vector3 = pos[i]
		var local: Vector3 = origem - (pos[PAI[i]] if PAI[i] >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis(), local))
		skin.add_named_bind(OSSOS[i], Transform3D(Basis(), -origem))
	sk.reset_bone_poses()
	var corpo := MeshInstance3D.new()
	corpo.name = "Corpo"
	corpo.mesh = malha
	corpo.skin = skin
	sk.add_child(corpo)
	corpo.owner = raiz
	corpo.skeleton = NodePath("..")
	var pk := PackedScene.new()
	pk.pack(raiz)
	ResourceSaver.save(pk, caminho, ResourceSaver.FLAG_COMPRESS)
	raiz.free()

# ---------------------------------------------------------------- 5) texturas
func _texturas(mat: StandardMaterial3D) -> void:
	var cor: Image = mat.albedo_texture.get_image()
	if cor.is_compressed():
		cor.decompress()
	var c1 := cor.duplicate()
	c1.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	c1.save_jpg(ProjectSettings.globalize_path(SAIDA + "ghost_cor.jpg"), 0.9)
	var c2 := cor.duplicate()
	c2.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	c2.save_jpg(ProjectSettings.globalize_path(SAIDA + "ghost_cor_bot.jpg"), 0.9)
	if mat.normal_texture:
		var nr: Image = mat.normal_texture.get_image()
		if nr.is_compressed():
			nr.decompress()
		nr.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
		nr.save_jpg(ProjectSettings.globalize_path(SAIDA + "ghost_relevo.jpg"), 0.92)
