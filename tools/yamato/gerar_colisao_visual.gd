extends SceneTree
## Colisão das partes VISUAIS que não têm colisão nenhuma (pé afundando, corpo dentro de
## parede). Para cada triângulo visual, empurra o ponto 5 cm para "dentro" da face: se cair
## dentro de uma caixa de colisão (ou abaixo do relevo), a face já está coberta. As faces
## descobertas viram uma forma côncava pequena, salva por ladrilho/setor/construção:
##   maps/yamato/colisao/s_XX_YY.res  (ladrilhos de construções, 125 m)
##   maps/yamato/colisao/e_XX_YY.res  (asfalto dos setores de 250 m)
##   maps/yamato/colisao/local_<tipo>.res (construções exploráveis, espaço local)
## Uso (com janela, para ler MultiMesh): godot --path . --script res://tools/yamato/gerar_colisao_visual.gd
## Só os ladrilhos (s_*.res), em partes: ... -- --ladrilhos=1/3
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const SAIDA := "res://maps/yamato/colisao/"
const Plantas := preload("res://scripts/buildings/pilotos.gd")
const Urbanas := preload("res://scripts/buildings/urbanas.gd")
const ENTRA := 0.05
## Materiais que não são sólidos (luz pintada em quadros, chamas).
const IGNORAR := ["luz", "vidro", "brilho", "folhagem"]
var n := 0
var h := PackedFloat32Array()
var espaco: RID
var _formas := {}
var _corpos: Array[RID] = []
var _ps := PhysicsServer3D
var qp := PhysicsPointQueryParameters3D.new()
var stats := {}

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAIDA))
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	n = f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	espaco = root.get_world_3d().space
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	_caixas(d.colisoes)
	# Construções exploráveis: formas no lugar (cobrem ladrilhos vizinhos) e, longe do mapa,
	# uma cópia de cada tipo na origem deslocada para filtrar a própria malha.
	var plantas := {}
	for registro in d.locais:
		var tipo: String = registro.tipo
		if not plantas.has(tipo):
			var planta = Plantas.new() if tipo in ["biblioteca", "escola", "castelo"] else Urbanas.new()
			plantas[tipo] = planta.gerar(tipo)
		var xf := Transform3D(Basis(Vector3.UP, registro.giro), registro.pos)
		_formas_construcao(plantas[tipo].formas, xf)
	var desloc := {}
	var k := 0
	for tipo in plantas:
		desloc[tipo] = Transform3D(Basis(), Vector3(20000 + k * 300, -3000, 0))
		_formas_construcao(plantas[tipo].formas, desloc[tipo])
		k += 1
	qp.collide_with_areas = false
	qp.collide_with_bodies = true
	qp.collision_mask = 1
	for i in 3:
		await physics_frame
	if "--veg" in OS.get_cmdline_user_args():
		_vegetacao()
		quit()
		return
	if "--analise" in OS.get_cmdline_user_args():
		_analise(["n_11_17.res", "n_13_09.res", "n_05_12.res", "n_19_10.res"])
		quit()
		return
	# --- ladrilhos de construções
	var parte := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ladrilhos="):
			parte = arg.split("=")[1].split("/")
	var lances := _lances(d.colisoes)
	var total_s := 0
	var cont := 0
	for arq in DirAccess.get_files_at(DIR + "construcoes"):
		if not arq.begins_with("n_") or not arq.ends_with(".res"):
			continue
		if not Vector2i(arq.substr(2, 2).to_int(), arq.substr(5, 2).to_int()) in d.tiles:
			continue
		cont += 1
		if parte.size() == 2 and cont % int(parte[1]) != int(parte[0]) % int(parte[1]):
			continue
		var m: Mesh = load(DIR + "construcoes/" + arq)
		var faces := PackedVector3Array()
		for s in m.get_surface_count():
			if m.surface_get_name(s) in IGNORAR:
				continue
			faces.append_array(_descobertas(_faces_superficie(m, s), Transform3D.IDENTITY, true))
		var ab := m.get_aabb().grow(2.0)
		faces = _sem_degraus(faces, lances.filter(func(e: Dictionary) -> bool: return ab.has_point(e.a)))
		total_s += faces.size() / 3
		_salvar(faces, SAIDA + arq.replace("n_", "s_"))
	print("ladrilhos: %d faces descobertas" % total_s)
	if parte.size() == 2:
		for c in _corpos:
			_ps.free_rid(c)
		quit()
		return
	# --- asfalto (superfície "estrada" dos setores de 250 m)
	var total_e := 0
	for arq in DirAccess.get_files_at(DIR + "terreno"):
		if not arq.begins_with("c_") or not arq.ends_with(".res"):
			continue
		var m: Mesh = load(DIR + "terreno/" + arq)
		var faces := PackedVector3Array()
		for s in m.get_surface_count():
			if m.surface_get_name(s) == "estrada":
				faces.append_array(_descobertas(_faces_superficie(m, s), Transform3D.IDENTITY, false, true))
		total_e += faces.size() / 3
		_salvar(faces, SAIDA + arq.replace("c_", "e_"))
	print("asfalto: %d faces descobertas" % total_e)
	# --- construções exploráveis (espaço local)
	for tipo in plantas:
		var dados: Dictionary = plantas[tipo]
		var faces := PackedVector3Array()
		var xf: Transform3D = desloc[tipo]
		for chave in dados.malhas:
			if chave == Urbanas.DISTANTE:
				continue
			var par: Array = dados.malhas[chave]
			if par[0] is MultiMesh:
				var mm: MultiMesh = par[0]
				for s in mm.mesh.get_surface_count():
					var base := _faces_superficie(mm.mesh, s)
					for i in mm.instance_count:
						faces.append_array(_descobertas(base, xf * mm.get_instance_transform(i), false))
			else:
				var mesh: Mesh = par[0]
				for s in mesh.get_surface_count():
					if mesh.surface_get_name(s) in IGNORAR:
						continue
					faces.append_array(_descobertas(_faces_superficie(mesh, s), xf, false))
		# de volta ao espaço local da construção
		var inv := xf.affine_inverse()
		for i in faces.size():
			faces[i] = inv * faces[i]
		faces = _sem_degraus(faces, dados.escadas)
		print("local %s: %d faces descobertas" % [tipo, faces.size() / 3])
		_salvar(faces, SAIDA + "local_%s.res" % tipo)
	_vegetacao()
	for c in _corpos:
		_ps.free_rid(c)
	print("colisão visual pronta em %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()

## Escadas das casas e prédios dos ladrilhos: as caixas inclinadas de construcoes.dat.
func _lances(cols: Dictionary) -> Array:
	var out := []
	for t in cols:
		var a: PackedFloat32Array = cols[t]
		for i in range(0, a.size(), 15):
			var y := Vector3(a[i + 3], a[i + 4], a[i + 5])
			var tam := Vector3(a[i + 12], a[i + 13], a[i + 14])
			if y.y > 0.93 or y.y < 0.75 or tam.x < 0.7 or tam.z < 1.5 or tam.y > 0.5:
				continue
			var c := Vector3(a[i + 9], a[i + 10], a[i + 11]) + y * tam.y * 0.5
			var u := Vector3(a[i + 6], a[i + 7], a[i + 8]) * tam.z * 0.5
			out.append({"a": c - u, "fim": c + u, "largura": tam.x})
	return out

## Os lances já têm uma rampa de colisão lisa (kit_construcao.escada). Os degraus visuais
## ficam ~12 cm acima dela: com eles na colisão a cápsula batia em cada quina e descia a
## escada caindo de 2 em 2 degraus. Tira as faces dos degraus (dentro do volume do lance);
## corrimãos e paredes laterais ficam.
func _sem_degraus(faces: PackedVector3Array, escadas: Array) -> PackedVector3Array:
	if escadas.is_empty():
		return faces
	var out := PackedVector3Array()
	var tirou := 0
	for i in range(0, faces.size() - 2, 3):
		var g := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		var dentro := false
		for e in escadas:
			var a: Vector3 = e.a
			var v: Vector3 = e.fim - a
			var dir := Vector3(v.x, 0, v.z)
			var comp := dir.length()
			dir /= comp
			var rel := g - a
			var t := rel.dot(dir) / comp
			if t < -0.04 or t > 1.04:
				continue
			var lat := absf(rel.dot(Vector3(-dir.z, 0, dir.x)))
			if lat > float(e.largura) * 0.5 - 0.005:
				continue
			var y_rampa := a.y + v.y * clampf(t, 0.0, 1.0)
			if g.y > y_rampa - 0.35 and g.y < y_rampa + 0.3:
				dentro = true
				break
		if dentro:
			tirou += 1
		else:
			out.append_array([faces[i], faces[i + 1], faces[i + 2]])
	print("  degraus fora da colisão: %d faces" % tirou)
	return out

func _salvar(faces: PackedVector3Array, caminho: String) -> void:
	if faces.is_empty():
		if FileAccess.file_exists(caminho):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(caminho))
		return
	var forma := ConcavePolygonShape3D.new()
	forma.backface_collision = true
	forma.set_faces(faces)
	ResourceSaver.save(forma, caminho, ResourceSaver.FLAG_COMPRESS)

