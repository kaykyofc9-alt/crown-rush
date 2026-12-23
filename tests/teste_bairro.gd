extends Node
## Bairro Hanami numa partida real: entra num sobrado, sobe a escada até a sacada, entra na
## loja de conveniência e mede o FPS girando a câmera no meio do bairro (e em Kyoto, para comparar).
## Uso: godot --path . res://tests/teste_bairro.tscn -- --sem-espera [pasta_fotos]

var m: MatchController
var p: Actor
var falhas := 0
var _pasta := ""
var info: Dictionary

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			_pasta = a
	var dat: Dictionary = FileAccess.open("res://maps/yamato/construcoes.dat", FileAccess.READ).get_var()
	info = dat.get("bairro", {})
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	# o teste leva vários minutos: a contagem da sala de espera não pode acabar no meio
	# (o jogador iria para a aeronave)
	m.espera_restante = 99999.0
	p = m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	p.health = p.max_health
	_ok(info.has("sobrado_moderno") and info.has("konbini"), "bairro registrado no mapa")
	if OS.get_environment("CR_SO_FPS") == "":
		await _teste_sobrado()
		await _teste_konbini()
	await _medir_fps("bairro", Vector3(60, 31.5, -95))
	await _medir_fps("kyoto", Vector3(m.island.village_info.filter(func(v): return v.id == "kyoto")[0].pos))
	print("BAIRRO_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas > 0 else 0)

func _ok(cond: bool, nome: String) -> void:
	print(("OK    " if cond else "FALHA ") + nome)
	if not cond:
		falhas += 1

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	if _pasta == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_pasta, nome])

## Carrega o lugar segurando o jogador parado lá (sem cair do céu nem levar dano de queda).
func _carregar(pos: Vector3, segurar := Vector3.INF) -> void:
	var alvo := pos if segurar == Vector3.INF else segurar
	m.island.preload_around(pos)
	for k in 40:
		m.island.update_streaming(pos)
		p.global_position = alvo + Vector3.UP * 0.4
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		await get_tree().process_frame
		if k > 12 and not m.island._content.construcoes.pending():
			break
	await get_tree().physics_frame

## Anda pelos pontos (coordenadas locais da casa); devolve a posição final.
var _trechos: Array = []   # por trecho: [velocidade horizontal média, subida, maior passo do visual num quadro]

func _caminhar(base: Vector3, giro: float, pontos: Array, limite := 6.0) -> Vector3:
	var b := Basis(Vector3.UP, giro)
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	_trechos.clear()
	for lp in pontos:
		var alvo: Vector3 = base + b * (lp as Vector3)
		var t := 0.0
		var ini := p.global_position
		var vis_max := 0.0
		var vis_ant := p.visual.global_position
		var ar_max := 0.0
		var sem_chao := 0
		var desce := 0.0
		var vy_max := 0.0
		var cam_ant: float = m.rig._pivot_y
		var cam_desce := 0.0
		var cam_vy := []
		while t < limite:
			var d := alvo - p.global_position
			d.y = 0.0
			if d.length() < 0.35:
				break
			p.yaw = atan2(-d.x, -d.z)
			m.rig.yaw = p.yaw
			p.input.move = Vector2(0, 1)
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			await get_tree().process_frame
			var vv := p.visual.global_position - vis_ant
			vis_ant = p.visual.global_position
			vis_max = maxf(vis_max, Vector2(vv.x, vv.z).length())
			if p.visual.rig:
				ar_max = maxf(ar_max, p.visual.rig._mx_ar)
			if not p.is_on_floor():
				sem_chao += 1
			desce += maxf(-vv.y, 0.0)
			var cy: float = m.rig._pivot_y
			cam_desce += maxf(cam_ant - cy, 0.0)
			cam_vy.append((cy - cam_ant) / maxf(get_process_delta_time(), 0.001))
			cam_ant = cy
			vy_max = maxf(vy_max, vv.y / maxf(get_process_delta_time(), 0.001))
			if OS.get_environment("CR_SERIE") != "" and _trechos.size() == 2:
				print("    S piv=%.3f pvy=%.2f dt=%.4f y=%.3f vis=%.3f deg=%.3f vy=%.2f chao=%s" % [m.rig._pivot_y, m.rig._pivot_vy, get_process_delta_time(), p.global_position.y, p.visual.global_position.y, p.visual._degrau, vv.y / maxf(get_process_delta_time(), 0.001), p.is_on_floor()])
				var sq := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.5 - p.global_basis.z * 0.3, p.global_position + Vector3.DOWN * 0.6 - p.global_basis.z * 0.3, 1)
				var hh := p.get_world_3d().direct_space_state.intersect_ray(sq)
				print("      chão à frente y=%s n=%s fn=%s" % [str(hh.get("position", Vector3.ZERO).y), str(hh.get("normal", Vector3.ZERO).snapped(Vector3.ONE*0.01)), str(p.get_floor_normal().snapped(Vector3.ONE*0.01))])
		if OS.get_environment("CR_DIAG") != "":
			for i in p.get_slide_collision_count():
				var col := p.get_slide_collision(i)
				var obj := col.get_collider()
				print("      bate em %s %s em %s n=%s" % [obj, (obj as Node).get_path() if obj is Node else "", str(_local(base, giro, col.get_position()).snapped(Vector3.ONE * 0.01)), str(col.get_normal().snapped(Vector3.ONE * 0.01))])
			print("    wp %s -> %s (%.1fs)" % [str(lp), str(_local(base, giro, p.global_position).snapped(Vector3.ONE * 0.01)), t])
		var dh := p.global_position - ini
		# oscilação da câmera: maior variação da velocidade vertical entre quadros vizinhos
		var cam_osc := 0.0
		for k in range(2, cam_vy.size()):
			cam_osc = maxf(cam_osc, absf(float(cam_vy[k]) - float(cam_vy[k - 1])))
		_trechos.append([Vector2(dh.x, dh.z).length() / maxf(t, 0.01), dh.y, vis_max, ar_max, sem_chao, desce, vy_max, cam_desce, cam_osc])
		p.input.move = Vector2.ZERO
	for k in 10:
		await get_tree().physics_frame
	m.controller.process_mode = Node.PROCESS_MODE_INHERIT
	return p.global_position

