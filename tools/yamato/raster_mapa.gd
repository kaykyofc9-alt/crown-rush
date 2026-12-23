extends RefCounted
## Rasterização do mapa em grade de 1 m, usada pela auditoria e pela correção das ruas:
##  e_min/e_max  piso das estradas do relevo (terreno/c_*.res, superfície "estrada")
##  c_min/c_max  piso de rua das construções (asfalto, terra, calçada pela cor; n_*.res)
##  m_min/m_max  paredes da colisão das construções (colisao/s_*.res, faces quase verticais)
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const N := 3000
const OFF := 1500.0

var n := L.GRID + 1
var h := PackedFloat32Array()
var rio := PackedFloat32Array()
var pontes: Array = []
var e_min := PackedFloat32Array()
var e_max := PackedFloat32Array()
var c_min := PackedFloat32Array()
var c_max := PackedFloat32Array()
var c_tipo := PackedByteArray()       # 1 asfalto 2 terra 4 calçada
var m_min := PackedFloat32Array()
var m_max := PackedFloat32Array()

func carregar(estradas := true, construcoes := true) -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	rio = FileAccess.get_file_as_bytes(DIR + "rio_nivel.bin").to_float32_array()
	pontes = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var().pontes
	for arr in [e_min, c_min, m_min]:
		arr.resize(N * N)
		arr.fill(INF)
	for arr in [e_max, c_max, m_max]:
		arr.resize(N * N)
		arr.fill(-INF)
	c_tipo.resize(N * N)
	c_tipo.fill(0)
	if estradas:
		for nome in DirAccess.get_files_at(DIR + "terreno"):
			if nome.begins_with("c_") and nome.ends_with(".res"):
				var m: ArrayMesh = load(DIR + "terreno/" + nome)
				for s in m.get_surface_count():
					if m.surface_get_name(s) == "estrada":
						_malha(m.surface_get_arrays(s), true)
	if construcoes:
		var dados: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
		for t in dados.tiles:
			var nome := "construcoes/n_%02d_%02d.res" % [t.x, t.y]
			if FileAccess.file_exists(DIR + nome):
				var m: Mesh = load(DIR + nome)
				for s in m.get_surface_count():
					_malha(m.surface_get_arrays(s), false)
			var col := "colisao/s_%02d_%02d.res" % [t.x, t.y]
			if FileAccess.file_exists(DIR + col):
				var forma = load(DIR + col)
				if forma is ConcavePolygonShape3D:
					_paredes((forma as ConcavePolygonShape3D).get_faces())

func celula(x: float, z: float) -> int:
	return clampi(int(z + OFF), 0, N - 1) * N + clampi(int(x + OFF), 0, N - 1)

## Há parede/muro a menos de r metros do ponto (na faixa de altura [y0, y1])?
func parede_perto(x: float, z: float, r: float, y0 := -INF, y1 := INF) -> bool:
	var ri := int(ceil(r))
	var cx := int(x + OFF)
	var cz := int(z + OFF)
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if dx * dx + dz * dz > (r + 0.5) * (r + 0.5):
				continue
			var qx := cx + dx
			var qz := cz + dz
			if qx < 0 or qz < 0 or qx >= N or qz >= N:
				continue
			var i := qz * N + qx
			if m_max[i] > y0 and m_min[i] < y1:
				return true
	return false

## Quantas células de parede há a menos de r metros (postes e estacas dão 1–2).
func contar_paredes(x: float, z: float, r: float, y0 := -INF, y1 := INF) -> int:
	var ri := int(ceil(r))
	var cx := int(x + OFF)
	var cz := int(z + OFF)
	var total := 0
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if dx * dx + dz * dz > (r + 0.5) * (r + 0.5):
				continue
			var qx := cx + dx
			var qz := cz + dz
			if qx < 0 or qz < 0 or qx >= N or qz >= N:
				continue
			var i := qz * N + qx
			if m_max[i] > y0 and m_min[i] < y1:
				total += 1
	return total

## Piso de rua de cidade/praça no ponto: altura do topo ou -INF.
func pavimento(x: float, z: float) -> float:
	var i := celula(x, z)
	return c_max[i] if c_tipo[i] & 5 else -INF

# ------------------------------------------------------------ relevo
func altura(x: float, z: float) -> float:
	var fx := clampf((x + OFF) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + OFF) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(h[iz * n + ix], h[iz * n + ix + 1], tx), lerpf(h[(iz + 1) * n + ix], h[(iz + 1) * n + ix + 1], tx), tz)

func agua(x: float, z: float) -> bool:
	var ix := clampi(roundi((x + OFF) / L.CELL), 0, n - 1)
	var iz := clampi(roundi((z + OFF) / L.CELL), 0, n - 1)
	if rio[iz * n + ix] > -100.0 and h[iz * n + ix] < rio[iz * n + ix] + 1.5:
		return true
	if h[iz * n + ix] < L.LAKE_LEVEL + 1.0:
		return true
	for pt in pontes:
		var a := Vector2(pt.a.x, pt.a.z)
		var b := Vector2(pt.b.x, pt.b.z)
		var d := (b - a).normalized()
		var p := Vector2(x, z)
		var s := (p - a).dot(d)
		if absf((p - a).dot(d.orthogonal())) < float(pt.width) and s > -30.0 and s < a.distance_to(b) + 30.0:
			return true
	return false

