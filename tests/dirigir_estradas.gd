extends Node
## Condução real do carro do jogo por TODAS as estradas (física de verdade, sem partida):
## ida em 6, 14 e 24 m/s (velocidade máxima), volta em 24 m/s e ré. Um carro por estrada e
## por velocidade, todos ao mesmo tempo (não colidem entre si).
## Conta: batidas invisíveis (colisão que tira velocidade), perdas de velocidade, saltos
## (rodas sem chão), trancos verticais (aceleração da carroceria) e tempo de física.
## Uso: godot --headless --fixed-fps 60 --path . res://tests/dirigir_estradas.tscn [-- --lista=20]
const DIR := "res://maps/yamato/"
const VELS := [[6.0, 1], [14.0, 1], [24.0, 1], [24.0, -1], [6.0, 2]]   # 2 = de ré
var lista := 12
var so := ""          # --so=re | --so=ida24 ... (só um grupo)

class Carro extends Veiculo:
	var batidas := 0
	func _bater(_perda: float) -> void:
		batidas += 1

class Corrida extends RefCounted:
	var v: Carro
	var piloto: Actor
	var eixo: PackedVector3Array
	var meia := 5.0
	var nome := ""
	var vmax := 6.0
	var re := false
	var k := 0
	var fim := false
	var parado := 0.0
	var tempo := 0.0
	var y1 := 0.0
	var vy1 := 0.0
	var vel1 := 0.0
	var ar := 0
	var tranco_max := 0.0
	var tranco2 := 0.0
	var n := 0
	var ar_total := 0
	var saltos := 0
	var travou := false
	var bat0 := 0

var corridas: Array[Corrida] = []
var eventos: Array = []      # [tipo, posição, valor, corrida, colisor]
var t_fis := 0.0
var ticks := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lista="):
			lista = int(a.split("=")[1])
		elif a.begins_with("--so="):
			so = a.split("=")[1]
	var ilha := YamatoMap.new()
	add_child(ilha)
	ilha.build(MatchConfig.new(), 7, 0)
	for arq in DirAccess.get_files_at(DIR + "colisao"):
		if arq.begins_with("s_") and arq.ends_with(".res"):
			var b := StaticBody3D.new()
			b.name = arq.get_basename()
			var cs := CollisionShape3D.new()
			cs.shape = load(DIR + "colisao/" + arq)
			b.add_child(cs)
			add_child(b)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	for i in e.estradas.size():
		# estrada longa vira vários trechos de ~1 km (um carro em cada), para terminar logo
		for est in _trechos(e.estradas[i]):
			for vel in VELS:
				if so != "" and so != ("re" if vel[1] == 2 else ("ida" if vel[1] == 1 else "volta") + str(int(vel[0]))):
					continue
				_criar(i, est, vel[0], vel[1])
	set_physics_process(true)

func _trechos(est: Dictionary) -> Array:
	var out: Array = []
	var pts: PackedVector3Array = est.pts
	var ini := 0
	var s := 0.0
	for k in range(1, pts.size()):
		s += Vector2(pts[k].x - pts[k - 1].x, pts[k].z - pts[k - 1].z).length()
		# não corta em cima de ponte
		if (s > 1000.0 and pts[k].y > -20.0 and pts[maxi(k - 6, 0)].y > -20.0 and k < pts.size() - 40) or k == pts.size() - 1:
			out.append({"pts": pts.slice(ini, k + 1), "width": est.width})
			ini = maxi(k - 12, 0)
			s = 0.0
	return out

func _criar(i: int, est: Dictionary, vel: float, sentido: int) -> void:
	var c := Corrida.new()
	var pts: PackedVector3Array = est.pts.duplicate()
	for k in pts.size():
		if pts[k].y < -20.0:
			pts[k].y += 50.0
	if sentido == -1:
		pts.reverse()
	c.eixo = pts
	c.meia = est.width * 0.5
	c.re = sentido == 2
	c.vmax = vel
	c.nome = "E%d %s%d" % [i, "volta" if sentido == -1 else ("ré" if c.re else "ida"), int(vel)]
	c.k = 3
	var d := pts[4] - pts[2]
	d.y = 0
	c.v = Carro.new()
	add_child(c.v)
	c.v.collision_layer = 0
	c.v._gaiola.collision_layer = 0
	var p := pts[3]
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3, p + Vector3.DOWN * 6, 1)
	var h: Dictionary = c.v.get_world_3d().direct_space_state.intersect_ray(q)
	if h:
		p.y = h.position.y
	if c.re:
		d = -d
	c.v.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), p + Vector3.UP * 0.05)
	c.v.reset_physics_interpolation()
	c.piloto = Actor.new()
	c.v.motorista = c.piloto
	corridas.append(c)

func _physics_process(dt: float) -> void:
	if corridas.is_empty():
		return
	ticks += 1
	t_fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var vivos := 0
	for c in corridas:
		if not c.fim:
			vivos += 1
			_pilotar(c, dt)
	if ticks % 3000 == 0:
		print("  t=%ds carros=%d" % [ticks / 60, vivos])
	if vivos == 0 or ticks > 60 * 260:
		_fim()

func _evento(c: Corrida, tipo: String, valor: float, extra := "") -> void:
	eventos.append([tipo, c.v.global_position, valor, c.nome, extra])

