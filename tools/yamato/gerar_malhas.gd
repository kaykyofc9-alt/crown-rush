extends RefCounted
## Malhas do Yamatō a partir do relevo:
##  - terreno/c_X_Z.res : bloco de 250 m (superfície 0 = terreno, 1 = estradas)
##  - terreno/b_X_Z.res : bloco distante de 1 km (HLOD, estradas pintadas na cor do vértice)
##  - agua.res          : lago + rio
##  - alturas_tex.res   : textura de alturas (sombra de profundidade da água)
const L := preload("res://scripts/yamato/yamato_layout.gd")
const FLAGS := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES

var r  # gerar_relevo.gd
var n := 0
var dir := ""
var road_segments_by_chunk := {}  # Vector2i -> Array de quads [a_l, a_r, b_l, b_r, ua, ub, kind]

func gerar(relevo, p_dir: String) -> void:
	r = relevo
	n = r.n
	dir = p_dir
	_estradas_por_bloco()
	# blocos de uma geração anterior (mapa de outro tamanho) não podem sobrar: o jogo
	# carrega qualquer c_X_Z.res que existir
	var pasta := DirAccess.open(dir + "terreno")
	if pasta:
		for f in pasta.get_files():
			if f.ends_with(".res") and (f.begins_with("c_") or f.begins_with("b_")):
				pasta.remove(f)
	var feitos := 0
	for cz in L.CHUNKS:
		for cx in L.CHUNKS:
			if _bloco_perto(cx, cz):
				feitos += 1
	print("    blocos de terreno: %d" % feitos)
	for bz in L.CHUNKS / 4:
		for bx in L.CHUNKS / 4:
			_bloco_longe(bx, bz)
	_agua()
	_textura_alturas()
	_ruido()

func _normal(ix: int, iz: int) -> Vector3:
	var x0 := maxi(ix - 1, 0)
	var x1 := mini(ix + 1, n - 1)
	var z0 := maxi(iz - 1, 0)
	var z1 := mini(iz + 1, n - 1)
	return Vector3((r.h[iz * n + x0] - r.h[iz * n + x1]) / ((x1 - x0) * L.CELL), 1.0,
		(r.h[z0 * n + ix] - r.h[z1 * n + ix]) / ((z1 - z0) * L.CELL)).normalized()

func _splat(ix: int, iz: int, with_roads: bool) -> Color:
	var k := (iz * n + ix) * 4
	var c := Color(r.splat[k] / 255.0, r.splat[k + 1] / 255.0, r.splat[k + 2] / 255.0, r.splat[k + 3] / 255.0)
	if with_roads and r.road_mask[iz * n + ix] > 200:
		# HLOD: estrada de asfalto pintada como "rocha" escura + terra = cinza
		c = Color(0, 0.85, 0, 0.35)
	return c

## Grade de vértices de [i0..i1]×[j0..j1] com passo "step", com saia nas bordas.
func _grade(i0: int, j0: int, cells: int, step: int, with_roads: bool) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var m := cells / step + 1
	for j in m:
		for i in m:
			var ix := mini(i0 + i * step, n - 1)
			var iz := mini(j0 + j * step, n - 1)
			verts.append(Vector3(r.world_of(ix), r.h[iz * n + ix], r.world_of(iz)))
			norms.append(_normal(ix, iz))
			cols.append(_splat(ix, iz, with_roads))
	for j in m - 1:
		for i in m - 1:
			var a := j * m + i
			idx.append_array([a, a + 1, a + m, a + 1, a + m + 1, a + m])
	# Saia: tira vertical descendo 6 m na borda (esconde frestas entre níveis de detalhe).
	var border: Array[int] = []
	for i in m:
		border.append(i)
	for j in range(1, m):
		border.append(j * m + m - 1)
	for i in range(m - 2, -1, -1):
		border.append((m - 1) * m + i)
	for j in range(m - 2, 0, -1):
		border.append(j * m)
	var base := verts.size()
	for b in border:
		verts.append(verts[b] - Vector3(0, 6.0, 0))
		norms.append(norms[b])
		cols.append(cols[b])
	for k in border.size():
		var a: int = border[k]
		var b: int = border[(k + 1) % border.size()]
		var a2 := base + k
		var b2 := base + (k + 1) % border.size()
		idx.append_array([a, a2, b, b, a2, b2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

func _bloco_perto(cx: int, cz: int) -> bool:
	var i0 := cx * L.CHUNK_CELLS
	var j0 := cz * L.CHUNK_CELLS
	var maxh := -1e9
	for j in range(j0, j0 + L.CHUNK_CELLS + 1, 4):
		for i in range(i0, i0 + L.CHUNK_CELLS + 1, 4):
			maxh = maxf(maxh, r.h[mini(j, n - 1) * n + mini(i, n - 1)])
	if maxh < -6.0:
		return false  # só oceano fundo: o plano do mar cobre
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _grade(i0, j0, L.CHUNK_CELLS, 1, false), [], {}, FLAGS)
	mesh.surface_set_name(0, "terreno")
	var roads = road_segments_by_chunk.get(Vector2i(cx, cz), [])
	if not roads.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _malha_estradas(roads))
		mesh.surface_set_name(1, "estrada")
	ResourceSaver.save(mesh, dir + "terreno/c_%02d_%02d.res" % [cx, cz], ResourceSaver.FLAG_COMPRESS)
	return true

