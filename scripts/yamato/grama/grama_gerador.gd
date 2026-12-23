extends RefCounted
## Distribui a grama de um chunk (roda numa thread do WorkerThreadPool: só lê arrays,
## não toca na árvore de cena). Determinístico: a semente vem do chunk e do tipo.
## Saída: {tipo: [PackedFloat32Array (12 da transformação + 4 custom por tufo), quantidade]}
## e "y" = Vector2(menor, maior) altura do chão (AABB do chunk).
const L := preload("res://scripts/yamato/yamato_layout.gd")
const D := preload("res://scripts/yamato/grama/grama_dados.gd")

## dados: {h, n, splat, estrada, rio, mascara (bits 1 m), ruido, bioma, aneis: Array[[Vector2, r0, r1]]}
static func gerar(dados: Dictionary, chunk: Vector2i, densidade: float) -> Dictionary:
	var o := Vector2(-L.MAP_SIZE * 0.5 + chunk.x * D.CHUNK, -L.MAP_SIZE * 0.5 + chunk.y * D.CHUNK)
	var mascara: PackedByteArray = dados.mascara
	# biomas: amostras a cada 10 m, interpoladas
	var amostras := 5
	var pesos: Array = []
	for j in amostras:
		for i in amostras:
			pesos.append(L.pesos_bioma(o.x + D.CHUNK * i / (amostras - 1), o.y + D.CHUNK * j / (amostras - 1)))
	var aglom := FastNoiseLite.new()
	aglom.seed = 515
	aglom.frequency = 1.0 / 16.0
	aglom.fractal_octaves = 2
	var touceira := FastNoiseLite.new()
	touceira.seed = 919
	touceira.frequency = 1.0 / 7.0
	var mancha_seca := FastNoiseLite.new()
	mancha_seca.seed = 333
	mancha_seca.frequency = 1.0 / 40.0
	var out := {}
	var ymin := INF
	var ymax := -INF
	var n: int = dados.n
	var h: PackedFloat32Array = dados.h
	var splat: PackedByteArray = dados.splat
	var estrada: PackedByteArray = dados.estrada
	var rio: PackedFloat32Array = dados.rio
	for tipo in D.NOMES.size():
		# maior densidade possível no chunk (para sortear candidatos e aceitar por chance)
		var dmax := 0.0
		for w: PackedFloat32Array in pesos:
			dmax = maxf(dmax, _dens(w, tipo))
		if tipo == D.SUSUKI:
			dmax = 0.0
			for a in dados.aneis:
				var c: Vector2 = a[0]
				var dd := Rect2(o, Vector2.ONE * D.CHUNK).get_center().distance_to(c)
				if dd < float(a[2]) + D.CHUNK and dd > float(a[1]) - D.CHUNK:
					dmax = D.SUSUKI_DENS
		dmax *= densidade
		if dmax <= 0.0:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i(chunk.x, chunk.y, tipo * 7919 + 13))
		var cand := int(D.CHUNK * D.CHUNK * dmax * 1.6)   # 1,6: margem para as manchas densas
		var buf := PackedFloat32Array()
		var qtd := 0
		var esc: Vector2 = D.ESCALA[tipo]
		for c in cand:
			var lx := rng.randf() * D.CHUNK
			var lz := rng.randf() * D.CHUNK
			var sorte := rng.randf()
			var giro := rng.randf() * TAU
			var e := rng.randf_range(esc.x, esc.y)
			var fase := rng.randf()
			var tom := rng.randf_range(-1.0, 1.0)
			var x := o.x + lx
			var z := o.y + lz
			# densidade local: bioma × manchas (clareiras e touceiras)
			var w := _peso_em(pesos, amostras, lx / D.CHUNK, lz / D.CHUNK)
			var dl := _dens(w, tipo) * densidade
			if tipo == D.SUSUKI:
				dl = 0.0
				for a in dados.aneis:
					var dd := Vector2(x, z).distance_to(a[0])
					if dd > float(a[1]) and dd < float(a[2]):
						dl = D.SUSUKI_DENS * densidade * (w[L.B_PLANICIE] + w[L.B_FLORES])
			var ag := aglom.get_noise_2d(x, z)
			var mult := smoothstep(-0.45, 0.25, ag) * 1.45
			if tipo == D.ALTA or tipo == D.SUSUKI or tipo == D.LARGA:
				mult = smoothstep(0.1, 0.55, touceira.get_noise_2d(x, z)) * 3.0 * smoothstep(-0.3, 0.2, ag)
			elif tipo == D.FLORES:
				mult = smoothstep(-0.1, 0.5, touceira.get_noise_2d(x + 300.0, z)) * 2.2
			if sorte * dmax * 1.6 > dl * mult:
				continue
			# máscaras do terreno (vértice mais próximo): estrada, água, areia/rocha/terra
			var ix := clampi(roundi((x + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
			var iz := clampi(roundi((z + L.MAP_SIZE * 0.5) / L.CELL), 0, n - 1)
			var k := iz * n + ix
			var est := estrada[k]
			if est > 90 or (est > 40 and sorte > 0.25 * dl * mult / maxf(dmax, 0.001)):
				continue
			if rio[k] > -100.0 and h[k] < rio[k] + 0.5:
				continue
			if h[k] < 0.9:
				continue   # praia e mar
			var areia := splat[k * 4]
			var rocha := splat[k * 4 + 1]
			var neve := splat[k * 4 + 2]
			var terra := splat[k * 4 + 3]
			var duro := maxi(areia, maxi(rocha, terra))
			if duro > 150 or neve > 210:
				continue
			if duro > 70 and sorte > (150.0 - duro) / 80.0:
				continue
			# pisos, ruas e calçadas de construções (tools/yamato/gerar_mascara_grama.gd)
			if not mascara.is_empty():
				var mk := clampi(int(z + L.MAP_SIZE * 0.5), 0, 2999) * 3000 + clampi(int(x + L.MAP_SIZE * 0.5), 0, 2999)
				if mascara[mk >> 3] & (1 << (mk & 7)):
					continue
			var y := _altura(h, n, x, z)
			# inclinação: encosta íngreme é rocha
			var nrm := Vector3(_altura(h, n, x - 1.0, z) - _altura(h, n, x + 1.0, z), 2.0, _altura(h, n, x, z - 1.0) - _altura(h, n, x, z + 1.0)).normalized()
			if nrm.y < 0.8:
				continue
			# base: giro + meia inclinação do terreno + escala
			var b := Basis(Vector3.UP, giro)
			var incl := Vector3.UP.cross(nrm)
			if incl.length() > 0.001:
				b = Basis(incl.normalized(), Vector3.UP.angle_to(nrm) * 0.5) * b
			b = b.scaled(Vector3.ONE * e)
			var secura := clampf(w[L.B_DESERTO] * 1.25 + w[L.B_VULCAO] * 0.25 + smoothstep(0.35, 0.7, mancha_seca.get_noise_2d(x, z)) * 0.18 * w[L.B_PLANICIE], 0.0, 1.0)
			# cor do tufo calculada aqui (uma vez por tufo) e não por vértice na GPU
			var cor := _cor_chao(dados, x, z)
			var seca := Color(0.62, 0.5, 0.17).lerp(Color(0.75, 0.42, 0.14), tom * 0.5 + 0.5)
			cor = cor.lerp(Color(seca.r * (0.85 + cor.r * 0.3), seca.g * (0.85 + cor.g * 0.3), seca.b * (0.85 + cor.b * 0.3)), secura)
			cor = (cor * (1.0 + tom * 0.12)).srgb_to_linear()
			buf.append_array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, y - 0.02, b.x.z, b.y.z, b.z.z, z,
				cor.r, cor.g, cor.b, fase])
			qtd += 1
			ymin = minf(ymin, y)
			ymax = maxf(ymax, y)
		if qtd > 0:
			out[tipo] = [buf, qtd]
	out["y"] = Vector2(ymin, ymax)
	return out

static func _dens(w: PackedFloat32Array, tipo: int) -> float:
	var s := 0.0
	for b in 8:
		s += w[b] * float(D.PERFIL[b][tipo])
	return s

static func _peso_em(pesos: Array, a: int, u: float, v: float) -> PackedFloat32Array:
	var fx := u * (a - 1)
	var fz := v * (a - 1)
	var i := mini(int(fx), a - 2)
	var j := mini(int(fz), a - 2)
	var tx := fx - i
	var tz := fz - j
	var p00: PackedFloat32Array = pesos[j * a + i]
	var p10: PackedFloat32Array = pesos[j * a + i + 1]
	var p01: PackedFloat32Array = pesos[(j + 1) * a + i]
	var p11: PackedFloat32Array = pesos[(j + 1) * a + i + 1]
	var r := PackedFloat32Array()
	r.resize(8)
	for b in 8:
		r[b] = lerpf(lerpf(p00[b], p10[b], tx), lerpf(p01[b], p11[b], tx), tz)
	return r

## Mesma interpolação do terreno (YamatoMap.height_at).
static func _altura(h: PackedFloat32Array, n: int, x: float, z: float) -> float:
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

const GRAMA_A := Color(0.32, 0.62, 0.20)
const GRAMA_B := Color(0.56, 0.76, 0.27)
const GRAMA_C := Color(0.22, 0.48, 0.18)

## A mesma conta de cor do terreno (shaders/yamato_terreno.gdshader), em sRGB.
static func _cor_chao(dados: Dictionary, x: float, z: float) -> Color:
	var grande := _amostra(dados.ruido, 256, x * 0.0018, z * 0.0018, true)
	var medio := _amostra(dados.ruido, 256, x * 0.017, z * 0.017, true)
	var m := smoothstep(0.35, 0.65, grande.r * 0.7 + medio.g * 0.3)
	var g := GRAMA_A.lerp(GRAMA_B, m)
	g = g.lerp(GRAMA_C, smoothstep(0.62, 0.8, medio.b) * 0.45)
	var bc := _amostra(dados.bioma, 512, x / L.MAP_SIZE + 0.5, z / L.MAP_SIZE + 0.5, false)
	var var_b := 0.8 + m * 0.26 + (medio.b - 0.5) * 0.22 + (grande.g - 0.5) * 0.12
	return g.lerp(Color(bc.r * var_b, bc.g * var_b, bc.b * var_b), bc.a)

## Amostra bilinear de uma imagem RGBA8 (bytes), coordenadas 0..1.
static func _amostra(px: PackedByteArray, lado: int, u: float, v: float, repete: bool) -> Color:
	if px.is_empty():
		return Color(0, 0, 0, 0)
	var fx := u * lado - 0.5
	var fy := v * lado - 0.5
	var x0 := floori(fx)
	var y0 := floori(fy)
	var tx := fx - x0
	var ty := fy - y0
	var r := Color(0, 0, 0, 0)
	for k in 4:
		var xi := x0 + (k & 1)
		var yi := y0 + (k >> 1)
		if repete:
			xi = posmod(xi, lado)
			yi = posmod(yi, lado)
		else:
			xi = clampi(xi, 0, lado - 1)
			yi = clampi(yi, 0, lado - 1)
		var w := (tx if k & 1 else 1.0 - tx) * (ty if k >> 1 else 1.0 - ty)
		var i := (yi * lado + xi) * 4
		r += Color(px[i] / 255.0, px[i + 1] / 255.0, px[i + 2] / 255.0, px[i + 3] / 255.0) * w
	return r
