extends SceneTree
## Auditoria das RUAS do Yamatō (não altera nada). Rasteriza em grade de 1 m:
##  - as estradas do relevo (terreno/c_*.res, superfície "estrada")
##  - os pisos de rua das construções (asfalto, terra, calçada pela cor do vértice, n_*.res)
##  - as paredes da colisão das construções (colisao/s_*.res, faces quase verticais)
## e procura:
##  ESTRADA_NO_AR  asfalto/terra da estrada solto acima do relevo (borda no ar)
##  EMPILHADA      estrada passando por cima de estrada em outra altura
##  SOBREPOSTA     estrada correndo em cima de rua de cidade (uma por dentro da outra)
##  MURO           estrada atravessando parede/muro
##  RUA_NO_AR      rua de cidade solta acima do relevo (pode ser laje/praça: conferir na foto)
## Gera user://auditoria_ruas.png e imprime os grupos (centro, área, pior valor).
## Uso: godot --headless --path . --script res://tools/yamato/auditar_ruas.gd [-- --limite=0.35]
const R := preload("res://tools/yamato/raster_mapa.gd")
const N := 3000
const OFF := 1500.0
var r = R.new()
var limite := 0.35

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--limite="):
			limite = float(a.split("=")[1])
	var t0 := Time.get_ticks_msec()
	r.carregar()
	print("rasterizado em %d ms" % (Time.get_ticks_msec() - t0))
	_analisar()
	quit()

# ------------------------------------------------------------ análise
func _analisar() -> void:
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	img.fill(Color(0.1, 0.25, 0.1))
	# tipos: 1 estrada no ar, 2 empilhada, 3 sobreposta, 4 muro, 5 rua no ar
	var ruim := PackedByteArray()
	ruim.resize(N * N)
	var valor := PackedFloat32Array()
	valor.resize(N * N)
	var cores := [Color(), Color(1, 0, 0), Color(1, 0.5, 0), Color(1, 0.9, 0), Color(1, 0, 1), Color(0.6, 0, 0), Color(0, 0.4, 1)]
	var nomes := ["", "ESTRADA_NO_AR", "EMPILHADA", "SOBREPOSTA", "MURO", "RUA_NO_AR", "ENTERRADA"]
	for iz in N:
		for ix in N:
			var i := iz * N + ix
			var tem_e: bool = r.e_max[i] > -INF
			var tem_c: bool = r.c_max[i] > -INF
			if r.m_max[i] > -INF:
				img.set_pixel(ix, iz, Color(0.3, 0.3, 0.6))
			if not tem_e and not tem_c:
				continue
			var x := ix + 0.5 - OFF
			var z := iz + 0.5 - OFF
			var hy: float = r.altura(x, z)
			var na_agua: bool = r.agua(x, z)
			var cor := Color(0.6, 0.6, 0.6) if tem_e else Color(0.42, 0.42, 0.48)
			var tipo := 0
			var v := 0.0
			if tem_c and r.c_min[i] - hy > 1.2 and not na_agua:
				tipo = 5
				v = r.c_min[i] - hy
			if tem_e:
				if tem_c and absf(r.c_max[i] - r.e_max[i]) < 3.0:
					tipo = 3
					v = absf(r.c_max[i] - r.e_max[i])
				if r.e_max[i] - r.e_min[i] > 0.3:
					tipo = 2
					v = r.e_max[i] - r.e_min[i]
				if r.m_max[i] > r.e_max[i] + 0.4 and r.m_min[i] < r.e_max[i] + 1.6:
					tipo = 4
					v = r.m_max[i] - r.e_max[i]
				if r.e_max[i] < hy - 0.05 and not na_agua:
					tipo = 6
					v = hy - r.e_max[i]
				if r.e_min[i] - hy > limite and not na_agua:
					tipo = 1
					v = r.e_min[i] - hy
			if tipo:
				cor = cores[tipo]
				ruim[i] = tipo
				valor[i] = v
			img.set_pixel(ix, iz, cor)
	img.save_png("user://auditoria_ruas.png")
	var visto := PackedByteArray()
	visto.resize(N * N)
	var resumo := ""
	for tipo in [1, 2, 3, 4, 5, 6]:
		var grupos: Array = []
		for i in N * N:
			if ruim[i] != tipo or visto[i]:
				continue
			var fila := [i]
			visto[i] = 1
			var soma := Vector2.ZERO
			var cont := 0
			var pior := 0.0
			while not fila.is_empty():
				var j: int = fila.pop_back()
				var jx := j % N
				var jz := j / N
				soma += Vector2(jx + 0.5 - OFF, jz + 0.5 - OFF)
				cont += 1
				pior = maxf(pior, valor[j])
				for dz in [-2, -1, 0, 1, 2]:
					for dx in [-2, -1, 0, 1, 2]:
						var qx: int = jx + dx
						var qz: int = jz + dz
						if qx < 0 or qz < 0 or qx >= N or qz >= N:
							continue
						var q := qz * N + qx
						if ruim[q] == tipo and not visto[q]:
							visto[q] = 1
							fila.append(q)
			if cont >= 4:
				grupos.append([cont, soma / cont, pior])
		grupos.sort_custom(func(a, b): return a[0] > b[0])
		var area := 0
		for g in grupos:
			area += g[0]
		resumo += " %s=%d(%d m²)" % [nomes[tipo], grupos.size(), area]
		print("%s grupos=%d área=%d m²" % [nomes[tipo], grupos.size(), area])
		for g in grupos.slice(0, 30):
			print("  %s %s área=%d m² pior=%.2f" % [nomes[tipo], str((g[1] as Vector2).snapped(Vector2.ONE)), g[0], g[2]])
	print("RUAS_FIM" + resumo)
