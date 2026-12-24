extends Node
## Validação das ESTRADAS pela superfície FÍSICA (a mesma que as rodas do carro tocam).
## Monta o mapa com todas as colisões (relevo, asfalto, caixas e malhas das construções) e
## percorre cada estrada e as ruas de cidade com raios, a cada 25 cm:
##  DEGRAU       diferença vertical na emenda (medida em 4 mm de distância), acima de 1 cm
##  RELEVO       o terreno aparece por cima da pista (ou a pista tem buraco)
##  QUINA        inclinação muda mais de 12% em 1 m
##  OBSTACULO    colisão a menos de 60 cm do piso no meio da pista (invisível ou não)
## Só para desenvolvimento: não faz parte da partida. Uso:
##   godot --headless --path . res://tests/validar_estradas.tscn -- [--limite=0.01] [--lista=30]
## Grava user://estradas_problemas.json (o modo de fotos marca os pontos com bandeiras).
const L := preload("res://scripts/yamato/yamato_layout.gd")
const R := preload("res://tools/yamato/raster_mapa.gd")
const DIR := "res://maps/yamato/"
const PASSO := 0.25
var limite := 0.01
var lista := 14
var ilha: YamatoMap
var espaco: PhysicsDirectSpaceState3D
var q := PhysicsRayQueryParameters3D.new()
var relevo: Object
var problemas: Array = []      # [tipo, posição, valor, onde, descrição]
var raios := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--limite="):
			limite = float(a.split("=")[1])
		elif a.begins_with("--lista="):
			lista = int(a.split("=")[1])
	ilha = YamatoMap.new()
	add_child(ilha)
	ilha.build(MatchConfig.new(), 7, 0)
	relevo = ilha.get_node("Relevo")
	for arq in DirAccess.get_files_at(DIR + "colisao"):
		if arq.begins_with("s_") and arq.ends_with(".res"):
			var b := StaticBody3D.new()
			b.name = arq.get_basename()
			var cs := CollisionShape3D.new()
			cs.shape = load(DIR + "colisao/" + arq)
			b.add_child(cs)
			add_child(b)
	for i in 3:
		await get_tree().physics_frame
	espaco = ilha.get_world_3d().direct_space_state
	q.collision_mask = Actor.LAYER_WORLD
	var sondas := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sonda="):      # corte do chão em volta de um ponto (x,z), a cada 1 m
			sondas = true
			var v := a.split("=")[1].split(",")
			print("SONDA ", a)
			for dz in range(-7, 8):
				var l := "%7.0f " % (float(v[1]) + dz)
				for dx in range(-7, 8):
					var x := float(v[0]) + dx
					var z := float(v[1]) + dz
					var t := topo(x, z, ilha.height_at(x, z))
					l += "   --   " if t.is_empty() else " %6.2f%s" % [t[0], t[1].left(1)]
				print(l)
	if sondas:
		get_tree().quit()
		return
	var t0 := Time.get_ticks_msec()
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	for i in e.estradas.size():
		_estrada(i, e.estradas[i], e.pontes)
	var n_est := problemas.size()
	_resumo("ESTRADAS", problemas)
	_cidades()
	_resumo("CIDADES", problemas.slice(n_est))
	var saida: Array = []
	for p in problemas:
		saida.append([p[0], p[1].x, p[1].y, p[1].z, p[2], p[3], p[4]])
	FileAccess.open("user://estradas_problemas.json", FileAccess.WRITE).store_string(JSON.stringify(saida))
	print("VALIDAR_FIM raios=%d em %d ms, problemas estradas=%d cidades=%d" % [raios, Time.get_ticks_msec() - t0, n_est, problemas.size() - n_est])
	get_tree().quit()

## Topo sólido no ponto, procurando de ref+1,3 até ref-3: [altura, tipo] ou [].
func topo(x: float, z: float, ref: float) -> Array:
	raios += 1
	q.from = Vector3(x, ref + 1.3, z)
	q.to = Vector3(x, ref - 3.0, z)
	var h := espaco.intersect_ray(q)
	if h.is_empty():
		return []
	var tipo := "caixa"
	var c: Object = h.collider
	if c == relevo:
		tipo = "relevo" if int(h.shape) == 0 else "asfalto"
	elif c != null:
		tipo = "malha" if str((c as Node).name).begins_with("s_") else "objeto:" + str((c as Node).name).left(12)
	return [(h.position as Vector3).y, tipo]

