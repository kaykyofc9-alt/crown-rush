extends Node
## Buggy em morro de verdade no mapa: sobe uma rampa de 12–28° e desce de volta.
## Mede: quanto avançou, se bateu na encosta, distância entre o carro e o chão (flutuando ou
## enterrado) e a inclinação do carro comparada à do terreno.
## Uso: godot --path . res://tests/teste_carro.tscn [pasta_fotos]   (guarda e devolve perfil/config)
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var m: MatchController
var p: Actor
var falhas := 0
var _pasta := ""
var _guardados := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			_pasta = a
	for f in ARQS:
		_guardados[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.espera_restante = 99999.0
	m.set("aquecendo", false)
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	p = m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	var rampas := _achar_rampas(3)
	_ok(rampas.size() > 0, "achou morro para testar (%d)" % rampas.size())
	var k := 0
	for r in rampas:
		await _subir_descer(r, k)
		k += 1
	print("CARRO_FIM falhas=%d" % falhas)
	for f in ARQS:
		if _guardados[f] == null:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		else:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(_guardados[f])
	get_tree().quit(1 if falhas > 0 else 0)

func _ok(c: bool, t: String) -> void:
	print(("OK    " if c else "FALHA ") + t)
	if not c:
		falhas += 1

func _chao(x: float, z: float, ex: Array[RID] = []) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 600, z), Vector3(x, -50, z), Actor.LAYER_WORLD, ex)
	var h := m.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if h else -INF

## Rampas: [base, direção (subida), comprimento]. Só relevo (sem casa, árvore ou pedra no caminho).
func _achar_rampas(n: int) -> Array:
	var out := []
	var ilha = m.island
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for tent in 20000:
		var c := Vector3(rng.randf_range(-1100, 1100), 0, rng.randf_range(-1100, 1100))
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var ok := true
		var inc_min := 99.0
		var inc_max := 0.0
		var y0: float = ilha.height_at(c.x, c.z)
		if y0 < 3.0:
			continue
		for s in range(0, 36, 3):
			var p0: Vector3 = c + d * s
			var p1: Vector3 = c + d * (s + 3)
			var g: float = (ilha.height_at(p1.x, p1.z) - ilha.height_at(p0.x, p0.z)) / 3.0
			var lat: float = absf(ilha.height_at(p0.x + d.z * 1.5, p0.z - d.x * 1.5) - ilha.height_at(p0.x - d.z * 1.5, p0.z + d.x * 1.5)) / 3.0
			if lat > 0.2:
				ok = false
				break
			inc_min = minf(inc_min, g)
			inc_max = maxf(inc_max, g)
		if not ok or inc_min < 0.2 or inc_max > 0.55:
			continue
		# também um trecho plano de 12 m antes da rampa (para pegar velocidade)
		var plano := true
		for s in range(-12, 0, 3):
			var pp: Vector3 = c + d * s
			if absf(ilha.height_at(pp.x, pp.z) - y0) > 1.6:
				plano = false
		if not plano:
			continue
		var longe := true
		for o in out:
			if (o[0] as Vector3).distance_to(c) < 300.0:
				longe = false
		if longe:
			out.append([Vector3(c.x, y0, c.z), d, 36.0, rad_to_deg(atan(inc_min)), rad_to_deg(atan(inc_max))])
			if out.size() >= n:
				break
	return out

func _subir_descer(r: Array, k: int) -> void:
	var base: Vector3 = r[0]
	var d: Vector3 = r[1]
	var comp: float = r[2]
	var ini := base - d * 10.0
	m.island.preload_around(base + d * 15.0)
	for i in 40:
		m.island.update_streaming(base + d * 15.0)
		p.global_position = Vector3(ini.x, _chao(ini.x, ini.z) + 2.0, ini.z)
		p.velocity = Vector3.ZERO
		await get_tree().process_frame
	# relevo sem obstáculos na faixa da rampa (casa, árvore, pedra): física = relevo
	var limpo := true
	for s in range(-10, int(comp), 2):
		var q: Vector3 = base + d * s
		if absf(_chao(q.x, q.z) - m.island.height_at(q.x, q.z)) > 0.35:
			limpo = false
	if not limpo:
		print("  rampa %d: tem obstáculo, pulando" % k)
		return
	var v := Veiculo.new()
	v.arena = m
	m.add_child(v)
	v.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(ini.x, _chao(ini.x, ini.z) + 0.1, ini.z))
	await get_tree().physics_frame
	p.global_position = v.global_position + Vector3(2, 0, 0)
	v.entrar(p)
	m.rig.follow_actor(p)
	await _dirigir(v, d, 1.0, 7.0, "  rampa %d (%.0f–%.0f°) subindo" % [k, r[3], r[4]], base, comp, k)
	await _dirigir(v, d, -1.0, 5.0, "  rampa %d descendo de ré" % k, base, comp, k)
	v.sair(p)
	v.queue_free()
	await get_tree().physics_frame

func _dirigir(v: Veiculo, d: Vector3, acel: float, tempo: float, nome: String, base: Vector3, comp: float, k: int) -> void:
	var t := 0.0
	var bateu := 0
	var gap_max := 0.0
	var gap_soma := 0.0
	var n := 0
	var inc_err := 0.0
	var ini := v.global_position
	var foto := false
	while t < tempo:
		p.input.move = Vector2(0, acel)
		p.input.jump_held = false
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var s := (v.global_position - base).dot(d)
		if s < 1.0 or s > comp - 3.0:
			continue
		if v.get_slide_collision_count() > 0:
			for i in v.get_slide_collision_count():
				var nrm := v.get_slide_collision(i).get_normal()
				if nrm.y < 0.7:
					bateu += 1
		var gx := v.global_position
		var chao := _chao(gx.x, gx.z, [v.get_rid()])
		var gap := v._visual.global_position.y - chao
		gap_max = maxf(gap_max, absf(gap))
		gap_soma += absf(gap)
		n += 1
		# inclinação do carro (visual) x terreno na direção da rampa
		var fr := -v._visual.global_basis.z
		var inc_carro := rad_to_deg(asin(clampf(fr.y, -1, 1)))
		var a0 := gx - d * 1.2
		var a1 := gx + d * 1.2
		var inc_chao := rad_to_deg(atan((_chao(a1.x, a1.z, [v.get_rid()]) - _chao(a0.x, a0.z, [v.get_rid()])) / 2.4))
		inc_err = maxf(inc_err, absf(inc_carro - inc_chao))
		if not foto and _pasta != "" and s > comp * 0.4:
			foto = true
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/carro_%d_%s.png" % [_pasta, k, "sobe" if acel > 0 else "desce"])
	p.input.move = Vector2.ZERO
	var andou := (v.global_position - ini).dot(d) * signf(acel)
	print("   motorista=%s vel=%.1f no_chao=%s" % [v.motorista != null, v.velocidade, v._no_chao])
	print("%s: andou %.1f m, batidas na encosta %d, chão: média %.2f máx %.2f m, inclinação erro máx %.0f°" % [nome, andou, bateu, gap_soma / maxi(n, 1), gap_max, inc_err])
	if acel > 0:
		_ok(andou > comp * 0.8, nome + ": sobe o morro inteiro")
	else:
		_ok(andou > 8.0, nome + ": desce")
	_ok(bateu == 0, nome + ": não bate na encosta")
	_ok(gap_max < 0.35, nome + ": rodas no chão (sem flutuar nem enterrar)")
	_ok(inc_err < 9.0, nome + ": carro acompanha a inclinação do terreno")
