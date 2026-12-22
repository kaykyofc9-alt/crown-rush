extends RefCounted
## Gera o relevo do Yamatō: alturas (1025×1025), pesos de material por vértice,
## distâncias de estrada e de água. Usado por tools/yamato/gerar_yamato.gd.
const L := preload("res://scripts/yamato/yamato_layout.gd")

var n := L.GRID + 1
var h := PackedFloat32Array()        # alturas
var splat := PackedByteArray()       # 4 bytes por vértice: areia, rocha, neve, terra
var road_mask := PackedByteArray()   # 0..255: 255 = centro de estrada de asfalto
var coast := PackedFloat32Array()    # distância à costa (m, + = terra), grade grossa
var coast_n := 257
var river_level := PackedFloat32Array()  # nível da água do rio (−1000 = sem rio)
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var road_profiles: Array = []        # [{pts: PackedVector3Array, width, kind}]
var bridges: Array = []              # [{a: Vector3, b: Vector3, width}]

func _init() -> void:
	noise.seed = 1702
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / 650.0
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	detail.seed = 77
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail.frequency = 1.0 / 90.0
	detail.fractal_octaves = 3

static func world_of(i: int) -> float:
	return -L.MAP_SIZE * 0.5 + i * L.CELL

func idx(ix: int, iz: int) -> int:
	return iz * n + ix

func gerar() -> void:
	var t0 := Time.get_ticks_msec()
	_coast_sdf()
	print("  costa: %d ms" % (Time.get_ticks_msec() - t0))
	_base()
	print("  base: %d ms" % (Time.get_ticks_msec() - t0))
	_biomas()
	_pois()
	_bairro()
	_roads()
	_river()
	_lake()
	_lagos_gelo()
	_smooth(1)
	_splat()
	print("  relevo pronto: %d ms" % (Time.get_ticks_msec() - t0))

# ---------------------------------------------------------------- costa (SDF grossa)
func _coast_sdf() -> void:
	var poly := L.coast_points_m()
	coast.resize(coast_n * coast_n)
	var step := L.MAP_SIZE / (coast_n - 1)
	for iz in coast_n:
		for ix in coast_n:
			var p := Vector2(-L.MAP_SIZE * 0.5 + ix * step, -L.MAP_SIZE * 0.5 + iz * step)
			var d := 1e9
			for i in poly.size():
				var a: Vector2 = poly[i]
				var b: Vector2 = poly[(i + 1) % poly.size()]
				var q := Geometry2D.get_closest_point_to_segment(p, a, b)
				d = minf(d, p.distance_to(q))
			# pequeno deslocamento: o teste falha quando o ponto cai na mesma linha de um vértice
			if not Geometry2D.is_point_in_polygon(p + Vector2(0.0137, 0.0191), poly):
				d = -d
			for isl in L.ISLETS:
				var c := L.px(isl[0])
				var r: float = isl[1] * L.MPP
				d = maxf(d, r - p.distance_to(c))
			coast[iz * coast_n + ix] = d

