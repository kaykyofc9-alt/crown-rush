extends SceneTree
## Completa peças que ficaram pela metade no mapa (rodar uma vez):
##  - torii da subida do templo: corrigir_mapa.gd tirou metades soltas perto da rua; voltam do
##    mapa antigo (git show c2872bb:maps/yamato/construcoes/{n,f}_18_06.res numa pasta);
##  - neve (395, -688): resto de 22 triângulos de uma torre já retirada;
##  - passarelas do Brejo: ganham estacas até o chão.
## Uso: godot --headless --path . --script res://tools/yamato/completar_pecas.gd -- <pasta com n_18_06.res e f_18_06.res antigos>
const DIR := "res://maps/yamato/"
const TORII: Array[Vector2] = [Vector2(821, -683), Vector2(826, -689), Vector2(832, -691), Vector2(838, -694)]
const NEVE := Vector2(395, -688)
const BREJO := Vector2(-690, 793)

var mapa: Node

func _initialize() -> void:
	mapa = load("res://scripts/yamato/yamato_map.gd").new()
	mapa._load_heights()
	var velho: String = OS.get_cmdline_user_args()[0]
	var novas := _devolver(velho.path_join("n_18_06.res"), "n_18_06")
	_devolver(velho.path_join("f_18_06.res"), "f_18_06")
	_somar_colisao("18_06", novas)
	_tirar_neve()
	for t in ["06_17", "07_17", "06_18", "07_18"]:
		_estacas(t)
	mapa.free()
	print("COMPLETAR_FIM")
	quit()

static func _k(a: Vector3, b: Vector3, c: Vector3) -> Vector3i:
	return Vector3i(((a + b + c) / 3.0 * 20.0).round())

static func _perto(p: Vector3) -> bool:
	for t in TORII:
		if Vector2(p.x, p.z).distance_to(t) < 6.0:
			return true
	return false

