extends SceneTree
## Máscara de exclusão da grama (1 bit por m², 3000 × 3000 m -> maps/yamato/grama_mascara.bin).
## Marca onde a grama NÃO pode nascer, a partir do mapa pronto (não muda nada nele):
##  - pisos das malhas de construção rentes ao chão: ruas e calçadas do bairro e de Kyoto,
##    praças, pátios, pisos de casas, plataformas, pontes (triângulos virados para cima,
##    até 1,2 m acima do relevo), menos a folhagem;
##  - pegadas das caixas de colisão que saem do chão (paredes, muros, móveis grandes);
##  - lotes das construções exploráveis.
## Rodar: godot --headless --path . -s res://tools/yamato/gerar_mascara_grama.gd
const L := preload("res://scripts/yamato/yamato_layout.gd")
const DIR := "res://maps/yamato/"
const LADO := 3000
var h: PackedFloat32Array
var n := L.GRID + 1
var bits := PackedByteArray()
var marcados := 0

func _initialize() -> void:
	var f := FileAccess.open(DIR + "alturas.bin", FileAccess.READ)
	f.get_32()
	h = f.get_buffer(n * n * 4).to_float32_array()
	f.close()
	bits.resize(LADO * LADO / 8)
	var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var tris := 0
	for nome in DirAccess.get_files_at(DIR + "construcoes"):
		if not nome.begins_with("n_") or not nome.ends_with(".res"):
			continue
		var m: ArrayMesh = load(DIR + "construcoes/" + nome)
		for s in m.get_surface_count():
			var sn: String = m.surface_get_name(s)
			if sn == "folhagem" or sn == "neon" or sn == "luz" or sn == "vidro":
				continue
			var arr := m.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			var cont: int = idx.size() if idx != null and idx.size() > 0 else v.size()
			for t in range(0, cont, 3):
				var a: Vector3 = v[idx[t]] if idx else v[t]
				var b: Vector3 = v[idx[t + 1]] if idx else v[t + 1]
				var c: Vector3 = v[idx[t + 2]] if idx else v[t + 2]
				var nr := (b - a).cross(c - a)
				if nr.length_squared() < 1e-6 or absf(nr.normalized().y) < 0.6:
					continue
				var cen := (a + b + c) / 3.0
				var chao := _altura(cen.x, cen.z)
				if cen.y > chao + 1.2 or cen.y < chao - 1.5:
					continue
				_tri(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z))
				tris += 1
	var caixas := 0
	for t in d.colisoes:
		var arr: PackedFloat32Array = d.colisoes[t]
		for i in range(0, arr.size(), 15):
			var bas := Basis(Vector3(arr[i], arr[i + 1], arr[i + 2]), Vector3(arr[i + 3], arr[i + 4], arr[i + 5]), Vector3(arr[i + 6], arr[i + 7], arr[i + 8]))
			var o := Vector3(arr[i + 9], arr[i + 10], arr[i + 11])
			var tam := Vector3(arr[i + 12], arr[i + 13], arr[i + 14]) * 0.5
			var ey := absf(bas.x.y * tam.x) + absf(bas.y.y * tam.y) + absf(bas.z.y * tam.z)
			var chao := _altura(o.x, o.z)
			if o.y + ey < chao - 0.05 or o.y - ey > chao + 1.5:
				continue   # enterrada ou suspensa (telhado, viga, placa)
			var q: Array[Vector2] = []
			for k in 4:
				var sx := -1.0 if k == 0 or k == 3 else 1.0
				var sz := -1.0 if k < 2 else 1.0
				var p := o + bas.x * tam.x * sx + bas.z * tam.z * sz
				q.append(Vector2(p.x, p.z))
			_tri(q[0], q[1], q[2])
			_tri(q[0], q[2], q[3])
			caixas += 1
	for r in d.locais:
		var lote: Rect2 = r.lote
		_tri(lote.position, lote.position + Vector2(lote.size.x, 0), lote.end)
		_tri(lote.position, lote.end, lote.position + Vector2(0, lote.size.y))
	var out := FileAccess.open(DIR + "grama_mascara.bin", FileAccess.WRITE)
	out.store_buffer(bits.compress(FileAccess.COMPRESSION_ZSTD))
	out.close()
	print("MASCARA_GRAMA tris=%d caixas=%d lotes=%d marcados=%d m² (%.1f%%)" % [tris, caixas, d.locais.size(), marcados, 100.0 * marcados / (LADO * LADO)])
	quit()

## Rasteriza um triângulo (coordenadas do mundo) com 0,3 m de folga (centro da célula).
func _tri(a: Vector2, b: Vector2, c: Vector2) -> void:
	var off := L.MAP_SIZE * 0.5
	var mn := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)))
	var mx := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)))
	var area := (b - a).cross(c - a)
	if absf(area) < 1e-5:
		return
	for j in range(maxi(floori(mn.y + off - 0.5), 0), mini(floori(mx.y + off + 0.5), LADO - 1) + 1):
		for i in range(maxi(floori(mn.x + off - 0.5), 0), mini(floori(mx.x + off + 0.5), LADO - 1) + 1):
			var p := Vector2(i + 0.5 - off, j + 0.5 - off)
			if _dentro(p, a, b, c, area) or _perto(p, a, b, c):
				var k := j * LADO + i
				if bits[k >> 3] & (1 << (k & 7)) == 0:
					bits[k >> 3] |= 1 << (k & 7)
					marcados += 1

func _dentro(p: Vector2, a: Vector2, b: Vector2, c: Vector2, area: float) -> bool:
	var s := signf(area)
	return (b - a).cross(p - a) * s >= 0.0 and (c - b).cross(p - b) * s >= 0.0 and (a - c).cross(p - c) * s >= 0.0

## Célula de 1 m encostada numa borda (até 0,45 m): borda de calçada fica limpa.
func _perto(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	for seg in [[a, b], [b, c], [c, a]]:
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])
		if q.distance_squared_to(p) < 0.2:
			return true
	return false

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
