extends SceneTree
## Monta a cena do buggy (res://assets/carro/buggy.scn) a partir das peças separadas fora
## do projeto (tools_3d/separar_rodas.py + gltfpack): carroceria + 4 rodas.
##  - Z para cima/frente -Y (Tripo) -> Y para cima/frente +Z (padrão do jogo), comprimento real;
##  - cada roda: malha recentrada no próprio centro, dentro de "Giro" (gira no eixo X);
##    as dianteiras ficam dentro de "Direcao" (esterça no eixo Y) — sem esticar UV nem textura;
##  - normais suaves soldadas por posição (sem costura nas emendas de UV) e tangentes.
## Uso: godot --headless --path . --script res://tools/carro/gerar_carro.gd -- <pasta_partes> [comprimento_m]

const SAIDA := "res://assets/carro/"

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	var comp := float(args[1]) if args.size() > 1 else 4.0
	var rodas: Array = JSON.parse_string(FileAccess.get_file_as_string(pasta.path_join("rodas.json")))
	var corpo := _ler(pasta.path_join("carroceria_lp.glb"))
	# escala pelo comprimento da carroceria (eixo Y original)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for p: Vector3 in corpo[0]:
		lo = lo.min(p)
		hi = hi.max(p)
	var k := comp / (hi.y - lo.y)
	print("escala %.3f  caixa %s %s" % [k, lo, hi])
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(SAIDA + "buggy_cor.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load(SAIDA + "buggy_relevo.jpg")
	mat.roughness = 0.72
	mat.metallic_specular = 0.45
	var raiz := Node3D.new()
	raiz.name = "Buggy"
	var mc := MeshInstance3D.new()
	mc.name = "Carroceria"
	mc.mesh = _malha(corpo, k, Vector3.ZERO, mat)
	raiz.add_child(mc)
	mc.owner = raiz
	var info := []
	for i in 4:
		var r: Dictionary = rodas[i]
		var c0: Array = r.centro
		var centro := _conv(Vector3(c0[0], c0[1], c0[2]), k)
		var pv := Node3D.new()
		pv.name = "Roda%d" % i
		pv.position = centro
		raiz.add_child(pv)
		pv.owner = raiz
		var pai := pv
		if r.frente:
			var dirn := Node3D.new()
			dirn.name = "Direcao"
			pv.add_child(dirn)
			dirn.owner = raiz
			pai = dirn
		var giro := Node3D.new()
		giro.name = "Giro"
		pai.add_child(giro)
		giro.owner = raiz
		var mi := MeshInstance3D.new()
		mi.name = "Malha"
		mi.mesh = _malha(_ler(pasta.path_join("roda_%d_lp.glb" % i)), k, centro, mat)
		giro.add_child(mi)
		mi.owner = raiz
		info.append({"pos": centro, "raio": float(r.raio) * k, "frente": bool(r.frente)})
		print("roda %d centro %s raio %.3f" % [i, centro, float(r.raio) * k])
	raiz.set_meta("rodas", info)
	var pk := PackedScene.new()
	pk.pack(raiz)
	ResourceSaver.save(pk, SAIDA + "buggy.scn", ResourceSaver.FLAG_COMPRESS)
	raiz.free()
	print("PRONTO")
	quit()

static func _conv(p: Vector3, k: float) -> Vector3:
	return Vector3(p.x, p.z, -p.y) * k

## [posições, uv, índices] de um GLB simples.
func _ler(caminho: String) -> Array:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(caminho, st) != OK:
		push_error("falha lendo " + caminho)
		return []
	var cena := doc.generate_scene(st)
	var mi: MeshInstance3D = _achar(cena, "MeshInstance3D")
	var xf := Transform3D.IDENTITY
	var x: Node = mi
	while x:
		if x is Node3D:
			xf = (x as Node3D).transform * xf
		x = x.get_parent()
	var a := (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		vs[i] = xf * vs[i]
	var out := [vs, a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX]]
	cena.free()
	return out

func _malha(dados: Array, k: float, centro: Vector3, mat: Material) -> ArrayMesh:
	var vs := PackedVector3Array()
	for p: Vector3 in dados[0]:
		vs.append(_conv(p, k) - centro)
	var idx: PackedInt32Array = dados[2]
	# a conversão de eixos é uma rotação própria: a ordem dos triângulos se mantém
	var soma := {}
	for t in range(0, idx.size(), 3):
		var n := (vs[idx[t + 1]] - vs[idx[t]]).cross(vs[idx[t + 2]] - vs[idx[t]])
		for j in 3:
			var ch := _chave(vs[idx[t + j]])
			soma[ch] = (soma.get(ch, Vector3.ZERO) as Vector3) + n
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	for i in vs.size():
		ns[i] = (soma.get(_chave(vs[i]), Vector3.UP) as Vector3).normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = dados[1]
	arr[Mesh.ARRAY_INDEX] = idx
	var stool := SurfaceTool.new()
	stool.create_from_arrays(arr)
	stool.generate_tangents()
	arr = stool.commit_to_arrays()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

static func _chave(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 5000.0), roundi(p.y * 5000.0), roundi(p.z * 5000.0))

func _achar(n: Node, classe: String) -> Node:
	if n.is_class(classe):
		return n
	for c in n.get_children():
		var r := _achar(c, classe)
		if r:
			return r
	return null
