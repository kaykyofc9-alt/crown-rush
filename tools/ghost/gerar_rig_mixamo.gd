extends SceneTree
## Monta a cena do personagem a partir do rig automático do Mixamo (convertido para GLB
## pelo Blender: tools_3d/fbx_para_glb.py, fora do projeto).
##  - os 22 ossos usados pelo GhostRig ficam nos MESMOS índices (0..21); dedos, ponta da
##    cabeça e ponta dos pés entram depois (o rig fecha as mãos com eles);
##  - repouso sem rotação (só deslocamento), como o resto do jogo espera;
##  - pesos de pele do Mixamo (deformação suave e correta nas juntas);
##  - em pé, pés em y = 0, olhando para +Z, altura configurável;
##  - salva a cena do jogador (malha completa + LODs) e a dos bots (~8,5 mil triângulos).
## Uso: godot --headless --path . --script res://tools/ghost/gerar_rig_mixamo.gd -- <glb> <saida_prefixo> [altura]
##  ex.: ... -- "C:/.../ghost_rigado.glb" res://assets/ghost/ghost 1.8

const OSSOS := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
const TRIS_BOT := 8500

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var glb: String = args[0]
	var saida: String = args[1]
	var altura := float(args[2]) if args.size() > 2 else 1.8
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(glb, st) != OK:
		push_error("falha lendo " + glb)
		quit(1)
		return
	var cena := doc.generate_scene(st)
	var skel: Skeleton3D = _achar(cena, "Skeleton3D")
	var mi: MeshInstance3D = _achar(cena, "MeshInstance3D")
	var skel_xf := _global(skel)
	var mi_xf := _global(mi)
	# nomes sem o prefixo "mixamorig:"
	var nome_de := {}
	for b in skel.get_bone_count():
		nome_de[b] = _limpo(skel.get_bone_name(b))
	var osso_de := {}
	for b in skel.get_bone_count():
		osso_de[nome_de[b]] = b
	# repouso global de cada osso (espaço da cena)
	var rg := {}
	for b in skel.get_bone_count():
		rg[nome_de[b]] = skel_xf * skel.get_bone_global_rest(b)
	# matriz de pele de cada bind: global_rest * bind_pose
	var skin := mi.skin
	var bind_m: Array[Transform3D] = []
	var bind_nome: Array[String] = []
	for k in skin.get_bind_count():
		var bi := skin.get_bind_bone(k)
		var nm: String = nome_de[bi] if bi >= 0 else _limpo(String(skin.get_bind_name(k)))
		bind_nome.append(nm)
		bind_m.append(skel_xf * skel.get_bone_global_rest(osso_de[nm]) * skin.get_bind_pose(k))
	# ordem final dos ossos
	var ordem: Array = OSSOS.duplicate()
	for b in skel.get_bone_count():
		if not ordem.has(nome_de[b]):
			ordem.append(nome_de[b])
	var idx := {}
	for i in ordem.size():
		idx[ordem[i]] = i
	var pai := []
	for nm: String in ordem:
		var b: int = osso_de[nm]
		var p := skel.get_bone_parent(b)
		pai.append(idx[nome_de[p]] if p >= 0 else -1)
	print("ossos: ", ordem.size(), " binds: ", skin.get_bind_count(), " ex: ", nome_de.values().slice(0, 6))
	# malha em repouso (aplica a pele na pose de repouso)
	var malha_src: ArrayMesh = mi.mesh
	var a := malha_src.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var nb := bo.size() / vs.size()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in vs.size():
		var m := Transform3D()
		m.basis = Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
		var tot := 0.0
		for k in nb:
			var w := we[i * nb + k]
			if w > 0.0:
				var bm := bind_m[bo[i * nb + k]]
				m.basis.x += bm.basis.x * w
				m.basis.y += bm.basis.y * w
				m.basis.z += bm.basis.z * w
				m.origin += bm.origin * w
				tot += w
		if tot <= 0.0:
			m = mi_xf
		vs[i] = m * vs[i]
		ns[i] = (m.basis * ns[i]).normalized()
		lo = lo.min(vs[i])
		hi = hi.max(vs[i])
	# em pé: altura, pés no chão, quadril em x = z = 0
	var k := altura / (hi.y - lo.y)
	var quadril: Vector3 = (rg["Hips"] as Transform3D).origin
	var centro := Vector3(quadril.x, lo.y, quadril.z)
	for i in vs.size():
		vs[i] = (vs[i] - centro) * k
	var pos := []
	for nm: String in ordem:
		pos.append(((rg[nm] as Transform3D).origin - centro) * k)
	print("altura %.3f m (escala %.4f)  quadril %s  cabeça %s  mão e %s" % [altura, k, pos[0], pos[5], pos[9]])
	# pesos com os índices novos (até 4 por vértice)
	var ossos := PackedInt32Array()
	var pesos := PackedFloat32Array()
	ossos.resize(vs.size() * 4)
	pesos.resize(vs.size() * 4)
	for i in vs.size():
		var lista := []
		for kk in nb:
			var w := we[i * nb + kk]
			if w > 0.0001:
				lista.append([idx[bind_nome[bo[i * nb + kk]]], w])
		lista.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
		var tot := 0.0
		for kk in mini(lista.size(), 4):
			tot += float(lista[kk][1])
		for kk in 4:
			if kk < lista.size() and tot > 0.0:
				ossos[i * 4 + kk] = lista[kk][0]
				pesos[i * 4 + kk] = float(lista[kk][1]) / tot
			else:
				ossos[i * 4 + kk] = 0
				pesos[i * 4 + kk] = 1.0 if (kk == 0 and tot <= 0.0) else 0.0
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
		im.generate_lods(25.0, 60.0, [])
		if bot:
			var escolhido := 0
			for l in im.get_surface_lod_count(0):
				if im.get_surface_lod_indices(0, l).size() / 3 <= TRIS_BOT:
					escolhido = l
					break
			ar2[Mesh.ARRAY_INDEX] = im.get_surface_lod_indices(0, escolhido)
			ar2[Mesh.ARRAY_TANGENT] = null
			im = ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar2)
			im.generate_lods(25.0, 60.0, [])
		print("%s: %d tris, %d LODs" % ["bot" if bot else "jogador", (ar2[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, im.get_surface_lod_count(0)])
		_salvar(im.get_mesh(), ordem, pai, pos, saida + ("_bot.scn" if bot else "_jogador.scn"))
	cena.free()
	print("PRONTO")
	quit()

func _limpo(n: String) -> String:
	return n.trim_prefix("mixamorig:").trim_prefix("mixamorig_").trim_prefix("mixamorig")

func _achar(n: Node, classe: String) -> Node:
	if n.is_class(classe):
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

func _salvar(malha: ArrayMesh, ordem: Array, pai: Array, pos: Array, caminho: String) -> void:
	var raiz := Node3D.new()
	raiz.name = "Ghost"
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	raiz.add_child(sk)
	sk.owner = raiz
	var skin := Skin.new()
	for i in ordem.size():
		sk.add_bone(ordem[i])
		if int(pai[i]) >= 0:
			sk.set_bone_parent(i, pai[i])
		var origem: Vector3 = pos[i]
		var local: Vector3 = origem - (pos[pai[i]] as Vector3 if int(pai[i]) >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis(), local))
		skin.add_named_bind(ordem[i], Transform3D(Basis(), -origem))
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