func coast_at(x: float, z: float) -> float:
	var step := L.MAP_SIZE / (coast_n - 1)
	var fx := clampf((x + L.MAP_SIZE * 0.5) / step, 0.0, coast_n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / step, 0.0, coast_n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var a := lerpf(coast[iz * coast_n + ix], coast[iz * coast_n + ix + 1], tx)
	var b := lerpf(coast[(iz + 1) * coast_n + ix], coast[(iz + 1) * coast_n + ix + 1], tx)
	return lerpf(a, b, tz)

# ---------------------------------------------------------------- relevo base
func _base() -> void:
	h.resize(n * n)
	var fuji := L.px(L.FUJI_PX)
	var shrine := L.px(L.ISLETS[0][0])
	for iz in n:
		var z := world_of(iz)
		for ix in n:
			var x := world_of(ix)
			# Costa com recortes: ruído soma até ±30 m na distância.
			var d := coast_at(x, z) + detail.get_noise_2d(x * 0.6, z * 0.6) * 30.0
			var hh: float
			if d < 0.0:
				hh = -1.5 - smoothstep(0.0, 160.0, -d) * 24.0
			else:
				# Falésias onde o ruído "cliff" é alto (norte/oeste); praias no resto.
				var cliff := smoothstep(0.15, 0.45, noise.get_noise_2d(x * 0.7 + 900.0, z * 0.7))
				var beach := smoothstep(0.0, 70.0, d) * 4.5 + smoothstep(50.0, 420.0, d) * 9.0
				var cliff_h := smoothstep(0.0, 22.0, d) * 16.0 + smoothstep(40.0, 400.0, d) * 6.0
				hh = lerpf(beach, cliff_h, cliff)
				# Colinas suaves no interior.
				var inland := smoothstep(60.0, 420.0, d)
				hh += (noise.get_noise_2d(x, z) * 0.5 + 0.5) * 20.0 * inland
				hh += detail.get_noise_2d(x, z) * 3.0 * inland
			# Monte Fuji: cone côncavo com sulcos radiais.
			var rf := Vector2(x, z).distance_to(fuji)
			if rf < L.FUJI_RADIUS:
				var t := 1.0 - rf / L.FUJI_RADIUS
				var ang := atan2(z - fuji.y, x - fuji.x)
				var gully := sin(ang * 9.0 + detail.get_noise_2d(x * 0.5, z * 0.5) * 3.0) * 0.5 + 0.5
				var cone := pow(t, 1.45) * L.FUJI_HEIGHT * (1.0 - gully * 0.035 * t)
				cone -= smoothstep(0.93, 1.0, t) * 22.0  # cratera no topo
				hh = maxf(hh, hh * (1.0 - t) + cone)
			# Ilhota do santuário: platô baixo.
			var rs := Vector2(x, z).distance_to(shrine)
			if rs < 260.0 and d > 0.0:
				hh = maxf(hh, smoothstep(0.0, 40.0, d) * 14.0)
			h[idx(ix, iz)] = hh

# ---------------------------------------------------------------- pontos de interesse
func _stamp_flat(c: Vector2, r: float, blend: float, target: float) -> void:
	var rr := r + blend
	var i0 := maxi(int((c.x - rr + L.MAP_SIZE * 0.5) / L.CELL), 0)
	var i1 := mini(int((c.x + rr + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
	var j0 := maxi(int((c.y - rr + L.MAP_SIZE * 0.5) / L.CELL), 0)
	var j1 := mini(int((c.y + rr + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
	for iz in range(j0, j1 + 1):
		for ix in range(i0, i1 + 1):
			var p := Vector2(world_of(ix), world_of(iz))
			# borda irregular: o platô não fica um círculo perfeito
			var wob := detail.get_noise_2d(p.x * 1.3, p.y * 1.3) * blend * 0.35
			var d := p.distance_to(c) + wob
			var w := 1.0 - smoothstep(r, rr, d)
			if w > 0.0:
				var k := idx(ix, iz)
				h[k] = lerpf(h[k], target, w)

# ---------------------------------------------------------------- relevo dos biomas
## Mesas do deserto (degraus íngremes viram rocha estratificada pelo splat), vulcão com
## cratera e brejo raso ondulado.
func _biomas() -> void:
	var vc := L.px(L.VULCAO_PX)
	var bc := L.px(L.BREJO_PX)
	for iz in n:
		var z := world_of(iz)
		for ix in n:
			var x := world_of(ix)
			var k := idx(ix, iz)
			if h[k] < 2.0:
				continue
			var p := Vector2(x, z)
			for m in L.MESAS:
				var c := L.px(m[0])
				var d := p.distance_to(c) + detail.get_noise_2d(x * 2.5, z * 2.5) * 9.0
				var r: float = m[1]
				if d < r * 1.6:
					# platô com dois degraus (terraços) e paredes quase verticais
					var alto: float = m[2]
					var deg := smoothstep(r * 1.08, r * 0.92, d) * 0.6 + smoothstep(r * 1.5, r * 1.3, d) * 0.4
					h[k] = maxf(h[k], h[k] + alto * deg)
			var dv := p.distance_to(vc) + detail.get_noise_2d(x, z) * 14.0
			if dv < L.VULCAO.y:
				var t := 1.0 - dv / L.VULCAO.y
				var cone := pow(t, 1.25) * L.VULCAO.z
				# cratera: borda alta e fundo afundado
				cone -= smoothstep(L.VULCAO.w * 1.25, L.VULCAO.w * 0.7, dv) * 30.0
				h[k] = maxf(h[k], h[k] * (1.0 - t * 0.6) + cone)
			var db := p.distance_to(bc) + detail.get_noise_2d(x * 1.5, z * 1.5) * 25.0
			if db < L.BREJO_RAIO * 1.6:
				var w := 1.0 - smoothstep(L.BREJO_RAIO * 0.75, L.BREJO_RAIO * 1.6, db)
				# chão a ~0,3 m da água: poças onde o ruído afunda
				var alvo := L.BREJO_NIVEL + 0.3 + detail.get_noise_2d(x * 3.0, z * 3.0) * 1.1
				if db > L.BREJO_RAIO * 0.92:
					alvo = maxf(alvo, L.BREJO_NIVEL + 0.25)   # borda sem água (o plano da água é um disco)
				h[k] = lerpf(h[k], alvo, w)

## Lagos congelados: fundo plano (o gelo é um disco no nível do chão).
func _lagos_gelo() -> void:
	for lg in L.LAGOS_GELO:
		var c := L.px(lg[0])
		var r: float = lg[1]
		_stamp_flat(c, r + 4.0, 30.0, sample(c.x, c.y) - 0.6)

func sample(x: float, z: float) -> float:
	var fx := clampf((x + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var fz := clampf((z + L.MAP_SIZE * 0.5) / L.CELL, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var a := lerpf(h[idx(ix, iz)], h[idx(ix + 1, iz)], tx)
	var b := lerpf(h[idx(ix, iz + 1)], h[idx(ix + 1, iz + 1)], tx)
	return lerpf(a, b, tz)

func _pois() -> void:
	for id in L.POIS:
		var p: Dictionary = L.POIS[id]
		if p.r <= 0.0 or p.has("forma"):
			continue
		var c := L.px(p.px)
		var target: float = p.h
		if target < 0.0:
			target = 0.0
			for k in 16:
				var a := TAU * k / 16.0
				target += sample(c.x + cos(a) * p.r * 0.7, c.y + sin(a) * p.r * 0.7)
			target /= 16.0
		_stamp_flat(c, p.r, p.blend, target)

## Bairro Hanami: platô retangular (cantos arredondados) exatamente em BAIRRO_Y, com borda
## irregular na faixa de transição (sem degrau reto para o lago e para o castelo).
func _bairro() -> void:
	var r := L.BAIRRO_RECT.grow(L.BAIRRO_BLEND + 4.0)
	for iz in range(maxi(int((r.position.y + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((r.end.y + L.MAP_SIZE * 0.5) / L.CELL) + 2, n)):
		for ix in range(maxi(int((r.position.x + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((r.end.x + L.MAP_SIZE * 0.5) / L.CELL) + 2, n)):
			var x := world_of(ix)
			var z := world_of(iz)
			var wob := detail.get_noise_2d(x * 1.3, z * 1.3) * L.BAIRRO_BLEND * 0.3
			var w := L.peso_bairro(x, z, L.BAIRRO_BLEND + wob)
			if w > 0.0:
				var k := idx(ix, iz)
				h[k] = lerpf(h[k], L.BAIRRO_Y, w)

# ---------------------------------------------------------------- estradas
func _roads() -> void:
	road_mask.resize(n * n)
	road_mask.fill(0)
	for road in L.ROADS:
		var pts: Array = road[0]
		var width: float = road[1]
		var kind: String = road[2]
		var do_bairro: bool = road.size() > 3 and road[3] == "bairro"
		# Amostra a cada 4 m ao longo da estrada.
		# Curvas suaves: Chaikin nos pontos de controle, depois amostra a cada 4 m
		# com um leve serpentear (estradas de jogo não são retas).
		var ctrl := PackedVector2Array()
		for q in pts:
			ctrl.append(L.px(q))
		ctrl = _chaikin(ctrl, 4)
		var line := PackedVector2Array()
		for i in ctrl.size() - 1:
			var a := ctrl[i]
			var b := ctrl[i + 1]
			var steps := maxi(int(a.distance_to(b) / 4.0), 1)
			for s in steps:
				var p := a.lerp(b, float(s) / steps)
				var side := (b - a).normalized().orthogonal()
				var amp := 9.0
				if do_bairro:
					# ligação do bairro: ponta reta (encaixa na rua do bairro) e serpenteio menor
					amp = 5.0 * smoothstep(0.0, 60.0, p.distance_to(ctrl[0])) * smoothstep(0.0, 30.0, p.distance_to(ctrl[ctrl.size() - 1]))
				p += side * detail.get_noise_2d(p.x * 0.35, p.y * 0.35) * amp
				line.append(p)
		line.append(ctrl[ctrl.size() - 1])
		# Perfil: altura do terreno suavizada ao longo do caminho (±40 m).
		var raw := PackedFloat32Array()
		for p in line:
			raw.append(sample(p.x, p.y))
		var prof := PackedFloat32Array()
		prof.resize(raw.size())
		for i in raw.size():
			var acc := 0.0
			var cnt := 0
			for j in range(maxi(i - 10, 0), mini(i + 11, raw.size())):
				acc += raw[j]
				cnt += 1
			prof[i] = maxf(acc / cnt, 1.6)
			if do_bairro:
				# no platô do bairro a estrada fica rente ao chão plano (sem vala na entrada)
				prof[i] = lerpf(prof[i], L.BAIRRO_Y, L.peso_bairro(line[i].x, line[i].y, L.BAIRRO_BLEND + 25.0))
		var pts3 := PackedVector3Array()
		for i in line.size():
			pts3.append(Vector3(line[i].x, prof[i], line[i].y))
		road_profiles.append({"pts": pts3, "width": width, "kind": kind})
		_stamp_road(pts3, width, kind)

func _chaikin(pts: PackedVector2Array, iters: int) -> PackedVector2Array:
	var out := pts
	for it in iters:
		var nx := PackedVector2Array()
		nx.append(out[0])
		for i in out.size() - 1:
			nx.append(out[i].lerp(out[i + 1], 0.25))
			nx.append(out[i].lerp(out[i + 1], 0.75))
		nx.append(out[out.size() - 1])
		out = nx
	return out

func _stamp_road(pts: PackedVector3Array, width: float, kind: String) -> void:
	var half := width * 0.5
	var shoulder := 10.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var mn := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2.ONE * (half + shoulder)
		var mx := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2.ONE * (half + shoulder)
		var i0 := maxi(int((mn.x + L.MAP_SIZE * 0.5) / L.CELL), 0)
		var i1 := mini(int((mx.x + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
		var j0 := maxi(int((mn.y + L.MAP_SIZE * 0.5) / L.CELL), 0)
		var j1 := mini(int((mx.y + L.MAP_SIZE * 0.5) / L.CELL) + 1, n - 1)
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		for iz in range(j0, j1 + 1):
			for ix in range(i0, i1 + 1):
				var p := Vector2(world_of(ix), world_of(iz))
				var q := Geometry2D.get_closest_point_to_segment(p, a2, b2)
				var d := p.distance_to(q)
				if d > half + shoulder:
					continue
				var t := 0.0 if a2.distance_squared_to(b2) < 0.01 else clampf((q - a2).dot(b2 - a2) / a2.distance_squared_to(b2), 0.0, 1.0)
				var ry := lerpf(a.y, b.y, t) - 0.12
				var w := 1.0 - smoothstep(half - 0.5, half + shoulder, d)
				var k := idx(ix, iz)
				h[k] = lerpf(h[k], ry, w)
				var m := int(clampf(1.0 - smoothstep(half - 1.0, half + 2.5, d), 0.0, 1.0) * (255 if kind == "asfalto" else 128))
				road_mask[k] = maxi(road_mask[k], m)

# ---------------------------------------------------------------- rio
func _river() -> void:
	river_level.resize(n * n)
	river_level.fill(-1000.0)
	var line := PackedVector2Array()
	for p in L.RIVER_PX:
		line.append(L.px(p))
	line = _chaikin(line, 3)
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	var acc := 0.0
	var half := L.RIVER_WIDTH * 0.5
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var seg := a.distance_to(b)
		var mn := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (half + 60.0)
		var mx := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (half + 60.0)
		for iz in range(maxi(int((mn.y + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((mx.y + L.MAP_SIZE * 0.5) / L.CELL) + 2, n)):
			for ix in range(maxi(int((mn.x + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((mx.x + L.MAP_SIZE * 0.5) / L.CELL) + 2, n)):
				var p := Vector2(world_of(ix), world_of(iz))
				var q := Geometry2D.get_closest_point_to_segment(p, a, b)
				var d := p.distance_to(q)
				if d > half + 60.0:
					continue
				var t := (acc + a.distance_to(q)) / total
				var wl := lerpf(L.RIVER_TOP_LEVEL, L.LAKE_LEVEL, t)
				var bed := wl - 2.0
				var k := idx(ix, iz)
				var w := 1.0 - smoothstep(half - 3.0, half + 60.0, d)
				var target := lerpf(bed, wl + 0.6 + (d - half) * 0.22, smoothstep(half - 3.0, half + 1.0, d))
				h[k] = lerpf(h[k], target, w) if d < half + 1.0 else minf(h[k], lerpf(h[k], target, w))
				if d < half + 2.0:
					river_level[k] = maxf(river_level[k], wl)
		acc += seg
	# Pontes onde as estradas cruzam o rio.
	for road in road_profiles:
		var pts: PackedVector3Array = road.pts
		for i in pts.size() - 1:
			var a3 := pts[i]
			var b3 := pts[i + 1]
			for j in line.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(Vector2(a3.x, a3.z), Vector2(b3.x, b3.z), line[j], line[j + 1])
				if hit != null:
					var dir := Vector2(b3.x - a3.x, b3.z - a3.z).normalized()
					var span := half + 9.0
					var c: Vector2 = hit
					var y := maxf(lerpf(a3.y, b3.y, 0.5), L.RIVER_TOP_LEVEL * 0.5 + 3.0)
					bridges.append({"a": Vector3(c.x - dir.x * span, y, c.y - dir.y * span),
						"b": Vector3(c.x + dir.x * span, y, c.y + dir.y * span), "width": road.width})

# ---------------------------------------------------------------- lago
func _lake() -> void:
	var c := L.px(L.LAKE_PX)
	var islet := L.px(L.TORII_ISLET_PX)
	var rx := L.LAKE_RX * 1.35
	var rz := L.LAKE_RZ * 1.35
	for iz in range(maxi(int((c.y - rz + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((c.y + rz + L.MAP_SIZE * 0.5) / L.CELL) + 1, n)):
		for ix in range(maxi(int((c.x - rx + L.MAP_SIZE * 0.5) / L.CELL), 0), mini(int((c.x + rx + L.MAP_SIZE * 0.5) / L.CELL) + 1, n)):
			var p := Vector2(world_of(ix), world_of(iz))
			var q := lake_q(p)
			var k := idx(ix, iz)
			if q < 1.0:
				var depth := L.LAKE_LEVEL - 1.2 - 8.0 * smoothstep(1.0, 0.55, q)
				h[k] = minf(h[k], depth) if q < 0.97 else lerpf(minf(h[k], depth), L.LAKE_LEVEL - 0.3, 0.6)
			elif q < 1.3:
				var bank := L.LAKE_LEVEL + 0.5 + (q - 1.0) * 10.0
				var w := 1.0 - smoothstep(1.0, 1.3, q)
				h[k] = lerpf(h[k], minf(h[k], bank), w)
				h[k] = maxf(h[k], L.LAKE_LEVEL + 0.35)
			# Ilhota do torii.
			var di := p.distance_to(islet)
			if di < 42.0:
				h[k] = maxf(h[k], lerpf(L.LAKE_LEVEL - 2.0, L.LAKE_LEVEL + 1.0, 1.0 - smoothstep(14.0, 42.0, di)))

func lake_q(p: Vector2) -> float:
	var c := L.px(L.LAKE_PX)
	var d := p - c
	var q := sqrt(pow(d.x / L.LAKE_RX, 2.0) + pow(d.y / L.LAKE_RZ, 2.0))
	return q + detail.get_noise_2d(p.x * 0.8, p.y * 0.8) * 0.08

# ---------------------------------------------------------------- suavização e materiais
func _smooth(passes: int) -> void:
	for it in passes:
		var src := h.duplicate()
		for iz in range(1, n - 1):
			for ix in range(1, n - 1):
				var k := idx(ix, iz)
				if road_mask[k] > 0:
					continue
				h[k] = src[k] * 0.5 + (src[k - 1] + src[k + 1] + src[k - n] + src[k + n]) * 0.125

func slope_at(ix: int, iz: int) -> float:
	var x0 := maxi(ix - 1, 0)
	var x1 := mini(ix + 1, n - 1)
	var z0 := maxi(iz - 1, 0)
	var z1 := mini(iz + 1, n - 1)
	var dx := (h[idx(x1, iz)] - h[idx(x0, iz)]) / ((x1 - x0) * L.CELL)
	var dz := (h[idx(ix, z1)] - h[idx(ix, z0)]) / ((z1 - z0) * L.CELL)
	return sqrt(dx * dx + dz * dz)

func _splat() -> void:
	splat.resize(n * n * 4)
	var lake_c := L.px(L.LAKE_PX)
	for iz in n:
		var z := world_of(iz)
		for ix in n:
			var x := world_of(ix)
			var k := idx(ix, iz)
			var hh := h[k]
			var s := slope_at(ix, iz)
			var nz := detail.get_noise_2d(x * 2.0, z * 2.0)
			var d := coast_at(x, z)
			var sand := smoothstep(4.2, 2.2, hh + nz * 0.8) * (1.0 - smoothstep(120.0, 220.0, d))
			if absf(lake_q(Vector2(x, z)) - 1.0) < 0.06 and hh < L.LAKE_LEVEL + 1.4:
				sand = maxf(sand, 0.8)
			var rock := smoothstep(0.55, 0.9, s + nz * 0.1)
			var snow := smoothstep(L.SNOW_LINE - 18.0, L.SNOW_LINE + 18.0, hh + nz * 22.0)
			var dirt := 0.0
			var rm := road_mask[k]
			if rm > 0 and rm < 200:
				dirt = rm / 128.0
			if hh > 120.0:
				rock = maxf(rock, smoothstep(0.2, 0.6, nz + (hh - 120.0) / 140.0) * 0.6 * (1.0 - snow))
			# biomas: neve no chão do norte (manchas de geada na transição); areia no deserto
			var wb := L.pesos_bioma(x, z)
			snow = maxf(snow, smoothstep(0.35, 0.8, wb[L.B_NEVE] + nz * 0.25) * (1.0 - smoothstep(0.5, 0.8, s)))
			sand = maxf(sand, smoothstep(0.45, 0.85, wb[L.B_DESERTO] + nz * 0.2) * 0.9)
			rock = maxf(rock, smoothstep(0.3, 0.55, s) * wb[L.B_DESERTO])   # paredes das mesas
			dirt = maxf(dirt, smoothstep(0.5, 0.9, wb[L.B_PANTANO] + nz * 0.3) * 0.5)
			# vulcão: veios de rocha avermelhada descendo a encosta
			var veio := detail.get_noise_2d(atan2(z - L.px(L.VULCAO_PX).y, x - L.px(L.VULCAO_PX).x) * 160.0, 0.0)
			rock = maxf(rock, wb[L.B_VULCAO] * smoothstep(0.05, 0.35, veio + nz * 0.15))
			splat[k * 4] = int(clampf(sand, 0, 1) * 255)
			splat[k * 4 + 1] = int(clampf(rock, 0, 1) * 255)
			splat[k * 4 + 2] = int(clampf(snow, 0, 1) * 255)
			splat[k * 4 + 3] = int(clampf(dirt, 0, 1) * 255)