## Classe do piso pela cor do vértice (sRGB): 1 asfalto, 2 terra, 4 calçada; 0 = outro.
func classe(c: Color) -> int:
	var s := c.linear_to_srgb()
	var mx := maxf(s.r, maxf(s.g, s.b))
	var mn := minf(s.r, minf(s.g, s.b))
	var sat := 0.0 if mx < 0.001 else (mx - mn) / mx
	if sat < 0.16 and mx < 0.42 and mx > 0.12:
		return 1
	if s.r > s.g and s.g > s.b and sat > 0.2 and sat < 0.6 and mx > 0.35 and mx < 0.8 and s.r - s.b > 0.12:
		return 2
	if sat < 0.1 and mx > 0.5 and mx < 0.92:
		return 4   # calçada e pátio de concreto (as placas alternam dois tons)
	return 0

# ------------------------------------------------------------ rasterização
func _malha(arr: Array, estrada: bool) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cores = arr[Mesh.ARRAY_COLOR]
	var normais = arr[Mesh.ARRAY_NORMAL]
	var idx = arr[Mesh.ARRAY_INDEX]
	var tem_cor: bool = cores is PackedColorArray and (cores as PackedColorArray).size() == v.size()
	var tem_normal: bool = normais is PackedVector3Array and (normais as PackedVector3Array).size() == v.size()
	var usa_idx: bool = idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0
	var ni: int = (idx as PackedInt32Array).size() if usa_idx else v.size()
	if not estrada and not tem_cor:
		return
	var k := 0
	while k + 2 < ni:
		var i0: int = idx[k] if usa_idx else k
		var i1: int = idx[k + 1] if usa_idx else k + 1
		var i2: int = idx[k + 2] if usa_idx else k + 2
		k += 3
		var a := v[i0]
		var b := v[i1]
		var c := v[i2]
		var nn := (b - a).cross(c - a)
		var area := nn.length()
		if area < 1e-4 or absf(nn.y) / area < 0.94:
			continue
		if tem_normal and (normais[i0] as Vector3).y < 0.5:
			continue
		var cl := 0
		if not estrada:
			cl = classe(cores[i0] as Color)
			if cl == 0:
				continue
		_tri(a, b, c, estrada, cl)

func _tri(a: Vector3, b: Vector3, c: Vector3, estrada: bool, cl: int) -> void:
	var x0 := clampi(int(floor(minf(a.x, minf(b.x, c.x)) + OFF)), 0, N - 1)
	var x1 := clampi(int(ceil(maxf(a.x, maxf(b.x, c.x)) + OFF)), 0, N - 1)
	var z0 := clampi(int(floor(minf(a.z, minf(b.z, c.z)) + OFF)), 0, N - 1)
	var z1 := clampi(int(ceil(maxf(a.z, maxf(b.z, c.z)) + OFF)), 0, N - 1)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var c2 := Vector2(c.x, c.z)
	var den := (b2.y - c2.y) * (a2.x - c2.x) + (c2.x - b2.x) * (a2.y - c2.y)
	if absf(den) < 1e-6:
		return
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var p := Vector2(ix + 0.5 - OFF, iz + 0.5 - OFF)
			var w0 := ((b2.y - c2.y) * (p.x - c2.x) + (c2.x - b2.x) * (p.y - c2.y)) / den
			var w1 := ((c2.y - a2.y) * (p.x - c2.x) + (a2.x - c2.x) * (p.y - c2.y)) / den
			var w2 := 1.0 - w0 - w1
			if w0 < -0.001 or w1 < -0.001 or w2 < -0.001:
				continue
			var y := a.y * w0 + b.y * w1 + c.y * w2
			var i := iz * N + ix
			if estrada:
				e_min[i] = minf(e_min[i], y)
				e_max[i] = maxf(e_max[i], y)
			else:
				c_min[i] = minf(c_min[i], y)
				c_max[i] = maxf(c_max[i], y)
				c_tipo[i] |= cl

## Faces quase verticais da colisão: marca cada célula que a parede corta com sua faixa de altura.
func _paredes(faces: PackedVector3Array) -> void:
	for k in range(0, faces.size() - 2, 3):
		var a := faces[k]
		var b := faces[k + 1]
		var c := faces[k + 2]
		var nn := (b - a).cross(c - a)
		var area := nn.length()
		if area < 0.05 or absf(nn.y) / area > 0.3:
			continue
		var y0 := minf(a.y, minf(b.y, c.y))
		var y1 := maxf(a.y, maxf(b.y, c.y))
		if y1 - y0 < 0.1:   # inclui as travessas de cerca
			continue
		# amostra as arestas a cada 0,5 m (parede fina: basta a projeção das arestas)
		for par in [[a, b], [b, c], [c, a]]:
			var p: Vector3 = par[0]
			var q: Vector3 = par[1]
			var comp := Vector2(q.x - p.x, q.z - p.z).length()
			var passos := maxi(int(comp / 0.5), 1)
			for s in passos + 1:
				var t := float(s) / passos
				var x := clampi(int(lerpf(p.x, q.x, t) + OFF), 0, N - 1)
				var z := clampi(int(lerpf(p.z, q.z, t) + OFF), 0, N - 1)
				var i := z * N + x
				m_min[i] = minf(m_min[i], y0)
				m_max[i] = maxf(m_max[i], y1)