func _bloco_longe(bx: int, bz: int) -> void:
	var cells := L.CHUNK_CELLS * 4
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _grade(bx * cells, bz * cells, cells, 4, false), [], {}, FLAGS)
	mesh.surface_set_name(0, "terreno")
	# estradas do bloco distante: os mesmos trechos, levantados 0,5 m (o relevo de longe é grosso)
	var quads := []
	for j in 4:
		for i in 4:
			for q in road_segments_by_chunk.get(Vector2i(bx * 4 + i, bz * 4 + j), []):
				var up := Vector3(0, 0.45, 0)
				quads.append([q[0] + up, q[1] + up, q[2] + up, q[3] + up, q[4], q[5], q[6]])
	if not quads.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _malha_estradas(quads))
		mesh.surface_set_name(1, "estrada")
	ResourceSaver.save(mesh, dir + "terreno/b_%d_%d.res" % [bx, bz], ResourceSaver.FLAG_COMPRESS)

# ---------------------------------------------------------------- estradas
## Grade de trechos (balde de 32 m) para saber se um ponto está dentro de outra pista.
var _grade_pistas := {}

func _montar_grade_pistas() -> void:
	_grade_pistas.clear()
	for ri in r.road_profiles.size():
		var road: Dictionary = r.road_profiles[ri]
		var pts: PackedVector3Array = road.pts
		var larg: PackedFloat32Array = road.get("larguras", PackedFloat32Array())
		for i in pts.size() - 1:
			if pts[i].y < -20.0 or pts[i + 1].y < -20.0:
				continue
			var half: float = (maxf(larg[i], larg[i + 1]) if larg.size() == pts.size() else float(road.width)) * 0.5
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var item := [ri, a, b, half, float(road.get("nivel", 0.0))]
			var mn := (a.min(b) - Vector2.ONE * half) / 32.0
			var mx := (a.max(b) + Vector2.ONE * half) / 32.0
			for gz in range(floori(mn.y), floori(mx.y) + 1):
				for gx in range(floori(mn.x), floori(mx.x) + 1):
					var k := Vector2i(gx, gz)
					if not _grade_pistas.has(k):
						_grade_pistas[k] = []
					_grade_pistas[k].append(item)

## Quanto o ponto entra numa pista de prioridade maior (nivel maior, ou igual e índice
## menor): > 0 = dentro dela, em metros a partir da borda. -1 = fora de todas.
func _dentro_de_outra(p: Vector3, ri: int, nivel: float) -> float:
	var q := Vector2(p.x, p.z)
	var melhor := -1.0
	for item in _grade_pistas.get(Vector2i(floori(q.x / 32.0), floori(q.y / 32.0)), []):
		if item[0] == ri:
			continue
		if item[4] < nivel or (is_equal_approx(item[4], nivel) and item[0] > ri):
			continue
		var c := Geometry2D.get_closest_point_to_segment(q, item[1], item[2])
		var dentro: float = item[3] - q.distance_to(c)
		melhor = maxf(melhor, dentro)
	return melhor

