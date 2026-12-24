extends Node
## Escadas das casas e prédios do mapa (as que não estão em auditoria_escadas): acha as rampas
## em construcoes.dat e sobe/desce com o jogador de verdade, no centro e perto das bordas.
## Uso: godot --headless --fixed-fps 60 --path . res://tests/teste_escadas_mapa.tscn -- [--por_tipo=2] [--parte=1/2] [--rapido] [--lista=arquivo.dat]
var m: MatchController
var p: Actor
var falhas := 0
var casos := 0

func _ready() -> void:
	var por_tipo := 2
	var parte := Vector2i(1, 1)
	var lista := "res://maps/yamato/construcoes.dat"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--por_tipo="):
			por_tipo = int(a.split("=")[1])
		elif a.begins_with("--parte="):
			parte = Vector2i(int(a.split("=")[1].split("/")[0]), int(a.split("/")[1]))
		elif a.begins_with("--lista="):
			lista = a.split("=")[1]
	var tipos := {}
	var cols: Dictionary = FileAccess.open(lista, FileAccess.READ).get_var().colisoes
	for t in cols:
		var a: PackedFloat32Array = cols[t]
		for i in range(0, a.size(), 15):
			var b := Basis(Vector3(a[i], a[i + 1], a[i + 2]), Vector3(a[i + 3], a[i + 4], a[i + 5]), Vector3(a[i + 6], a[i + 7], a[i + 8]))
			var tam := Vector3(a[i + 12], a[i + 13], a[i + 14])
			if b.y.y > 0.93 or b.y.y < 0.75 or tam.x < 0.7 or tam.z < 1.5 or tam.y > 0.5:
				continue
			var c := Vector3(a[i + 9], a[i + 10], a[i + 11]) + b.y * tam.y * 0.5
			var u := b.z * tam.z * 0.5
			var baixo := c - u if u.y > 0.0 else c + u
			var alto := c + u if u.y > 0.0 else c - u
			var ch := "%.2f m larg, %.1f m alt" % [tam.x, alto.y - baixo.y]
			if not tipos.has(ch):
				tipos[ch] = []
			tipos[ch].append([baixo, alto, tam.x])
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.espera_restante = 99999.0
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.brains.clear()
	p = m.player
	for a in m.actors:
		if a != p:
			a.process_mode = Node.PROCESS_MODE_DISABLED
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	var k := 0
	for ch: String in tipos:
		var l: Array = tipos[ch]
		var ruins := 0
		var n := 0
		for j in mini(por_tipo, l.size()):
			k += 1
			if k % parte.y != parte.x % parte.y:
				continue
			var e: Array = l[j * l.size() / mini(por_tipo, l.size())]
			await _carregar(e[0])
			var folga: float = maxf(float(e[2]) * 0.5 - 0.62, 0.0)
			var lista_casos := [[true, false, 0.0], [true, true, 0.0], [true, false, folga], [true, false, -folga], [false, false, 0.0], [false, true, 0.0]]
			if "--rapido" in OS.get_cmdline_user_args():
				lista_casos = [[true, true, 0.0]]
			for caso: Array in lista_casos:
				n += 1
				casos += 1
				var r := await _lance(e, caso[0], caso[1], caso[2])
				if r != "":
					ruins += 1
					falhas += 1
					print("FALHA %s em %s: %s %s lado %.2f: %s" % [ch, str((e[0] as Vector3).snapped(Vector3.ONE * 0.1)), "sobe" if caso[0] else "desce", "correndo" if caso[1] else "andando", caso[2], r])
		if n > 0:
			print("ESCADA %s: %d no mapa, %d testes, %d falhas" % [ch, l.size(), n, ruins])
	print("ESCADAS_MAPA_FIM casos=%d falhas=%d" % [casos, falhas])
	get_tree().quit(1 if falhas > 0 else 0)

func _carregar(pos: Vector3) -> void:
	m.island.preload_around(pos)
	for k in 60:
		m.island.update_streaming(pos)
		p.global_position = pos + Vector3.UP * 0.4
		p.velocity = Vector3.ZERO
		await get_tree().process_frame
		if k > 12 and not m.island._content.construcoes.pending():
			break

func _lance(e: Array, subir: bool, correr: bool, lado: float) -> String:
	var a: Vector3 = e[0] if subir else e[1]
	var b: Vector3 = e[1] if subir else e[0]
	var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var lat := Vector3(-d.z, 0, d.x) * lado
	var yaw := atan2(-d.x, -d.z)
	p.health = p.max_health
	p.input.move = Vector2.ZERO
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.global_position = a - d * 0.55 + lat + Vector3.UP * 0.1
	p.reset_physics_interpolation()
	for i in 10:
		await get_tree().physics_frame
	var comp := Vector2(b.x - a.x, b.z - a.z).length()
	var limite := int((comp / (2.9 if correr else 1.9) + 0.7) * Engine.physics_ticks_per_second)
	var no_ar := 0
	for i in limite:
		p.input.move = Vector2(0, 1)
		p.input.sprint = correr
		p.yaw = yaw
		await get_tree().physics_frame
		if not p.is_on_floor():
			no_ar += 1
		if p.is_vaulting():
			p.input.move = Vector2.ZERO
			return "pulou no meio da escada"
		if (p.global_position - b).dot(d) > -0.1:
			p.input.move = Vector2.ZERO
			if absf(p.global_position.y - b.y) > 0.45:
				return "chegou na altura errada (%.2f)" % (p.global_position.y - b.y)
			return "" if no_ar < 25 else "%d quadros no ar" % no_ar
	p.input.move = Vector2.ZERO
	return "não chegou: parou a %.1f m do fim, subiu %.1f de %.1f m" % [(b - p.global_position).dot(d), p.global_position.y - a.y, b.y - a.y]