func _local(base: Vector3, giro: float, w: Vector3) -> Vector3:
	return Basis(Vector3.UP, giro).inverse() * (w - base)

func _teste_sobrado() -> void:
	var casas: Array = info.get("sobrado_moderno", [])
	var testadas := 0
	var subiu := 0
	for c in casas.slice(0, 1 if OS.get_environment("CR_DIAG") != "" else 4):
		var base: Vector3 = c[0]
		var giro: float = c[1]
		var b := Basis(Vector3.UP, giro)
		await _carregar(base, base + b * Vector3(3.25, 0.3, 9.6))
		p.global_position = base + b * Vector3(3.25, 0.3, 9.6)
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		await _esperar(0.3)
		if OS.get_environment("CR_PERFIL") != "" and testadas == 0:
			var sp := p.get_world_3d().direct_space_state
			var linha := ""
			for k in 40:
				var lz := 3.4 - k * 0.15
				var o := base + b * Vector3(3.45, 4.0, lz)
				var hh := sp.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + Vector3.DOWN * 6.0, 1))
				linha += "%.2f:%.3f(%s) " % [lz, float(hh.get("position", Vector3.ZERO).y) - base.y, str(hh.get("collider", null)).get_slice(":", 0)]
			print("PERFIL ", linha)
		var fim := await _caminhar(base, giro, [Vector3(3.25, 0, 6.2), Vector3(3.4, 0, 3.4),
			Vector3(3.45, 0, -2.7), Vector3(3.7, 0, -3.4), Vector3(1.0, 0, -3.3), Vector3(-2.2, 0, 2.6), Vector3(-2.2, 0, 5.0)])
		if testadas == 0 and _trechos.size() > 2:
			# trecho 1: chão do térreo; trecho 2: a escada inteira (sobe um andar)
			var plano: float = _trechos[1][0]
			var escada: float = _trechos[2][0]
			print("  velocidade: chão %.2f m/s, escada %.2f m/s (subiu %.2f m); maior passo do visual %.3f / %.3f m" % [plano, escada, _trechos[2][1], _trechos[1][2], _trechos[2][2]])
			_ok(escada < plano * 1.08 and _trechos[2][1] > 2.5, "na escada anda na mesma velocidade do chão (%.2f x %.2f m/s)" % [escada, plano])
			_ok(_trechos[2][2] < _trechos[1][2] * 1.6 + 0.01, "subida da escada sem arrancos no visual")
			var tr: Array = _trechos[2]
			print("  escada: pose de pulo máx %.2f, quadros sem chão %d, visual desceu %.3f m, subida máx %.2f m/s" % [tr[3], tr[4], tr[5], tr[6]])
			_ok(float(tr[3]) < 0.05, "na escada não entra a pose de pulo (%.2f)" % tr[3])
			print("  altura da câmera na escada: desceu %.3f m, maior tranco %.2f m/s entre quadros" % [tr[7], tr[8]])
			_ok(float(tr[7]) < 0.02 and float(tr[8]) < 1.0, "na escada a câmera sobe lisa (desce %.3f, tranco %.2f)" % [tr[7], tr[8]])
			_ok(float(tr[5]) < 0.03 and float(tr[6]) < 4.6, "na escada o corpo sobe liso, sem pulinhos (desce %.3f m, pico %.2f m/s)" % [tr[5], tr[6]])
		var l := _local(base, giro, fim)
		print("  sobrado %s: fim local=%s" % [str(base.snapped(Vector3.ONE * 0.1)), str(l.snapped(Vector3.ONE * 0.01))])
		testadas += 1
		if l.y > 3.0 and l.z > 4.4:
			subiu += 1
			if subiu == 1:
				await _foto("sobrado_sacada")
	_ok(testadas > 0 and subiu == testadas, "entra no sobrado, sobe a escada e chega à sacada (%d/%d)" % [subiu, testadas])