func _estradas_por_bloco() -> void:
	_montar_grade_pistas()
	for ri in r.road_profiles.size():
		var road: Dictionary = r.road_profiles[ri]
		var pts: PackedVector3Array = road.pts
		var half: float = road.width * 0.5
		# largura por ponto (opcional): transição suave entre estradas emendadas
		var larg: PackedFloat32Array = road.get("larguras", PackedFloat32Array())
		var dist := 0.0
		var asphalt: bool = road.kind == "asfalto"
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var seg := Vector2(b.x - a.x, b.z - a.z).length()
			if seg < 0.01:
				continue
			var dir_a := _dir(pts, i)
			var dir_b := _dir(pts, i + 1)
			var ha := larg[i] * 0.5 if larg.size() == pts.size() else half
			var hb := larg[i + 1] * 0.5 if larg.size() == pts.size() else half
			var side_a := Vector3(-dir_a.y, 0, dir_a.x) * ha
			var side_b := Vector3(-dir_b.y, 0, dir_b.x) * hb
			# prioridade de desenho onde duas estradas se encostam (a principal por cima)
			var up := Vector3(0, float(road.get("nivel", 0.0)), 0)
			var al := _on_ground(a - side_a) + up
			var ar := _on_ground(a + side_a) + up
			var bl := _on_ground(b - side_b) + up
			var br := _on_ground(b + side_b) + up
			# dentro de uma pista principal (junção/cruzamento): esta passa por baixo dela,
			# para as faixas brancas e o eixo não aparecerem por cima da outra
			var nv := float(road.get("nivel", 0.0))
			var fundo := 0
			var cantos := [al, ar, bl, br]
			for ci in 4:
				var d := _dentro_de_outra(cantos[ci], ri, nv)
				if d > 0.05:
					cantos[ci] -= Vector3(0, minf(0.15, d * 0.3), 0)
				if d > 0.6:
					fundo += 1
			if fundo == 4:
				dist += seg
				continue
			al = cantos[0]
			ar = cantos[1]
			bl = cantos[2]
			br = cantos[3]
			if _sob_ponte(a, b):
				dist += seg
				continue  # ponte cobre esse trecho
			var mid := (a + b) * 0.5
			var key := Vector2i(clampi(int((mid.x + L.MAP_SIZE * 0.5) / L.CHUNK_SIZE), 0, L.CHUNKS - 1),
				clampi(int((mid.z + L.MAP_SIZE * 0.5) / L.CHUNK_SIZE), 0, L.CHUNKS - 1))
			if not road_segments_by_chunk.has(key):
				road_segments_by_chunk[key] = []
			road_segments_by_chunk[key].append([al, ar, bl, br, dist, dist + seg, asphalt])
			dist += seg

func _dir(pts: PackedVector3Array, i: int) -> Vector2:
	var a := pts[maxi(i - 1, 0)]
	var b := pts[mini(i + 1, pts.size() - 1)]
	return Vector2(b.x - a.x, b.z - a.z).normalized()

## Altura do vértice da estrada: o relevo interpolado no ponto + 10 cm. O relevo debaixo
## da pista é acomodado a ela (tools/yamato/refazer_ruas.gd: faixa plana além da borda),
## então não fura a pista; antes usava o canto mais alto da célula e, em subida forte, a
## borda ficava até 1 m no ar.
func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(r.sample(p.x, p.z), p.y - 0.3) + 0.1, p.z)

## Trecho que o tabuleiro de uma ponte cobre: pontos marcados debaixo do tabuleiro
## (refazer_pontes põe 50 m abaixo), meio do trecho dentro do retângulo da ponte, ou
## trecho inteiro na água. O trecho que chega à cabeceira é desenhado (antes ficava
## uma faixa de grama entre o asfalto e o tabuleiro).
func _sob_ponte(a: Vector3, b: Vector3) -> bool:
	if a.y < -20.0 or b.y < -20.0:
		return true
	var m := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
	for p in r.get("bridges") if r.get("bridges") != null else []:
		var pa := Vector2(p.a.x, p.a.z)
		var pb := Vector2(p.b.x, p.b.z)
		var d := pb - pa
		var comp := d.length()
		if comp < 0.1:
			continue
		var u := d / comp
		var s := (m - pa).dot(u)
		if s > 0.5 and s < comp - 0.5 and absf((m - pa).dot(u.orthogonal())) < float(p.width) * 0.5 + 1.0:
			return true
	return _over_water(a) and _over_water(b)

func _over_water(p: Vector3) -> bool:
	var ix := clampi(int((p.x + L.MAP_SIZE * 0.5) / L.CELL + 0.5), 0, n - 1)
	var iz := clampi(int((p.z + L.MAP_SIZE * 0.5) / L.CELL + 0.5), 0, n - 1)
	return r.river_level[iz * n + ix] > -100.0 and r.h[iz * n + ix] < r.river_level[iz * n + ix] + 0.2

