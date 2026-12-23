extends SceneTree
## Põe outro personagem (GLB com esqueleto Mixamo, pose T) NO CORPO de um que já está no jogo:
## o esqueleto de saída é IGUAL ao do molde (mesmos ossos e índices, mesmas
## posições de repouso; só os dedos ficam nos da mão original), então
## todas as animações, a mira e as armas funcionam sem ajuste. A malha é levada aos ossos do
## molde: cada trecho do corpo (braço, coxa, tronco...) é girado e esticado do osso de origem
## para o osso do molde e os trechos são costurados pelos próprios pesos de pele.
## Salva a cena do jogador (malha completa + LODs) e a dos bots (~8,5 mil triângulos).
## Uso: godot --headless --path . --script res://tools/ghost/gerar_rig_molde.gd -- <glb> <molde.scn> <saida_prefixo>
const TRIS_BOT := 8500
## Osso que dá a direção/comprimento do trecho (os outros só escalam por igual).
## Tronco e cabeça não entram: cada rigger põe a coluna numa altura; o encaixe deles é pelos
## quadris e ombros (ver _tronco).
const FILHO := {"LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "LeftHand": "LeftHandMiddle1",
	"RightArm": "RightForeArm", "RightForeArm": "RightHand", "RightHand": "RightHandMiddle1",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase",
	"RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToeBase"}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var molde: Node3D = (load(args[1]) as PackedScene).instantiate()
	var msk: Skeleton3D = molde.get_node("Esqueleto")
	var alvo := {}
	for b in msk.get_bone_count():
		alvo[msk.get_bone_name(b)] = msk.get_bone_global_rest(b).origin
	var gv: PackedVector3Array = (msk.get_node("Corpo") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var topo_molde := 0.0
	for v in gv:
		topo_molde = maxf(topo_molde, v.y)
	# ---------- origem
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(args[0], st) != OK:
		push_error("falha lendo " + args[0])
		quit(1)
		return
	var cena := doc.generate_scene(st)
	var skel: Skeleton3D = _achar(cena, "Skeleton3D")
	var mi: MeshInstance3D = _achar(cena, "MeshInstance3D")
	var sxf := _global(skel)
	var src := {}
	var nomes := []
	for b in skel.get_bone_count():
		nomes.append(_limpo(skel.get_bone_name(b)))
		src[nomes[b]] = sxf * skel.get_bone_global_rest(b).origin
	# cada osso da origem -> osso do molde (os que não existem lá sobem para o pai)
	var para := []
	for b in skel.get_bone_count():
		var x := b
		while x >= 0 and not alvo.has(nomes[x]):
			x = skel.get_bone_parent(x)
		para.append(nomes[x] if x >= 0 else "Hips")
	var skin := mi.skin
	var bind_m: Array[Transform3D] = []
	var bind_o: Array[String] = []
	for k in skin.get_bind_count():
		var bi := skin.get_bind_bone(k)
		if bi < 0:
			bi = skel.find_bone(skin.get_bind_name(k))
		bind_m.append(sxf * skel.get_bone_global_rest(bi) * skin.get_bind_pose(k))
		bind_o.append(para[bi])
	var a := (mi.mesh as ArrayMesh).surface_get_arrays(0) if mi.mesh is ArrayMesh else (mi.mesh as Mesh).surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var nb := bo.size() / vs.size()
	# escala geral: altura do quadril à cabeça + perna, igual à do molde
	var k: float = (alvo["Head"].y - alvo["LeftFoot"].y) / (src["Head"].y - src["LeftFoot"].y)
	# mapa de cada trecho: origem -> molde
	var mapa := {}
	for nm: String in alvo:
		if not src.has(nm):
			continue
		var b := Basis().scaled(Vector3.ONE * k)
		if FILHO.has(nm) and src.has(FILHO[nm]):
			var ds: Vector3 = src[FILHO[nm]] - src[nm]
			var dt: Vector3 = alvo[FILHO[nm]] - alvo[nm]
			var estica := dt.length() / (ds.length() * k)
			if nm in ["LeftHand", "RightHand"]:
				pass   # mão no tamanho original
			else:
				# ao longo do osso acompanha o comprimento; na largura, só a escala geral
				var e := ds.normalized()
				var est := Basis(Vector3.RIGHT + e * e.x * (estica - 1.0), Vector3.UP + e * e.y * (estica - 1.0), Vector3.BACK + e * e.z * (estica - 1.0))
				b = Basis(Quaternion(ds.normalized(), dt.normalized())) * est
				b = Basis(b.x * k, b.y * k, b.z * k)
			print("  %-14s estica %.2f  gira %.0f°" % [nm, estica, rad_to_deg(ds.angle_to(dt))])
		mapa[nm] = Transform3D(b, (alvo[nm] as Vector3) - b * (src[nm] as Vector3))
	# tronco: do quadril aos ombros, uma peça só (altura e largura pelos ombros, inclinação em z)
	var qs: Vector3 = (src["LeftUpLeg"] + src["RightUpLeg"]) * 0.5
	var qt: Vector3 = (alvo["LeftUpLeg"] + alvo["RightUpLeg"]) * 0.5
	var os: Vector3 = (src["LeftArm"] + src["RightArm"]) * 0.5
	var ot: Vector3 = (alvo["LeftArm"] + alvo["RightArm"]) * 0.5
	var ex: float = (alvo["LeftArm"].x - alvo["RightArm"].x) / (src["LeftArm"].x - src["RightArm"].x)
	var ey := (ot.y - qt.y) / (os.y - qs.y)
	var bt := Basis(Vector3(ex, 0, 0), Vector3((ot.x - qt.x) / (os.y - qs.y), ey, ((ot.z - qt.z) - (os.z - qs.z) * k) / (os.y - qs.y)), Vector3(0, 0, k))
	var tronco := Transform3D(bt, qt - bt * qs)
	for nm: String in ["Hips", "Spine", "Spine1", "Spine2"]:
		mapa[nm] = tronco
	for lado: String in ["Left", "Right"]:
		# ombro: segue o tronco e fecha exatamente na junta do braço
		mapa[lado + "Shoulder"] = Transform3D(bt, (alvo[lado + "Arm"] as Vector3) - bt * (src[lado + "Arm"] as Vector3))
		# dedos: seguem a mão inteira (e os ossos deles vão junto, para o punho fechar certo)
		for nm: String in alvo:
			if nm.begins_with(lado + "Hand") and src.has(nm):
				mapa[nm] = mapa[lado + "Hand"]
				alvo[nm] = (mapa[nm] as Transform3D) * (src[nm] as Vector3)
	# pescoço e cabeça: tamanho original, assentados nos ombros
	var bc := Basis().scaled(Vector3.ONE * k)
	for nm: String in ["Neck", "Head", "HeadTop_End"]:
		mapa[nm] = Transform3D(bc, tronco * os - bc * os)
	print("escala geral %.3f  tronco largura %.2f altura %.2f" % [k, ex, ey])
	for nm: String in ["Neck", "Head"]:
		print("  %s do molde %s, na malha %s" % [nm, alvo[nm], (mapa[nm] as Transform3D) * (src[nm] as Vector3)])
	var ossos := PackedInt32Array()
	var pesos := PackedFloat32Array()
	ossos.resize(vs.size() * 4)
	pesos.resize(vs.size() * 4)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in vs.size():
		var soma := {}
		var m := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
		var tot := 0.0
		for q in nb:
			var w := we[i * nb + q]
			if w <= 0.0001:
				continue
			var j := bo[i * nb + q]
			var nm := bind_o[j]
			soma[nm] = float(soma.get(nm, 0.0)) + w
			var t: Transform3D = (mapa[nm] as Transform3D) * bind_m[j]
			m.basis = Basis(m.basis.x + t.basis.x * w, m.basis.y + t.basis.y * w, m.basis.z + t.basis.z * w)
			m.origin += t.origin * w
			tot += w
		if tot <= 0.0:
			push_error("vértice sem peso")
			continue
		m = Transform3D(Basis(m.basis.x / tot, m.basis.y / tot, m.basis.z / tot), m.origin / tot)
		vs[i] = m * vs[i]
		ns[i] = (m.basis.inverse().transposed() * ns[i]).normalized()
		lo = lo.min(vs[i])
		hi = hi.max(vs[i])
		var lista := []
		for nm: String in soma:
			lista.append([msk.find_bone(nm), soma[nm]])
		lista.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
		var t4 := 0.0
		for q in mini(lista.size(), 4):
			t4 += float(lista[q][1])
		for q in 4:
			ossos[i * 4 + q] = lista[q][0] if q < lista.size() else 0
			pesos[i * 4 + q] = float(lista[q][1]) / t4 if q < lista.size() else 0.0
	# sola no chão (a do molde fica em y = 0): só abaixo do tornozelo, sem mexer nos ossos
	var torn: float = alvo["LeftFoot"].y
	print("caixa %s %s  topo do molde %.3f  sola %.3f" % [lo, hi, topo_molde, lo.y])
	if lo.y < 0.0 or lo.y > 0.01:
		for i in vs.size():
			if vs[i].y < torn:
				vs[i].y = torn - (torn - vs[i].y) * torn / (torn - lo.y)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = a[Mesh.ARRAY_TEX_UV]
	arr[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	arr[Mesh.ARRAY_BONES] = ossos
	arr[Mesh.ARRAY_WEIGHTS] = pesos
	var stool := SurfaceTool.new()
	stool.create_from_arrays(arr)
	stool.generate_tangents()
	arr = stool.commit_to_arrays()
	for bot in [false, true]:
		var ar2 := arr.duplicate()
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar2)
		im.generate_lods(75.0, 60.0, [])
		if bot:
			var esc := 0
			for l in im.get_surface_lod_count(0):
				esc = l
				if im.get_surface_lod_indices(0, l).size() / 3 <= TRIS_BOT:
					break
			ar2[Mesh.ARRAY_INDEX] = im.get_surface_lod_indices(0, esc)
			ar2[Mesh.ARRAY_TANGENT] = null
			_compactar(ar2)
			im = ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar2)
			im.generate_lods(75.0, 60.0, [])
		var lods := []
		for l in im.get_surface_lod_count(0):
			lods.append(im.get_surface_lod_indices(0, l).size() / 3)
		print("%s: %d tris, %d vértices, LODs %s" % ["bot" if bot else "jogador", ar2[Mesh.ARRAY_INDEX].size() / 3, ar2[Mesh.ARRAY_VERTEX].size(), lods])
		_salvar(im.get_mesh(), msk, alvo, args[2] + ("_bot.scn" if bot else "_jogador.scn"))
	cena.free()
	molde.free()
	print("PRONTO")
	quit()