func _gravar(m: ArrayMesh, novos: Dictionary, nome: String) -> void:
	var r := ArrayMesh.new()
	for s in m.get_surface_count():
		var ar: Array = novos.get(s, m.surface_get_arrays(s))
		if ar[Mesh.ARRAY_INDEX].is_empty():
			continue
		r.add_surface_from_arrays(m.surface_get_primitive_type(s), ar, [], {}, m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		var i := r.get_surface_count() - 1
		r.surface_set_name(i, m.surface_get_name(s))
		r.surface_set_material(i, m.surface_get_material(s))
	print("gravou %s: %d" % [nome, ResourceSaver.save(r, DIR + "construcoes/%s.res" % nome, ResourceSaver.FLAG_COMPRESS)])

func _devolver(antigo: String, nome: String) -> PackedVector3Array:
	var v: ArrayMesh = ResourceLoader.load(antigo, "", ResourceLoader.CACHE_MODE_IGNORE)
	var m: ArrayMesh = load(DIR + "construcoes/%s.res" % nome)
	var tem := {}
	var por_nome := {}
	for s in m.get_surface_count():
		por_nome[m.surface_get_name(s)] = s
		var a := m.surface_get_arrays(s)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			var q := _k(a[0][ix[i]], a[0][ix[i + 1]], a[0][ix[i + 2]])
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					for dz in [-1, 0, 1]:
						tem[q + Vector3i(dx, dy, dz)] = true
	var novos := {}
	var faces := PackedVector3Array()
	for s in v.get_surface_count():
		var a := v.surface_get_arrays(s)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var add := PackedInt32Array()
		for i in range(0, ix.size(), 3):
			var p: Array = [a[0][ix[i]], a[0][ix[i + 1]], a[0][ix[i + 2]]]
			if _perto((p[0] + p[1] + p[2]) / 3.0) and not tem.has(_k(p[0], p[1], p[2])):
				for j in 3:
					add.append(ix[i + j])
					faces.append(p[j])
		if add.is_empty():
			continue
		var alvo: int = por_nome.get(v.surface_get_name(s), -1)
		if alvo < 0:
			print("FALHA: %s sem superfície %s" % [nome, v.surface_get_name(s)])
			continue
		var b: Array = novos.get(alvo, m.surface_get_arrays(alvo))
		_juntar(b, a, add)
		novos[alvo] = b
	print("%s: devolvidos %d triângulos" % [nome, faces.size() / 3])
	_gravar(m, novos, nome)
	return faces

## Soma a b os triângulos `add` (índices de a), copiando todos os atributos.
func _juntar(b: Array, a: Array, add: PackedInt32Array) -> void:
	var nb: int = b[0].size()
	var na: int = a[0].size()
	var novo := {}
	var ix: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	for i in add:
		if not novo.has(i):
			novo[i] = nb + novo.size()
		ix.append(novo[i])
	for c in b.size():
		if b[c] == null or c == Mesh.ARRAY_INDEX:
			continue
		var por: int = b[c].size() / nb
		assert(a[c] != null and a[c].size() / na == por)
		var arr = b[c]
		for i: int in novo:
			for j in por:
				arr.append(a[c][i * por + j])
		b[c] = arr
	b[Mesh.ARRAY_INDEX] = ix

func _somar_colisao(t: String, faces: PackedVector3Array) -> void:
	var cam := DIR + "colisao/s_%s.res" % t
	var f := load(cam) as ConcavePolygonShape3D
	var fs := f.get_faces()
	fs.append_array(faces)
	f.set_faces(fs)
	print("colisão %s: +%d triângulos, gravou %d" % [t, faces.size() / 3, ResourceSaver.save(f, cam, ResourceSaver.FLAG_COMPRESS)])

func _tirar_neve() -> void:
	var m: ArrayMesh = load(DIR + "construcoes/n_15_06.res")
	var novos := {}
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var fica := PackedInt32Array()
		for i in range(0, ix.size(), 3):
			var c: Vector3 = (a[0][ix[i]] + a[0][ix[i + 1]] + a[0][ix[i + 2]]) / 3.0
			if Vector2(c.x, c.z).distance_to(NEVE) < 9.0:
				n += 1
			else:
				fica.append_array(ix.slice(i, i + 3))
		a[Mesh.ARRAY_INDEX] = fica
		novos[s] = a
	print("neve: tirados %d triângulos" % n)
	_gravar(m, novos, "n_15_06")
	var cam := DIR + "colisao/s_15_06.res"
	var f := load(cam) as ConcavePolygonShape3D
	var fs := f.get_faces()
	var fica := PackedVector3Array()
	for i in range(0, fs.size(), 3):
		var c := (fs[i] + fs[i + 1] + fs[i + 2]) / 3.0
		if Vector2(c.x, c.z).distance_to(NEVE) >= 9.0:
			fica.append_array(fs.slice(i, i + 3))
	print("neve colisão: %d -> %d" % [fs.size() / 3, fica.size() / 3])
	f.set_faces(fica)
	ResourceSaver.save(f, cam, ResourceSaver.FLAG_COMPRESS)

## Passarela = face de cima (normal para cima) de 2 m de largura e mais de 15 m de comprimento.
func _estacas(t: String) -> void:
	var cam := DIR + "construcoes/n_%s.res" % t
	if not ResourceLoader.exists(cam):
		return
	var m: ArrayMesh = load(cam)
	var novos := {}
	var faces := PackedVector3Array()
	for s in m.get_surface_count():
		if m.surface_get_name(s) != "fosco":
			continue
		var a := m.surface_get_arrays(s)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var topo := {}      # centro -> [ponta a, ponta b]
		var cor := -1       # vértice de uma estaca que já existe
		for i in ix:
			var v: Vector3 = a[0][i]
			var c: Color = a[Mesh.ARRAY_COLOR][i]
			if cor < 0 and absf(c.r - 0.353) < 0.03 and absf(c.g - 0.275) < 0.03 and Vector2(v.x, v.z).distance_to(BREJO) < 70.0:
				cor = i
		for i in range(0, ix.size(), 3):
			var p: Array = [a[0][ix[i]], a[0][ix[i + 1]], a[0][ix[i + 2]]]
			if absf(p[0].y - p[1].y) > 0.02 or absf(p[0].y - p[2].y) > 0.02 or a[Mesh.ARRAY_NORMAL][ix[i]].y < 0.9:
				continue
			if Vector2(p[0].x, p[0].z).distance_to(BREJO) > 80.0:
				continue
			# triângulo retângulo com catetos 2 m e > 15 m; a hipotenusa passa pelo centro
			for j in 3:
				var o: Vector3 = p[j]
				var u: Vector3 = p[(j + 1) % 3] - o
				var w: Vector3 = p[(j + 2) % 3] - o
				if u.length() < w.length():
					var x := u; u = w; w = x
				if absf(w.length() - 2.0) < 0.05 and u.length() > 15.0 and absf(u.normalized().dot(w.normalized())) < 0.01:
					var ce := o + (u + w) * 0.5
					topo[Vector3i((ce * 2.0).round())] = [ce, u.normalized(), w.normalized(), u.length()]
		if topo.is_empty():
			continue
		print("n_%s: %d passarelas, cor da estaca %d" % [t, topo.size(), cor])
		if cor < 0:
			cor = ix[0]
			print("FALHA: sem cor de estaca em ", t)
			continue
		var nv: int = a[0].size()
		for q in topo:
			var ce: Vector3 = topo[q][0]
			var u: Vector3 = topo[q][1]
			var w: Vector3 = topo[q][2]
			var comp: float = topo[q][3]
			var vaos := ceili((comp - 2.0) / 7.0)
			for k in vaos + 1:
				for lado in [-1.0, 1.0]:
					var p: Vector3 = ce + u * ((comp - 2.0) * (float(k) / vaos - 0.5)) + w * lado * 0.8
					var y0: float = mapa.height_at(p.x, p.z) - 0.4
					var y1: float = ce.y - 0.1
					if y1 - y0 < 0.45:
						continue
					var qd := [p + (u + w) * 0.15, p + (u - w) * 0.15, p - (u + w) * 0.15, p + (w - u) * 0.15]
					for j in 4:
						var g: Vector3 = qd[j]
						var h: Vector3 = qd[(j + 1) % 4]
						var no: Vector3 = ((g + h) * 0.5 - p).normalized()
						var tri := [Vector3(g.x, y0, g.z), Vector3(h.x, y0, h.z), Vector3(h.x, y1, h.z), Vector3(g.x, y0, g.z), Vector3(h.x, y1, h.z), Vector3(g.x, y1, g.z)]
						if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(no) > 0.0:
							tri = [tri[0], tri[2], tri[1], tri[3], tri[5], tri[4]]
						for v: Vector3 in tri:
							faces.append(v)
							ix.append(a[0].size())
							for c in a.size():
								if a[c] == null or c == Mesh.ARRAY_INDEX:
									continue
								var arr = a[c]
								if c == Mesh.ARRAY_VERTEX:
									arr.append(v)
								elif c == Mesh.ARRAY_NORMAL:
									arr.append(no)
								else:
									var por: int = arr.size() / (a[0].size() - 1)
									for z in por:
										arr.append(arr[cor * por + z])
								a[c] = arr
		a[Mesh.ARRAY_INDEX] = ix
		novos[s] = a
	if not novos.is_empty():
		print("n_%s: +%d triângulos de estaca" % [t, faces.size() / 3])
		_gravar(m, novos, "n_" + t)
		_somar_colisao(t, faces)