func _malha_estradas(quads: Array) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in quads:
		var kind := 1.0 if q[6] else 0.0
		var pts := [q[0], q[1], q[2], q[3]]
		var uvs := [Vector2(-1, q[4]), Vector2(1, q[4]), Vector2(-1, q[5]), Vector2(1, q[5])]
		for k in [0, 2, 1, 1, 2, 3]:
			st.set_color(Color(kind, 0, 0))
			st.set_uv(uvs[k])
			st.set_normal(Vector3.UP)
			st.add_vertex(pts[k])
	st.index()
	return st.commit_to_arrays()

# ---------------------------------------------------------------- água
func _agua() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Lago: grade sobre o retângulo da elipse, só células com algum canto dentro.
	var c := L.px(L.LAKE_PX)
	var step := 8.0
	var rx := L.LAKE_RX * 1.15
	var rz := L.LAKE_RZ * 1.2
	var x := c.x - rx
	while x < c.x + rx:
		var z := c.y - rz
		while z < c.y + rz:
			var inside := false
			for o in [Vector2(0, 0), Vector2(step, 0), Vector2(0, step), Vector2(step, step)]:
				if r.lake_q(Vector2(x, z) + o) < 1.08:
					inside = true
			if inside:
				var y := L.LAKE_LEVEL
				var q := [Vector3(x, y, z), Vector3(x + step, y, z), Vector3(x, y, z + step), Vector3(x + step, y, z + step)]
				for k in [0, 1, 2, 1, 3, 2]:
					st.set_normal(Vector3.UP)
					st.add_vertex(q[k])
			z += step
		x += step
	# Rio: tira acompanhando a linha do rio, no nível da água de cada trecho.
	var line := PackedVector2Array()
	for p in L.RIVER_PX:
		line.append(L.px(p))
	line = r._chaikin(line, 3)
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	var acc := 0.0
	var half := L.RIVER_WIDTH * 0.5 + 3.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		# normal média em cada ponto: trechos vizinhos compartilham as bordas (sem frestas)
		var da := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized().orthogonal() * half
		var db := (line[mini(i + 2, line.size() - 1)] - line[i]).normalized().orthogonal() * half
		var ya := lerpf(L.RIVER_TOP_LEVEL, L.LAKE_LEVEL, acc / total) - 0.25
		acc += a.distance_to(b)
		var yb := lerpf(L.RIVER_TOP_LEVEL, L.LAKE_LEVEL, acc / total) - 0.25
		var q := [Vector3(a.x - da.x, ya, a.y - da.y), Vector3(a.x + da.x, ya, a.y + da.y),
			Vector3(b.x - db.x, yb, b.y - db.y), Vector3(b.x + db.x, yb, b.y + db.y)]
		for k in [0, 2, 1, 1, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q[k])
	st.index()
	ResourceSaver.save(st.commit(), dir + "agua.res", ResourceSaver.FLAG_COMPRESS)

func _textura_alturas() -> void:
	var size := 512
	var img := Image.create(size, size, false, Image.FORMAT_RH)
	for j in size:
		for i in size:
			var ix := int(i * (n - 1) / float(size - 1))
			var iz := int(j * (n - 1) / float(size - 1))
			img.set_pixel(i, j, Color(r.h[iz * n + ix], 0, 0))
	var tex := ImageTexture.create_from_image(img)
	ResourceSaver.save(tex, dir + "alturas_tex.res", ResourceSaver.FLAG_COMPRESS)

## Ruído RGBA repetível (256 px): 4 frequências, uma por canal. Usado em terreno/estrada/água.
func _ruido() -> void:
	var size := 256
	var chans: Array[Image] = []
	for k in 4:
		var fn := FastNoiseLite.new()
		fn.seed = 11 + k * 7
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = [0.012, 0.025, 0.05, 0.1][k]
		fn.fractal_octaves = 3
		chans.append(fn.get_seamless_image(size, size, false, false, 0.2))
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, Color(chans[0].get_pixel(x, y).r, chans[1].get_pixel(x, y).r,
				chans[2].get_pixel(x, y).r, chans[3].get_pixel(x, y).r))
	img.generate_mipmaps()
	img.save_png(dir + "ruido.png")