func _faces_superficie(m: Mesh, s: int) -> PackedVector3Array:
	var a := m.surface_get_arrays(s)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if a[Mesh.ARRAY_INDEX] == null or (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		return vs
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := PackedVector3Array()
	out.resize(ix.size())
	for i in ix.size():
		out[i] = vs[ix[i]]
	return out

## Devolve só os triângulos (já transformados) sem colisão atrás deles.
func _descobertas(faces: PackedVector3Array, xf: Transform3D, relevo: bool, so_relevo := false) -> PackedVector3Array:
	var out := PackedVector3Array()
	var est := PhysicsServer3D.space_get_direct_state(espaco)
	for i in range(0, faces.size() - 2, 3):
		var a := xf * faces[i]
		var b := xf * faces[i + 1]
		var c := xf * faces[i + 2]
		var nn := (c - a).cross(b - a)
		var area := nn.length() * 0.5
		if area < 0.003:
			continue
		nn = nn.normalized()
		var g := (a + b + c) / 3.0
		var coberta := true
		for p: Vector3 in [g, a.lerp(g, 0.15), b.lerp(g, 0.15), c.lerp(g, 0.15)]:
			var q := p - nn * ENTRA
			if (relevo or so_relevo) and q.y < _altura(q.x, q.z):
				continue
			if so_relevo:
				coberta = false
				break
			qp.position = q
			if est.intersect_point(qp, 1).is_empty():
				coberta = false
				break
		if not coberta:
			out.append_array([a, b, c])
	return out

func _altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := h[j * n + i]
	var h10 := h[j * n + i + 1]
	var h01 := h[(j + 1) * n + i]
	var h11 := h[(j + 1) * n + i + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

func _caixas(cols: Dictionary) -> void:
	for t in cols:
		var arr: PackedFloat32Array = cols[t]
		var corpo := _ps.body_create()
		_ps.body_set_mode(corpo, PhysicsServer3D.BODY_MODE_STATIC)
		_ps.body_set_collision_layer(corpo, 1)
		_ps.body_set_collision_mask(corpo, 0)
		for i in range(0, arr.size(), 15):
			var tam := Vector3(arr[i + 12], arr[i + 13], arr[i + 14])
			if tam.x < 0.05 or tam.y < 0.05 or tam.z < 0.05:
				continue
			var chave := tam.snapped(Vector3.ONE * 0.05)
			if not _formas.has(chave):
				var bx := BoxShape3D.new()
				bx.size = chave
				_formas[chave] = bx
			var xf := Transform3D(Basis(Vector3(arr[i], arr[i + 1], arr[i + 2]), Vector3(arr[i + 3], arr[i + 4], arr[i + 5]),
				Vector3(arr[i + 6], arr[i + 7], arr[i + 8])), Vector3(arr[i + 9], arr[i + 10], arr[i + 11]))
			_ps.body_add_shape(corpo, (_formas[chave] as Shape3D).get_rid(), xf)
		_ps.body_set_space(corpo, espaco)
		_corpos.append(corpo)

func _formas_construcao(formas: Array, xf: Transform3D) -> void:
	var corpo := _ps.body_create()
	_ps.body_set_mode(corpo, PhysicsServer3D.BODY_MODE_STATIC)
	_ps.body_set_collision_layer(corpo, 1)
	_ps.body_set_collision_mask(corpo, 0)
	for par in formas:
		_ps.body_add_shape(corpo, (par[1] as Shape3D).get_rid(), xf * (par[0] as Transform3D))
	_ps.body_set_space(corpo, espaco)
	_corpos.append(corpo)

func _analise(lista: Array) -> void:
	for arq in lista:
		var m: Mesh = load(DIR + "construcoes/" + arq)
		for s in m.get_surface_count():
			var faces := _faces_superficie(m, s)
			var desc := _descobertas(faces, Transform3D.IDENTITY, true)
			var ar_t := 0.0
			var ar_d := 0.0
			var cat := {"piso": 0.0, "parede_baixa": 0.0, "parede_alta": 0.0, "teto": 0.0, "miudo": 0}
			for i in range(0, faces.size() - 2, 3):
				ar_t += (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() * 0.5
			for i in range(0, desc.size() - 2, 3):
				var a := desc[i]; var b := desc[i + 1]; var c := desc[i + 2]
				var nn := (c - a).cross(b - a)
				var ar := nn.length() * 0.5
				ar_d += ar
				nn = nn.normalized()
				var g := (a + b + c) / 3.0
				var alt := g.y - _altura(g.x, g.z)
				if ar < 0.02:
					cat.miudo += 1
				elif nn.y > 0.6:
					cat.piso += ar
				elif nn.y < -0.6:
					cat.teto += ar
				elif alt < 2.2:
					cat.parede_baixa += ar
				else:
					cat.parede_alta += ar
			print("%s %s: faces %d -> %d | area %.0f -> %.0f m2 | %s" % [arq, m.surface_get_name(s), faces.size() / 3, desc.size() / 3, ar_t, ar_d, str(cat)])

# ------------------------------------------------------------------ vegetação
## Formas convexas das partes rígidas (alfa do vértice 0 = tronco/pedra; 1 = folhas).
## Árvores: uma forma por faixa de altura do corpo (o tronco curvo e as raízes ficam
## justos). Pedras: uma forma só (o bloco inteiro). Saída: maps/yamato/veg/col_<espécie>_<k>.res
const FAIXAS := [0.0, 0.7, 1.8, 2.6]
const Veg := preload("res://scripts/yamato/vegetacao_yamato.gd")
func _vegetacao() -> void:
	for e in Veg.ESPECIES:
		for k in 8:
			var velho := DIR + "veg/col_%s_%d.res" % [e, k]
			if FileAccess.file_exists(velho):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(velho))
		if Veg.colisao(e) == Vector3.ZERO:
			continue
		var m: Mesh = load(DIR + "veg/%s_perto.res" % e)
		var a := m.surface_get_arrays(0)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ix.is_empty():
			for i in vs.size():
				ix.append(i)
		var pedra: bool = e == "pedra" or e.begins_with("rocha")
		var faixas: Array = [[-9.0, FAIXAS[1]], [FAIXAS[1], FAIXAS[2]], [FAIXAS[2], FAIXAS[3]]]
		if e == "sakura_colossal":
			faixas = [[-9.0, 0.7], [0.7, 1.8], [1.8, 3.5], [3.5, 6.0]]
		if pedra:
			# pedras: faixas iguais do pé ao topo (blocos empilhados e coroas salientes)
			var ab := m.get_aabb()
			var nf := 6 if e == "rocha_colossal" else 3
			faixas = []
			for j in nf:
				var y0 := ab.position.y + ab.size.y * j / nf
				var y1 := ab.position.y + ab.size.y * (j + 1) / nf
				faixas.append([-9.0 if j == 0 else y0, 999.0 if j == nf - 1 else y1])
		var k := 0
		var txt := ""
		for fx in faixas:
			var pts := PackedVector3Array()
			for i in range(0, ix.size() - 2, 3):
				var tri := [vs[ix[i]], vs[ix[i + 1]], vs[ix[i + 2]]]
				var rigido := true
				for j in 3:
					if cs[ix[i + j]].a > 0.5:
						rigido = false
				if not rigido:
					continue
				pts.append_array(_recorte(tri, fx[0], fx[1]))
			if pts.size() < 4:
				continue
			var forma := ConvexPolygonShape3D.new()
			forma.points = pts
			var cheia := ConvexPolygonShape3D.new()
			# simplifica pelo casco (o Godot guarda só os vértices do casco)
			var malha := ArrayMesh.new()
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = pts
			malha.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arr)
			var casco := malha.create_convex_shape(true, false) as ConvexPolygonShape3D
			cheia = casco if casco and casco.points.size() >= 4 else forma
			ResourceSaver.save(cheia, DIR + "veg/col_%s_%d.res" % [e, k], ResourceSaver.FLAG_COMPRESS)
			var raio := 0.0
			for p in cheia.points:
				raio = maxf(raio, Vector2(p.x, p.z).length())
			txt += " [%.1f..%.1f] %d pts r=%.2f" % [fx[0], minf(fx[1], 99.0), cheia.points.size(), raio]
			k += 1
		print("veg %s:%s" % [e, txt])

## Parte do triângulo entre as alturas y0 e y1 (pontos do polígono recortado).
func _recorte(tri: Array, y0: float, y1: float) -> PackedVector3Array:
	var poli: Array = tri
	for plano in [[y0, 1.0], [y1, -1.0]]:
		var saida: Array = []
		for i in poli.size():
			var a: Vector3 = poli[i]
			var b: Vector3 = poli[(i + 1) % poli.size()]
			var da: float = (a.y - plano[0]) * plano[1]
			var db: float = (b.y - plano[0]) * plano[1]
			if da >= 0.0:
				saida.append(a)
			if (da >= 0.0) != (db >= 0.0):
				saida.append(a.lerp(b, da / (da - db)))
		poli = saida
		if poli.is_empty():
			break
	return PackedVector3Array(poli)