func _teste_konbini() -> void:
	var lojas: Array = info.get("konbini", [])
	var dentro := 0
	for c in lojas:
		var base: Vector3 = c[0]
		var giro: float = c[1]
		var b := Basis(Vector3.UP, giro)
		await _carregar(base, base + b * Vector3(4.6, 0.3, 9.0))
		p.global_position = base + b * Vector3(4.6, 0.3, 9.0)
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		await _esperar(0.3)
		var fim := await _caminhar(base, giro, [Vector3(4.6, 0, 6.0), Vector3(4.6, 0, 2.4), Vector3(1.6, 0, 0.95), Vector3(-3.5, 0, 0.95)])
		var l := _local(base, giro, fim)
		print("  konbini %s: fim local=%s" % [str(base.snapped(Vector3.ONE * 0.1)), str(l.snapped(Vector3.ONE * 0.01))])
		if l.x < -2.5 and absf(l.z - 0.95) < 0.6 and absf(l.y) < 0.5:
			dentro += 1
			if dentro == 1:
				await _foto("konbini_dentro")
	_ok(lojas.size() > 0 and dentro == lojas.size(), "entra na loja e anda no corredor (%d/%d)" % [dentro, lojas.size()])

func _medir_fps(nome: String, pos: Vector3) -> void:
	await _carregar(pos)
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	await _esperar(1.5)
	var t := 0.0
	var frames := 0
	var minimo := 999.0
	var draw := 0.0
	var prim := 0.0
	while t < 10.0:
		var dt := get_process_delta_time()
		await get_tree().process_frame
		t += dt
		frames += 1
		m.rig.yaw += dt * TAU / 10.0
		if t > 1.0:
			minimo = minf(minimo, Engine.get_frames_per_second())
		draw = maxf(draw, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prim = maxf(prim, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("FPS %s: média=%.0f mín=%.0f draw_máx=%d prim_máx=%d" % [nome, frames / t, minimo, draw, prim])
	# de onde vêm as chamadas de desenho (esconde um grupo por vez)
	var grupos := {"carros": m.island._content.carros, "vegetacao": m.island._content.vegetacao, "construcoes": m.island._content.construcoes}
	for g in grupos:
		var no: Node3D = grupos[g]
		no.visible = false
		for k in 6:
			await get_tree().process_frame
		print("  sem %s: draw=%d prim=%d" % [g, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		no.visible = true
	if OS.get_environment("CR_DIAG") != "":
		_contar_visiveis()
	for k in 6:
		await get_tree().process_frame
	print("  tudo: draw=%d prim=%d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	await _foto("fps_" + nome)

## Diagnóstico: geometria dentro do frustum agrupada pelo caminho (onde estão as chamadas).
func _contar_visiveis() -> void:
	var cam := get_viewport().get_camera_3d()
	var planos := cam.get_frustum()
	var grupos := {}
	var pilha: Array = [m]
	while not pilha.is_empty():
		var n: Node = pilha.pop_back()
		for f in n.get_children():
			pilha.append(f)
		if not (n is GeometryInstance3D) or not (n as Node3D).is_visible_in_tree():
			continue
		var gi := n as GeometryInstance3D
		var bb: AABB = gi.global_transform * gi.get_aabb()
		var dentro := true
		for pl in planos:
			var c := bb.get_center()
			var r := bb.size.length() * 0.5
			if pl.distance_to(c) > r:
				dentro = false
				break
		if not dentro:
			continue
		var d := cam.global_position.distance_to(bb.get_center())
		if gi.visibility_range_end > 0.0 and d > gi.visibility_range_end + bb.size.length() * 0.5:
			continue
		var cam_path := str(n.get_path()).split("/")
		var chave := "/".join(cam_path.slice(4, 7)) + " [" + n.get_class() + "]"
		var sup := 1
		var tri := 0
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
			var me: Mesh = (gi as MeshInstance3D).mesh
			sup = me.get_surface_count()
			tri = _tris(me)
			chave = str(n.name).left(6) + " " + chave
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh and (gi as MultiMeshInstance3D).multimesh.mesh:
			var mm: MultiMesh = (gi as MultiMeshInstance3D).multimesh
			sup = mm.mesh.get_surface_count()
			var vis := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			tri = _tris(mm.mesh) * vis
			chave = "%s(%d tri x%d) %s" % [str(n.name).left(14), _tris(mm.mesh), vis, chave]
		var sombra := gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not grupos.has(chave):
			grupos[chave] = [0, 0, 0, 0]
		grupos[chave][3] += tri
		grupos[chave][0] += 1
		grupos[chave][1] += sup
		grupos[chave][2] += sup if sombra else 0
	var ks := grupos.keys()
	ks.sort_custom(func(a, b): return grupos[a][3] > grupos[b][3])
	for k in ks.slice(0, 25):
		print("    vis %s nós=%d superfícies=%d com_sombra=%d tri=%d" % [k, grupos[k][0], grupos[k][1], grupos[k][2], grupos[k][3]])

func _tris(me: Mesh) -> int:
	var t := 0
	for i in me.get_surface_count():
		var a := me.surface_get_arrays(i)
		var ix = a[Mesh.ARRAY_INDEX]
		t += (ix.size() if ix != null and ix.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t
