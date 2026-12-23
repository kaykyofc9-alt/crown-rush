extends Node
## Auditoria das escadas com o jogador de verdade (física, degraus, salto automático).
## Cada lance de cada tipo de construção é subido e descido no centro e rente às duas
## bordas, andando e correndo. Mede: chegada, travadas (velocidade < 45% por 0,25 s),
## trancos de altura (subida > 0,22 m num tick), salto/escalada disparados no lance,
## tempo no ar na descida e velocidade média em relação à do chão plano.
## Uso: godot --path . res://tests/auditoria_escadas.tscn -- [tipo] [--detalhe]
var m: MatchController
const BASE := Vector3(0, 600, 0)
const TIPOS := ["biblioteca","escola","castelo","hospital","hotel","delegacia","bombeiros","prefeitura",
	"residencial","residencial_grande","arranha_ceu","casa_sunset","torre_neo","casa_tropical","chale_gelo",
	"casa_adobe","galpao_ferro","loja_crow","terminal_aero","lab_omega","vestiario_arena"]
var reprovados := 0
var casos := 0
var detalhe := false
var _vel_plano := {}

func _ready() -> void:
	var so := ""
	for a in OS.get_cmdline_user_args():
		if a == "--detalhe":
			detalhe = true
		elif not a.begins_with("--"):
			so = a
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.espera_restante = 999.0
	m.brains.clear()
	m.zone.set_process(false)
	m.zone.radius = 5000.0
	var solo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(200, 1, 200)
	cs.shape = bx
	solo.add_child(cs)
	add_child(solo)
	solo.global_position = BASE + Vector3(0, -0.5, 0)
	var p := m.player
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	# velocidade de referência no plano
	for correr in [false, true]:
		_vel_plano[correr] = await _medir_plano(p, correr)
	print("PLANO andar=%.2f correr=%.2f m/s" % [_vel_plano[false], _vel_plano[true]])
	for tipo in TIPOS:
		if so != "" and tipo != so:
			continue
		var cena: Node3D = load("res://scenes/buildings/%s.tscn" % tipo).instantiate()
		add_child(cena)
		cena.global_position = BASE + Vector3(0, 0.0, -40)
		for i in 3:
			await get_tree().physics_frame
		var lances: Array = cena.dados.escadas
		var k := 0
		for e in lances:
			for correr in [false, true]:
				for lado: float in [0.0, -1.0, 1.0]:
					await _lance(p, cena, tipo, k, e, correr, lado, true)
					await _lance(p, cena, tipo, k, e, correr, lado, false)
			k += 1
		cena.queue_free()
		await get_tree().physics_frame
	print("ESCADAS_FIM casos=%d reprovados=%d" % [casos, reprovados])
	get_tree().quit()

func _parar(a: Actor, pos: Vector3, yaw: float) -> void:
	a.health = a.max_health
	a.global_position = pos
	a.reset_physics_interpolation()
	a.velocity = Vector3.ZERO
	a.yaw = yaw
	a.input.move = Vector2.ZERO
	a.input.sprint = false
	a.input.jump_pressed = false
	a.input.jump_held = false
	for i in 12:
		await get_tree().physics_frame

func _medir_plano(a: Actor, correr: bool) -> float:
	await _parar(a, BASE + Vector3(-60, 0.05, 60), 0.0)
	var hz := Engine.physics_ticks_per_second
	var z0 := 0.0
	for i in hz * 2:
		a.input.move = Vector2(0, 1)
		a.input.sprint = correr
		a.yaw = 0.0
		await get_tree().physics_frame
		if i == hz:
			z0 = a.global_position.z
	return (z0 - a.global_position.z) / 1.0