func _pilotar(c: Corrida, dt: float) -> void:
	var v := c.v
	c.tempo += dt
	var pos := v.global_position
	var p2 := Vector2(pos.x, pos.z)
	# ponto seguinte do eixo
	while c.k < c.eixo.size() - 2 and p2.distance_to(Vector2(c.eixo[c.k].x, c.eixo[c.k].z)) > p2.distance_to(Vector2(c.eixo[c.k + 1].x, c.eixo[c.k + 1].z)):
		c.k += 1
	if c.k >= c.eixo.size() - 4 or (c.re and c.tempo > 45.0):
		_encerrar(c)
		return
	var olhar := 7.0 + absf(v.velocidade) * 0.45
	var alvo := c.eixo[c.k]
	var k := c.k
	var s := 0.0
	var curva := 0.0
	var d0 := (c.eixo[c.k + 1] - c.eixo[c.k])
	var a0 := atan2(d0.x, d0.z)
	while k < c.eixo.size() - 2 and s < olhar + 25.0:
		var d := c.eixo[k + 1] - c.eixo[k]
		s += Vector2(d.x, d.z).length()
		k += 1
		if s < olhar:
			alvo = c.eixo[k]
		curva = maxf(curva, absf(angle_difference(a0, atan2(d.x, d.z))))
	var lim := minf(c.vmax, 24.0 if curva < 0.25 else (13.0 if curva < 0.7 else 7.0))
	var local := v.global_transform.affine_inverse() * alvo
	if c.re:
		local = Vector3(local.x, 0, -local.z)
	var ang := atan2(local.x, -local.z)
	var est := clampf(ang * 2.2, -1.0, 1.0)
	var vel := absf(v.velocidade)
	var acel := clampf((lim - vel) * 0.8, -1.0, 1.0)
	if c.vmax > 20.0 and lim > 20.0:
		acel = 1.0
	if c.re:
		acel = -1.0 if vel < c.vmax else 0.0
	v.comandar(Vector2(est, acel), false)
	# ---- medidas
	c.n += 1
	var y: float = v._visual.global_position.y
	var vy := (y - c.y1) / dt
	if c.tempo > 1.0:
		var ac := absf(vy - c.vy1) / dt
		c.tranco2 += minf(ac, 400.0) ** 2
		c.tranco_max = maxf(c.tranco_max, ac)
		if absf(vy - c.vy1) * dt > 0.03:
			_evento(c, "TRANCO", absf(vy - c.vy1) * dt)
		if not v._no_chao:
			c.ar += 1
			c.ar_total += 1
			if c.ar == 6:
				c.saltos += 1
				_evento(c, "SALTO", vel)
		else:
			c.ar = 0
		if v.get_slide_collision_count() > 0 and c.vel1 - vel > 0.6 and acel > -0.2 or v.get_slide_collision_count() > 0 and c.re and c.vel1 - vel > 0.6:
			var col := v.get_slide_collision(0)
			var o: Object = col.get_collider()
			_evento(c, "BATIDA", c.vel1 - vel, "%s n.y=%.2f h=%.2f" % [(o as Node).name if o is Node else "caixa", col.get_normal().y, col.get_position().y - pos.y])
	c.y1 = y
	c.vy1 = vy
	c.vel1 = vel
	if vel < 0.4 and c.tempo > 2.0:
		c.parado += dt
		if c.parado > 2.5:
			c.travou = true
			_evento(c, "TRAVOU", 0.0)
			# pula 12 m para a frente e continua medindo
			c.k = mini(c.k + 4, c.eixo.size() - 4)
			var d := (c.eixo[c.k + 1] - c.eixo[c.k])
			d.y = 0.0
			if c.re:
				d = -d
			v.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), c.eixo[c.k] + Vector3.UP * 1.0)
			v.velocity = Vector3.ZERO
			c.parado = 0.0
			c.tempo = 0.0
	else:
		c.parado = 0.0

func _encerrar(c: Corrida) -> void:
	c.fim = true
	c.v.queue_free()
	c.piloto.free()

func _fim() -> void:
	set_physics_process(false)
	var total := {}
	for g in VELS:
		var rot: String = "%s%d" % ["volta" if g[1] == -1 else ("ré" if g[1] == 2 else "ida"), int(g[0])]
		var n := 0
		var s2 := 0.0
		var pior := 0.0
		var ar := 0
		var inac := 0
		for c in corridas:
			if c.nome.ends_with(" " + rot):
				n += c.n
				s2 += c.tranco2
				pior = maxf(pior, c.tranco_max)
				ar += c.ar_total
				if not c.fim:
					inac += 1
		var ev := {"BATIDA": 0, "TRANCO": 0, "SALTO": 0, "TRAVOU": 0}
		for e in eventos:
			if (e[3] as String).ends_with(" " + rot):
				ev[e[0]] += 1
		print("DIRIGIR %-8s batidas=%d travou=%d saltos=%d trancos=%d | acel vertical rms=%.1f m/s² pior=%.0f | sem chão %.1f%% | %d s de direção | não terminou=%d" % [rot, ev.BATIDA, ev.TRAVOU, ev.SALTO, ev.TRANCO, sqrt(s2 / maxi(n, 1)), pior, 100.0 * ar / maxi(n, 1), n / 60, inac])
	for tipo in ["TRAVOU", "BATIDA", "SALTO", "TRANCO"]:
		var g := eventos.filter(func(e): return e[0] == tipo)
		g.sort_custom(func(a, b): return a[2] > b[2])
		var vistos: Array = []
		for e in g:
			var novo := true
			for w in vistos:
				if (w[1] as Vector3).distance_to(e[1]) < 20.0:
					novo = false
			if novo:
				vistos.append(e)
		print("%s em %d lugares:" % [tipo, vistos.size()])
		for e in vistos.slice(0, lista):
			print("    %s (%.0f, %.1f, %.0f) %.2f %s" % [e[3], e[1].x, e[1].y, e[1].z, e[2], e[4]])
	print("DIRIGIR_FIM física média %.2f ms por passo com %d carros no início" % [t_fis / ticks * 1000.0, corridas.size()])
	get_tree().quit()