## Salto vertical real entre dois pontos vizinhos: aproxima até 4 mm.
func emenda(a: Vector2, b: Vector2, ha: Array, hb: Array, ref: float) -> Array:
	for k in 6:
		var m := (a + b) * 0.5
		var hm := topo(m.x, m.y, ref)
		if hm.is_empty():
			return [3.0, m, "buraco"]
		if absf(hm[0] - ha[0]) > absf(hb[0] - hm[0]):
			b = m
			hb = hm
		else:
			a = m
			ha = hm
	return [absf(hb[0] - ha[0]), a, "%s/%s" % [ha[1], hb[1]]]

func _linha(pontos: PackedVector2Array, refs: PackedFloat32Array, onde: String, asfalto_so: bool) -> void:
	var hs: Array = []
	for i in pontos.size():
		hs.append(topo(pontos[i].x, pontos[i].y, refs[i]))
	for i in range(2, pontos.size() - 2):
		var p := Vector3(pontos[i].x, refs[i], pontos[i].y)
		if hs[i].is_empty() or hs[i - 1].is_empty():
			if hs[i].is_empty():
				problemas.append(["BURACO", p, 3.0, onde, ""])
			continue
		# acima do eixo da pista E com salto para o ponto vizinho (pista inclinada não conta)
		if absf(hs[i][0] - hs[i - 1][0]) > 0.25 and (hs[i][0] - refs[i] > 0.6 or hs[i - 1][0] - refs[i - 1] > 0.6):
			if hs[i][0] - refs[i] > 0.6:
				problemas.append(["OBSTACULO", p, hs[i][0] - refs[i], onde, hs[i][1]])
			continue
		if asfalto_so and hs[i][1] == "relevo":
			problemas.append(["RELEVO", p, 0.0, onde, ""])
		var d := absf(hs[i][0] - hs[i - 1][0])
		var viz := 0.0
		if i > 1 and not hs[i - 2].is_empty():
			viz = absf(hs[i - 1][0] - hs[i - 2][0])
		if d > limite and d - viz > limite * 0.5:
			var s := emenda(pontos[i - 1], pontos[i], hs[i - 1], hs[i], refs[i])
			if s[0] > limite:
				problemas.append(["DEGRAU", Vector3(s[1].x, hs[i][0], s[1].y), s[0], onde, s[2]])
		# quina: inclinação do metro anterior x do seguinte
		if i >= 4 and i < pontos.size() - 4 and not hs[i - 4].is_empty() and not hs[i + 4].is_empty():
			var g0: float = hs[i][0] - hs[i - 4][0]
			var g1: float = hs[i + 4][0] - hs[i][0]
			if absf(g1 - g0) > 0.12 and absf(g1) < 1.0 and absf(g0) < 1.0:
				problemas.append(["QUINA", p, absf(g1 - g0), onde, hs[i][1]])