func _lance(a: Actor, cena: Node3D, tipo: String, k: int, e: Dictionary, correr: bool, lado: float, subir: bool) -> void:
	var pa: Vector3 = cena.to_global(e.a)
	var pf: Vector3 = cena.to_global(e.fim)
	var d := Vector3(pf.x - pa.x, 0, pf.z - pa.z).normalized()
	var lat := Vector3(-d.z, 0, d.x) * lado * maxf(float(e.get("largura", 1.4)) * 0.5 - 0.42, 0.0)
	var ini := (pa - d * 1.2 if subir else pf + d * 0.8) + lat
	var fim := (pf + d * 0.8 if subir else pa - d * 1.2) + lat
	var dir := (fim - ini)
	dir.y = 0
	var yaw := atan2(-dir.x, -dir.z)
	await _parar(a, ini + Vector3.UP * 0.05, yaw)
	var hz := Engine.physics_ticks_per_second
	var comp := dir.length()
	var ref: float = _vel_plano[correr]
	var limite := int((comp / (ref * 0.45) + 1.0) * hz)
	var travadas := 0
	var lento := 0
	var tranco := 0.0
	var saltos := 0
	var no_ar := 0
	var y_ant := a.global_position.y
	var chegou := false
	var t := 0
	var pos_ant := a.global_position
	while t < limite:
		var falta := fim - a.global_position
		falta.y = 0
		if falta.dot(dir) <= 0.0:
			chegou = true
			break
		a.input.move = Vector2(0, 1)
		a.input.sprint = correr
		a.yaw = yaw
		await get_tree().physics_frame
		t += 1
		var p := a.global_position
		var vh := Vector2(p.x - pos_ant.x, p.z - pos_ant.z).length() * hz
		pos_ant = p
		if t > hz / 4:
			if vh < ref * 0.45:
				lento += 1
				if lento == hz / 4:
					travadas += 1
			else:
				lento = 0
		var dy := p.y - y_ant
		y_ant = p.y
		if subir:
			tranco = maxf(tranco, dy)
		if a.is_vaulting() or a.is_climbing():
			saltos += 1
		if not a.is_on_floor() and not a.is_vaulting():
			no_ar += 1
		if OS.has_environment("TRACE_ESC") and lado == 0.0 and not correr:
			print("T %s t=%d y=%.3f chao=%s vy=%.2f vh=%.2f" % ["S" if subir else "D", t, p.y - BASE.y, a.is_on_floor(), a.velocity.y, vh])
	var y_ok := absf(a.global_position.y - fim.y) < 0.25
	var tempo := float(t) / hz
	var vmed := comp / maxf(tempo, 0.001)
	var razao := vmed / ref
	var problemas: Array[String] = []
	if not chegou:
		problemas.append("não chegou (parou em %s)" % str(cena.to_local(a.global_position).snapped(Vector3.ONE * 0.01)))
	elif not y_ok:
		problemas.append("chegou no nível errado (y %.2f, esperado %.2f)" % [a.global_position.y - BASE.y, fim.y - BASE.y])
	if travadas > 0:
		problemas.append("travou %dx" % travadas)
	if tranco > 0.22:
		problemas.append("tranco %.2f m" % tranco)
	if saltos > 0:
		problemas.append("salto/escalada automático")
	if not subir and no_ar > hz * 0.35:
		problemas.append("no ar %.2f s" % (float(no_ar) / hz))
	if chegou and razao < 0.6:
		problemas.append("lento (%.0f%% da velocidade)" % (razao * 100.0))
	casos += 1
	var nome := "%s lance %d %s %s %s" % [tipo, k, "sobe" if subir else "desce", "correndo" if correr else "andando",
		["centro", "borda esq", "borda dir"][int(lado + 3) % 3 if lado != 0.0 else 0] if lado == 0.0 else ("borda esq" if lado < 0 else "borda dir")]
	if not problemas.is_empty():
		reprovados += 1
		print("REPROVADO %s: %s" % [nome, ", ".join(problemas)])
	elif detalhe:
		print("ok %s %.2fs %.0f%% tranco=%.2f" % [nome, tempo, razao * 100.0, tranco])