## Tira os vértices que o nível de detalhe dos bots não usa.
func _compactar(ar: Array) -> void:
	var idx: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
	var novo := {}
	var ordem := PackedInt32Array()
	for i in idx.size():
		if not novo.has(idx[i]):
			novo[idx[i]] = ordem.size()
			ordem.append(idx[i])
		idx[i] = novo[idx[i]]
	ar[Mesh.ARRAY_INDEX] = idx
	for t: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		var v: Variant = ar[t]
		var o: Variant = v.duplicate()
		o.resize(ordem.size())
		for i in ordem.size():
			o[i] = v[ordem[i]]
		ar[t] = o
	for t: int in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		var v: Variant = ar[t]
		var o: Variant = v.duplicate()
		o.resize(ordem.size() * 4)
		for i in ordem.size():
			for q in 4:
				o[i * 4 + q] = v[ordem[i] * 4 + q]
		ar[t] = o

func _limpo(n: String) -> String:
	return n.trim_prefix("mixamorig:").trim_prefix("mixamorig_").trim_prefix("mixamorig")

func _achar(n: Node, classe: String) -> Node:
	if n.is_class(classe) or (classe == "MeshInstance3D" and n is MeshInstance3D):
		return n
	for c in n.get_children():
		var r := _achar(c, classe)
		if r:
			return r
	return null

func _global(n: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var x: Node = n
	while x:
		if x is Node3D:
			xf = (x as Node3D).transform * xf
		x = x.get_parent()
	return xf

func _salvar(malha: ArrayMesh, molde: Skeleton3D, pos: Dictionary, caminho: String) -> void:
	var raiz := Node3D.new()
	raiz.name = "Corpo3D"
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	raiz.add_child(sk)
	sk.owner = raiz
	var skin := Skin.new()
	for i in molde.get_bone_count():
		sk.add_bone(molde.get_bone_name(i))
		var o: Vector3 = pos[molde.get_bone_name(i)]
		var p := molde.get_bone_parent(i)
		if p >= 0:
			sk.set_bone_parent(i, p)
			sk.set_bone_rest(i, Transform3D(Basis(), o - (pos[molde.get_bone_name(p)] as Vector3)))
		else:
			sk.set_bone_rest(i, Transform3D(Basis(), o))
		skin.add_named_bind(molde.get_bone_name(i), Transform3D(Basis(), -o))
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
	print(caminho, " erro=", ResourceSaver.save(pk, caminho, ResourceSaver.FLAG_COMPRESS))
	raiz.free()
