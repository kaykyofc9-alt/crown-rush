extends RefCounted
## Malhas do Yamatō a partir do relevo:
##  - terreno/c_X_Z.res : bloco de 250 m (superfície 0 = terreno, 1 = estradas)
##  - terreno/b_X_Z.res : bloco distante de 1 km (HLOD, estradas pintadas na cor do vértice)
##  - lago.res, rio.res : superfície do lago e do rio
##  - alturas_tex.res   : textura de alturas (sombra de profundidade da água)
const L := preload("res://scripts/yamato/yamato_layout.gd")
const FLAGS := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES

var r  # gerar_relevo.gd
var n := 0
var dir := ""
const ME := preload("res://tools/yamato/malha_estradas.gd")
var _pistas := {}         # Vector2i (setor de 250 m) -> ME.Setor: pista + acostamento
var _pistas_longe := {}   # idem, versão simples para os blocos distantes

func gerar(relevo, p_dir: String) -> void:
	r = relevo
	n = r.n
	dir = p_dir
	# superfície única (visual = física): ver malha_estradas.gd. O perfil (pts.y) sai de
	# conformar_estradas.gd, que também acomoda o relevo e as emendas.
	var me = ME.new()
	me.preparar(r.road_profiles, altura)
	_pistas = me.gerar()
	_pistas_longe = me.gerar(true, 0.45)   # levantada: o relevo de longe é grosso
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
	if _pistas.has(Vector2i(cx, cz)):
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _pistas[Vector2i(cx, cz)].arrays())
		mesh.surface_set_name(1, "estrada")
	ResourceSaver.save(mesh, dir + "terreno/c_%02d_%02d.res" % [cx, cz], ResourceSaver.FLAG_COMPRESS)
	return true

func _bloco_longe(bx: int, bz: int) -> void:
	var cells := L.CHUNK_CELLS * 4
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _grade(bx * cells, bz * cells, cells, 4, false), [], {}, FLAGS)
	mesh.surface_set_name(0, "terreno")
	var pista := ME.Setor.new()
	for j in 4:
		for i in 4:
			var o = _pistas_longe.get(Vector2i(bx * 4 + i, bz * 4 + j))
			if o == null:
				continue
			var base := pista.v.size()
			pista.v.append_array(o.v)
			pista.n.append_array(o.n)
			pista.uv.append_array(o.uv)
			pista.c.append_array(o.c)
			for k in o.idx:
				pista.idx.append(base + k)
	if not pista.v.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pista.arrays())
		mesh.surface_set_name(1, "estrada")
	ResourceSaver.save(mesh, dir + "terreno/b_%d_%d.res" % [bx, bz], ResourceSaver.FLAG_COMPRESS)

## Altura do relevo na mesma diagonal dos triângulos da malha e do HeightMapShape.
func altura(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00: float = r.h[j * n + i]
	var h10: float = r.h[j * n + i + 1]
	var h01: float = r.h[(j + 1) * n + i]
	var h11: float = r.h[(j + 1) * n + i + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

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
	st.index()
	ResourceSaver.save(st.commit(), dir + "lago.res", ResourceSaver.FLAG_COMPRESS)
	# Rio: tira acompanhando a linha do rio, no nível da água de cada trecho. UV2 = sentido
	# da correnteza (o shader faz o desenho correr rio abaixo).
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eixo: Array = L.eixo_rio()
	var line: PackedVector2Array = eixo[0]
	var niveis: PackedFloat32Array = eixo[1]
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		# normal média em cada ponto: trechos vizinhos compartilham as bordas (sem frestas)
		var ta := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var tb := (line[mini(i + 2, line.size() - 1)] - line[i]).normalized()
		var da := ta.orthogonal() * L.RIO_MEIA
		var db := tb.orthogonal() * L.RIO_MEIA
		var q := [Vector3(a.x - da.x, niveis[i], a.y - da.y), Vector3(a.x + da.x, niveis[i], a.y + da.y),
			Vector3(b.x - db.x, niveis[i + 1], b.y - db.y), Vector3(b.x + db.x, niveis[i + 1], b.y + db.y)]
		for k in [0, 2, 1, 1, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv2(ta if k < 2 else tb)
			st.add_vertex(q[k])
	st.index()
	ResourceSaver.save(st.commit(), dir + "rio.res", ResourceSaver.FLAG_COMPRESS)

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