func _estrada(ei: int, est: Dictionary, pontes: Array) -> void:
	var pts: PackedVector3Array = est.pts
	var eixo := PackedVector2Array()
	var ref := PackedFloat32Array()
	var meias := PackedFloat32Array()
	var na_ponte := PackedByteArray()
	var larg: PackedFloat32Array = est.get("larguras", PackedFloat32Array())
	var sobra := 0.0
	for k in pts.size() - 1:
		var a := Vector2(pts[k].x, pts[k].z)
		var b := Vector2(pts[k + 1].x, pts[k + 1].z)
		var c := a.distance_to(b)
		var s := sobra
		while s < c:
			var t := s / c
			eixo.append(a.lerp(b, t))
			var ya := pts[k].y + (50.0 if pts[k].y < -20.0 else 0.0)
			var yb := pts[k + 1].y + (50.0 if pts[k + 1].y < -20.0 else 0.0)
			ref.append(lerpf(ya, yb, t))
			meias.append((lerpf(larg[k], larg[k + 1], t) if larg.size() == pts.size() else float(est.width)) * 0.5)
			na_ponte.append(1 if _em_ponte(a.lerp(b, t), pontes) else 0)
			s += PASSO
		sobra = s - c
	for faixa in [0.0, 0.2, -0.2, 0.55, -0.55, 0.84, -0.84]:
		var ps := PackedVector2Array()
		for i in eixo.size():
			var d := (eixo[mini(i + 8, eixo.size() - 1)] - eixo[maxi(i - 8, 0)]).normalized()
			ps.append(eixo[i] + d.orthogonal() * faixa * meias[i])
		_linha(ps, ref, "E%d %s" % [ei, "eixo" if faixa == 0.0 else "%.2f" % faixa], true)
	# travessia da borda (carro entrando/saindo da pista), a cada 4 m
	for i in range(8, eixo.size() - 8, 16):
		if na_ponte[i]:
			continue      # guarda-corpo e calçada: a borda ali é de propósito
		var meia := meias[i]
		var d := (eixo[i + 8] - eixo[i - 8]).normalized().orthogonal()
		for sg in [1.0, -1.0]:
			var ps := PackedVector2Array()
			var rs := PackedFloat32Array()
			var s := meia - 1.5
			while s < meia + 1.5:
				ps.append(eixo[i] + d * s * sg)
				rs.append(ref[i])
				s += PASSO
			_linha(ps, rs, "E%d borda" % ei, false)

func _em_ponte(p: Vector2, pontes: Array) -> bool:
	for pt in pontes:
		if Geometry2D.get_closest_point_to_segment(p, Vector2(pt.a.x, pt.a.z), Vector2(pt.b.x, pt.b.z)).distance_to(p) < 3.0:
			return true
	return false

## Ruas de cidade/bairro: grade de 50 cm sobre as células de asfalto/terra das construções.
func _cidades() -> void:
	var r = R.new()
	r.carregar(false, true)
	var N: int = r.N
	for eixo in 2:
		for a in N:
			var ps := PackedVector2Array()
			var rs := PackedFloat32Array()
			for b in N + 1:
				var i := -1 if b == N else (a * N + b if eixo == 0 else b * N + a)
				var vale: bool = i >= 0 and (r.c_tipo[i] & 3) and absf(r.c_max[i] - r.altura((i % N) + 0.5 - r.OFF, (i / N) + 0.5 - r.OFF)) < 1.2
				if vale:
					for m in 4:
						var u: float = b - r.OFF + m * 0.25 + 0.125
						var v: float = a - r.OFF + 0.5
						ps.append(Vector2(u, v) if eixo == 0 else Vector2(v, u))
						rs.append(r.c_max[i])
				elif ps.size() > 0:
					if ps.size() >= 16:
						_linha(ps, rs, "RUA", false)
					ps = PackedVector2Array()
					rs = PackedFloat32Array()

func _resumo(titulo: String, l: Array) -> void:
	print("== ", titulo)
	var por := {}
	for p in l:
		var ch: String = p[0] + ("" if p[0] in ["RELEVO", "QUINA"] else " " + p[4])
		if p[3].ends_with("borda"):
			ch += " (na borda)"
		if not por.has(ch):
			por[ch] = []
		por[ch].append(p)
	for ch in por:
		var g: Array = por[ch]
		g.sort_custom(func(a, b): return a[2] > b[2])
		var soma := 0.0
		for p in g:
			soma += p[2]
		print("%-44s n=%d média=%.3f pior=%.3f" % [ch, g.size(), soma / g.size(), g[0][2]])
		var vistos: Array = []
		for p in g:
			var novo := true
			for v in vistos:
				if (v[1] as Vector3).distance_to(p[1]) < 25.0:
					novo = false
			if novo:
				vistos.append(p)
				if vistos.size() >= lista:
					break
		var txt := ""
		for v in vistos:
			txt += " %s(%d,%d)=%.2f" % [v[3].split(" ")[0], v[1].x, v[1].z, v[2]]
		print("     ", txt)
