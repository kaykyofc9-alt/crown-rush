extends SceneTree
## Rig de outro personagem em pose T copiando o rig do Ghost (esqueleto Mixamo com dedos):
##  - põe a malha nova em pé (Y para cima, olhando +Z, pés em y = 0, altura pedida);
##  - casa as proporções com o Ghost por eixo (largura de braços abertos, altura) e
##    corrige a altura dos braços (pose T) separadamente;
##  - cada vértice novo recebe a média dos pesos dos 4 vértices mais próximos do Ghost
##    (grade espacial, rápido e leve: nada de cálculo de calor no Blender);
##  - o esqueleto é o do Ghost levado de volta às proporções da malha nova.
## Uso: godot --headless --path . --script res://tools/ghost/gerar_rig_transferido.gd -- \
##      <malha.glb (Z para cima, frente -Y)> <saida_prefixo> <altura>
## ex.: ... -- "C:/.../feminina_38k.glb" res://assets/feminina/feminina 1.72

const MOLDE := "res://assets/ghost/ghost_jogador.scn"
const TRIS_BOT := 8500
const CEL := 0.04

var g_vs: PackedVector3Array
var g_bo: PackedInt32Array
var g_we: PackedFloat32Array
var grade := {}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var altura := float(args[2])
	# ---------- molde (Ghost)
	var molde: Node3D = (load(MOLDE) as PackedScene).instantiate()
	var gsk: Skeleton3D = molde.get_node("Esqueleto")
	var gmi: MeshInstance3D = gsk.get_node("Corpo")
	var ga := (gmi.mesh as ArrayMesh).surface_get_arrays(0)
	g_vs = ga[Mesh.ARRAY_VERTEX]
	g_bo = ga[Mesh.ARRAY_BONES]
	g_we = ga[Mesh.ARRAY_WEIGHTS]
	var nossos := gsk.get_bone_count()
	var gpos: Array[Vector3] = []
	for b in nossos:
		gpos.append(gsk.get_bone_global_rest(b).origin)
	# ---------- malha nova
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(args[0], st) != OK:
		push_error("falha lendo " + args[0])
		quit(1)
		return
	var cena := doc.generate_scene(st)
	var mi: MeshInstance3D = _achar(cena, "MeshInstance3D")
	var xf := _global(mi)
	var a := (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in vs.size():
		var p := xf * vs[i]
		# o GLB veio com Z para cima e frente -Y (FBX do Tripo); o GLTF do Godot já
		# converte para Y para cima, então só confere pela caixa
		vs[i] = p
		lo = lo.min(p)
		hi = hi.max(p)
	var tam := hi - lo
	print("caixa original ", lo, " ", hi)
	if tam.z > tam.y:
		# ainda Z para cima: (x, y, z) -> (x, z, -y)
		lo = Vector3(INF, INF, INF)
		hi = -lo
		for i in vs.size():
			vs[i] = Vector3(vs[i].x, vs[i].z, -vs[i].y)
			lo = lo.min(vs[i])
			hi = hi.max(vs[i])
	var k := altura / (hi.y - lo.y)
	var meio := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
	for i in vs.size():
		vs[i] = (vs[i] - meio) * k
	# ---------- proporções: nova -> espaço do Ghost
	var glo := Vector3(INF, INF, INF)
	var ghi := -glo
	for p in g_vs:
		glo = glo.min(p)
		ghi = ghi.max(p)
	var nlo := Vector3(INF, INF, INF)
	var nhi := -nlo
	for p in vs:
		nlo = nlo.min(p)
		nhi = nhi.max(p)
	var esc := Vector3((ghi.x - glo.x) / (nhi.x - nlo.x), (ghi.y - glo.y) / (nhi.y - nlo.y), 0.0)
	esc.z = (esc.x + esc.y) * 0.5
	var g_cz := (glo.z + ghi.z) * 0.5
	var n_cz := (nlo.z + nhi.z) * 0.5
	# altura dos braços em pose T (mediana dos pontos com |x| grande)
	var g_braco := _braco_y(g_vs, 0.62 * ghi.x)
	var n_braco := _braco_y(vs, 0.62 * nhi.x) * esc.y
	var ombro_x := absf(gpos[7].x)  # LeftArm no Ghost
	print("escala ", esc, "  braço ghost %.3f nova(esc) %.3f" % [g_braco, n_braco])
	_montar_grade()
	print("molde: vs %d bo %d we %d grade %d ex bo %s we %s" % [g_vs.size(), g_bo.size(), g_we.size(), grade.size(), g_bo.slice(0, 8), g_we.slice(0, 8)])
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	bo.resize(vs.size() * 4)
	we.resize(vs.size() * 4)
	var i_cabeca := gsk.find_bone("Head")
	var i_pescoco := gsk.find_bone("Neck")
	print("cabeça %d pescoço %d" % [i_cabeca, i_pescoco])
	var pesos: Array = []
	for i in vs.size():
		var q := Vector3(vs[i].x * esc.x, vs[i].y * esc.y, (vs[i].z - n_cz) * esc.z + g_cz)
		q.y += (g_braco - n_braco) * smoothstep(ombro_x * 0.7, ombro_x * 1.3, absf(q.x))
		var w := _pesos_perto(q)
		# cabelo (topo da cabeça e rabo de cavalo atrás do pescoço): 100% cabeça; com os
		# pesos do pescoço/costas ele esticava e espetava quando a cabeça virava
		var hy := gpos[i_cabeca].y
		var ny := gpos[i_pescoco].y
		var atras := q.z < gpos[i_cabeca].z - 0.06 and absf(q.x) < 0.17 and q.y > ny - 0.16
		if q.y > lerpf(ny, hy, 0.55) or atras:
			w = {i_cabeca: 1.0}
		elif q.y > ny - 0.02 and absf(q.x) < 0.12:
			var t := smoothstep(ny - 0.02, lerpf(ny, hy, 0.55), q.y)
			if t > 0.0:
				w = {i_cabeca: t, i_pescoco: 1.0 - t}
		pesos.append(w)
	# suavização: média com os vizinhos da malha soldada (tira degraus que esticam a pele)
	pesos = _suavizar(vs, a[Mesh.ARRAY_INDEX], pesos, 3)
	for i in vs.size():
		var w: Dictionary = pesos[i]
		var lista := w.keys()
		lista.sort_custom(func(x: int, y: int) -> bool: return w[x] > w[y])
		var tot := 0.0
		for j in mini(lista.size(), 4):
			tot += float(w[lista[j]])
		for j in 4:
			if j < lista.size() and tot > 0.0:
				bo[i * 4 + j] = lista[j]
				we[i * 4 + j] = float(w[lista[j]]) / tot
			else:
				bo[i * 4 + j] = 0
				we[i * 4 + j] = 1.0 if (j == 0 and tot <= 0.0) else 0.0
	var dom := {}
	for i in vs.size():
		dom[bo[i * 4]] = int(dom.get(bo[i * 4], 0)) + 1
	print("dominantes: ", dom)
	# ---------- esqueleto: Ghost levado às proporções novas
	var pos: Array[Vector3] = []
	for b in nossos:
		var g := gpos[b]
		var bx := absf(g.x)
		var gy := g.y - (g_braco - n_braco) * smoothstep(ombro_x * 0.7, ombro_x * 1.3, bx)
		pos.append(Vector3(g.x / esc.x, gy / esc.y, (g.z - g_cz) / esc.z + n_cz))
	print("quadril ", pos[0], " cabeça ", pos[5], " mão e ", pos[9])
	# ---------- normais suaves soldadas por posição (sem costura nas emendas de UV)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	var soma := {}
	for t in range(0, idx.size(), 3):
		var n := (vs[idx[t + 2]] - vs[idx[t]]).cross(vs[idx[t + 1]] - vs[idx[t]])
		for j in 3:
			var ch := _chave(vs[idx[t + j]])
			soma[ch] = (soma.get(ch, Vector3.ZERO) as Vector3) + n
	for i in vs.size():
		ns[i] = (soma.get(_chave(vs[i]), Vector3.UP) as Vector3).normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = a[Mesh.ARRAY_TEX_UV]
	arr[Mesh.ARRAY_INDEX] = idx
	arr[Mesh.ARRAY_BONES] = bo
	arr[Mesh.ARRAY_WEIGHTS] = we
	var stool := SurfaceTool.new()
	stool.create_from_arrays(arr)
	stool.generate_tangents()
	arr = stool.commit_to_arrays()
	var nomes: Array = []
	var pais: Array = []
	for b in nossos:
		nomes.append(gsk.get_bone_name(b))
		pais.append(gsk.get_bone_parent(b))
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
		print("%s: %d tris" % ["bot" if bot else "jogador", (ar2[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
		_salvar(im.get_mesh(), nomes, pais, pos, args[1] + ("_bot.scn" if bot else "_jogador.scn"))
	cena.free()
	molde.free()
	print("PRONTO")
	quit()

static func _chave(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))

func _braco_y(pts: PackedVector3Array, xmin: float) -> float:
	var ys := PackedFloat32Array()
	for p in pts:
		if absf(p.x) > xmin:
			ys.append(p.y)
	ys.sort()
	return ys[ys.size() / 2] if ys.size() > 0 else 0.0

func _celula(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CEL), floori(p.y / CEL), floori(p.z / CEL))

func _montar_grade() -> void:
	for i in g_vs.size():
		var c := _celula(g_vs[i])
		# PackedInt32Array é copiado por valor: usar Array comum
		if not grade.has(c):
			grade[c] = []
		(grade[c] as Array).append(i)

## Pesos somados dos 4 vértices do Ghost mais próximos (inverso da distância).
func _pesos_perto(q: Vector3) -> Dictionary:
	var c := _celula(q)
	var melhores: Array = []  # [dist2, indice]
	var r := 1
	while r <= 6:
		melhores.clear()
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				for z in range(-r, r + 1):
					var cel: Vector3i = c + Vector3i(x, y, z)
					if grade.has(cel):
						for i: int in grade[cel]:
							# mesmo lado do corpo (a coxa não puxa a outra perna)
							if absf(q.x) > 0.035 and g_vs[i].x * q.x < 0.0 and absf(g_vs[i].x) > 0.035:
								continue
							melhores.append([q.distance_squared_to(g_vs[i]), i])
		if melhores.size() >= 4:
			break
		r += 1
	melhores.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var w := {}
	for j in mini(4, melhores.size()):
		var i: int = melhores[j][1]
		var f := 1.0 / (sqrt(float(melhores[j][0])) + 0.004)
		for kk in 4:
			var b := g_bo[i * 4 + kk]
			var v := g_we[i * 4 + kk] * f
			if v > 0.0:
				w[b] = float(w.get(b, 0.0)) + v
	return w

## Média ponderada dos pesos com os vizinhos (vértices soldados por posição).
func _suavizar(vs: PackedVector3Array, idx: PackedInt32Array, pesos: Array, passes: int) -> Array:
	var grupo := {}            # chave de posição -> índice de grupo
	var de := PackedInt32Array()
	de.resize(vs.size())
	var n := 0
	for i in vs.size():
		var ch := _chave(vs[i])
		if not grupo.has(ch):
			grupo[ch] = n
			n += 1
		de[i] = grupo[ch]
	var viz: Array = []
	viz.resize(n)
	for g in n:
		viz[g] = {}
	for t in range(0, idx.size(), 3):
		for j in 3:
			var a := de[idx[t + j]]
			var b := de[idx[t + (j + 1) % 3]]
			if a != b:
				(viz[a] as Dictionary)[b] = true
				(viz[b] as Dictionary)[a] = true
	var gw: Array = []
	gw.resize(n)
	for i in vs.size():
		if gw[de[i]] == null:
			gw[de[i]] = _norm(pesos[i])
	for p in passes:
		var novo: Array = []
		novo.resize(n)
		for g in n:
			var acc := {}
			var proprio: Dictionary = gw[g]
			for b in proprio:
				acc[b] = float(proprio[b])
			var vz: Dictionary = viz[g]
			if vz.size() > 0:
				var f := 1.0 / vz.size()
				for o in vz:
					var ow: Dictionary = gw[o]
					for b in ow:
						acc[b] = float(acc.get(b, 0.0)) + float(ow[b]) * f
			novo[g] = _norm(acc)
		gw = novo
	var out: Array = []
	for i in vs.size():
		out.append(gw[de[i]])
	return out

static func _norm(w: Dictionary) -> Dictionary:
	var tot := 0.0
	for b in w:
		tot += float(w[b])
	var r := {}
	if tot <= 0.0:
		return w
	for b in w:
		var v := float(w[b]) / tot
		if v > 0.004:
			r[b] = v
	return r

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

func _salvar(malha: ArrayMesh, nomes: Array, pais: Array, pos: Array[Vector3], caminho: String) -> void:
	var raiz := Node3D.new()
	raiz.name = "Ghost"
	var sk := Skeleton3D.new()
	sk.name = "Esqueleto"
	raiz.add_child(sk)
	sk.owner = raiz
	var skin := Skin.new()
	for i in nomes.size():
		sk.add_bone(nomes[i])
		if int(pais[i]) >= 0:
			sk.set_bone_parent(i, pais[i])
		var local: Vector3 = pos[i] - (pos[pais[i]] if int(pais[i]) >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis(), local))
		skin.add_named_bind(nomes[i], Transform3D(Basis(), -pos[i]))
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
