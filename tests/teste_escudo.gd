extends Node
## Escudos energéticos e drone Crow Lift numa partida real: bloqueio por formato e lado,
## quebra e recarga, atirar desliga, granada bloqueada, drone sobe 25 m e abre o planador,
## drone destruído derruba com dano de queda, regras de exclusão (escudo × drone).
## Uso: godot --path . res://tests/teste_escudo.tscn [pasta_fotos]  (guarda e devolve perfil/config)
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
const ED := preload("res://scripts/data/escudo_dados.gd")
var m: MatchController
var p: Actor
var b: Actor
var falhas := 0
var _pasta := ""
var _guardados := {}
var arma: WeaponData
var base := Vector3(-330, 0, 430)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			_pasta = a
	for f in ARQS:
		_guardados[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	m.espera_restante = 99999.0
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.set("aquecendo", false)   # fora da sala de espera: dano vale
	p = m.player
	_por_no_chao(p, base)
	m.rig.follow_actor(p)
	b = m.actors[1] if m.actors[0] == p else m.actors[0]
	b.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE   # parado, mas atingível
	b.process_mode = Node.PROCESS_MODE_DISABLED   # alvo parado (sem IA)
	_por_no_chao(b, base + Vector3(0, 0, -10))
	arma = m._pick_weapon()
	while arma.projectile or arma.kind == WeaponData.Kind.SHOTGUN or arma.kind == WeaponData.Kind.MELEE:
		arma = m._pick_weapon()
	await _esperar(0.5)
	await _teste_formatos()
	await _teste_quebra()
	await _teste_atirar_desliga()
	await _teste_granada()
	await _teste_drone()
	print("ESCUDO_FIM falhas=%d" % falhas)
	for f in ARQS:
		if _guardados[f] == null:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		else:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(_guardados[f])
	get_tree().quit(1 if falhas > 0 else 0)

func _por_no_chao(a: Actor, pos: Vector3) -> void:
	a.state = Actor.State.GROUND
	a.visible = true
	a.collision_layer = Actor.LAYER_ACTORS
	a.global_position = Vector3(pos.x, m.island.height_at(pos.x, pos.z) + 0.05, pos.z)
	a.velocity = Vector3.ZERO
	a.health = a.max_health
	a.shield = 0.0

func _ok(c: bool, t: String) -> void:
	print(("OK    " if c else "FALHA ") + t)
	if not c:
		falhas += 1

func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _foto(nome: String) -> void:
	if _pasta == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_pasta, nome])

## Tiro do jogador (de "de") no peito do alvo. Devolve a vida perdida pelo alvo.
func _atirar(de: Vector3, alvo: Actor) -> float:
	var vida := alvo.health
	var olho := de + Vector3.UP * 1.5
	var dir := (alvo.global_position + Vector3.UP * 1.1 - olho).normalized()
	p._hitscan(arma, olho, dir, olho + dir * 0.3)
	return vida - alvo.health

func _dar_escudo(a: Actor) -> EscudoEnergia:
	if a.escudo == null:
		a.escudo = EscudoEnergia.new(a)
		a.add_child(a.escudo)
	a.escudo.energia = ED.ENERGIA_MAX
	a.escudo.integridade = 100.0
	a.escudo.bloqueado_ate = 0.0
	a.escudo._troca_ate = 0.0
	return a.escudo

func _virar(a: Actor, para: Vector3) -> void:
	var d := para - a.global_position
	a.yaw = atan2(-d.x, -d.z)
	a.rotation.y = a.yaw

func _teste_formatos() -> void:
	var e := _dar_escudo(b)
	var frente := b.global_position + Vector3(0, 0, 10)   # onde está o jogador
	var atras := b.global_position + Vector3(0, 0, -10)
	_virar(b, frente)
	_ok(_atirar(frente, b) > 0.0, "sem escudo: o tiro acerta o corpo")
	b.health = b.max_health
	for t in [ED.Tipo.GUARD, ED.Tipo.BASTION, ED.Tipo.DOME]:
		e.integridade = 100.0
		e._troca_ate = 0.0
		_ok(e.ligar(t), "%s liga" % ED.NOMES[t])
		_por_no_chao(p, frente)
		_virar(p, b.global_position)
		m.rig.yaw = p.yaw
		var antes := e.integridade
		var perdeu := _atirar(frente, b)
		_ok(perdeu == 0.0 and e.integridade < antes, "%s segura tiro de frente (integridade %.0f → %.0f)" % [ED.NOMES[t], antes, e.integridade])
		await _esperar(0.25)
		await _foto("escudo_%d" % t)
		b.health = b.max_health
		var perdeu_atras := _atirar(atras, b)
		if t == ED.Tipo.DOME:
			_ok(perdeu_atras == 0.0, "Dome segura tiro de trás")
		else:
			_ok(perdeu_atras > 0.0, "%s não protege as costas" % ED.NOMES[t])
		b.health = b.max_health
		e.desligar()
	_por_no_chao(p, frente)

func _teste_quebra() -> void:
	var e := _dar_escudo(b)
	var frente := p.global_position
	e.ligar(ED.Tipo.DOME)
	var tiros := 0
	while e.ligado() and tiros < 100:
		_atirar(frente, b)
		tiros += 1
	_ok(not e.ligado() and e.integridade <= 0.0, "Dome quebra depois de %d tiros (resistência %d)" % [tiros, ED.RESISTENCIA[ED.Tipo.DOME]])
	_ok(e.quebras == 1 and not e.pode_ligar(ED.Tipo.GUARD), "quebrado: não liga de novo antes da recarga")
	_ok(_atirar(frente, b) > 0.0, "quebrado: o tiro volta a acertar o corpo")
	b.health = b.max_health
	e.bloqueado_ate = 0.0
	e._troca_ate = 0.0
	e.integridade = 50.0
	_ok(e.pode_ligar(ED.Tipo.GUARD), "depois da recarga liga de novo")
	e.energia = 10.0
	_ok(not e.pode_ligar(ED.Tipo.GUARD), "energia abaixo de %d não liga" % ED.ENERGIA_MIN_ATIVAR)
	# consumo e recarga no jogador (o bot desligaria o escudo fora de combate pela IA)
	var ep := _dar_escudo(p)
	ep.energia = 20.0
	ep.ligar(ED.Tipo.DOME)
	await _esperar(1.0)
	_ok(ep.energia < 20.0 - ED.CONSUMO[ED.Tipo.DOME] * 0.7, "ligado gasta energia (%.1f)" % ep.energia)
	await _esperar(1.0)
	_ok(not ep.ligado(), "sem energia desliga sozinho")
	var en := ep.energia
	await _esperar(2.8)
	_ok(ep.energia > en + 5.0, "energia recarrega depois de 2 s (%.1f → %.1f)" % [en, ep.energia])

func _teste_atirar_desliga() -> void:
	var e := _dar_escudo(p)
	_ok(e.ligar(ED.Tipo.GUARD), "jogador liga Guard")
	var w := WeaponInstance.new(arma)
	w.mag = 5
	p.input.aim_origin = p.eye_position()
	p.input.aim_dir = -p.global_basis.z
	p._fire(w)
	_ok(not e.ligado(), "atirar desliga o escudo")
	# não dá para usar drone com escudo, nem escudo com drone
	p.drone = DroneElevacao.new(p)
	p.add_child(p.drone)
	p.inventory.drone_slot = 0
	e._troca_ate = 0.0
	e.ligar(ED.Tipo.DOME)
	_ok(p.drone.impedimento() == "desligue o escudo", "com escudo ligado o drone não sobe")
	e.desligar()

func _teste_granada() -> void:
	var e := _dar_escudo(b)
	e.ligar(ED.Tipo.DOME)
	b.health = b.max_health
	var g := Granada.lancar(m, p, b.global_position + Vector3(0, 0.4, 2.2), Vector3(0, -1, 0))
	await _esperar(Granada.PAVIO + 0.5)
	_ok(b.health == b.max_health, "Dome segura a explosão da granada (integridade %.0f)" % e.integridade)
	e.desligar()
	b.health = b.max_health
	Granada.lancar(m, p, b.global_position + Vector3(0, 0.4, 2.2), Vector3(0, -1, 0))
	await _esperar(Granada.PAVIO + 0.5)
	_ok(b.health < b.max_health, "sem escudo a granada fere (%.0f, vivo=%s)" % [b.health, b.alive])
	b.health = b.max_health

func _teste_drone() -> void:
	_por_no_chao(p, base + Vector3(20, 0, 0))
	await _esperar(0.3)
	var y0 := p.global_position.y
	p.drone.recarga_ate = 0.0
	_ok(p.usar_drone(), "drone ativa")
	var ymax := y0
	var foto := false
	var p0 := p.global_position
	var frente := -p.global_basis.z
	var direita := p.global_basis.x
	var p1 := Vector3.INF
	for i in 400:
		await get_tree().physics_frame
		# primeira metade sem tocar no analógico; depois, todo para a direita
		if p1 == Vector3.INF and p.global_position.y > y0 + 11.0:
			p1 = p.global_position
			_ok((p1 - p0).dot(frente) > 2.5, "sobe indo para a frente sozinho (%.1f m)" % (p1 - p0).dot(frente))
		if p1 != Vector3.INF:
			p.input.move = Vector2(1, 0)
		ymax = maxf(ymax, p.global_position.y)
		if not foto and p.global_position.y > y0 + 8.0:
			foto = true
			await _foto("drone_subindo")
		if not p.drone.ativo():
			break
	_ok(absf(ymax - y0 - ED.DRONE_ALTURA) < 1.5, "drone sobe %.1f m (alvo %d)" % [ymax - y0, ED.DRONE_ALTURA])
	p.input.move = Vector2.ZERO
	_ok(p1 != Vector3.INF and (p.global_position - p1).dot(direita) > 5.0, "o analógico dirige o drone (%.1f m para a direita)" % (p.global_position - p1).dot(direita))
	_ok(p.visual.drone == 0.0, "soltou a alça no topo")
	_ok(p.state == Actor.State.PARACHUTE, "no topo abre o planador (estado %d)" % p.state)
	_ok(p.drone.recarga_restante() > ED.DRONE_RECARGA - 5.0, "recarga de %d s começou" % ED.DRONE_RECARGA)
	_ok(not p.usar_drone(), "em recarga não usa")
	# volta ao chão e testa destruição no meio da subida
	_por_no_chao(p, base + Vector3(20, 0, 0))
	await _esperar(0.3)
	p.drone.recarga_ate = 0.0
	p.health = p.max_health
	p.usar_drone()
	await _esperar(ED.DRONE_ATIVACAO + 1.8)
	var altura := p.global_position.y - y0
	# tiro do bot derruba o drone (vida 100)
	var bar := EscudoEnergia.interceptar(p.drone._modelo.global_position + Vector3(0, 0, 15), p.drone._modelo.global_position, b)
	_ok(not bar.is_empty() and bar.alvo == p.drone, "o drone é atingível por tiro")
	p.drone.absorver(ED.DRONE_VIDA + 1.0, p.drone._modelo.global_position, b)
	_ok(not p.drone.ativo() and p.state == Actor.State.GROUND, "drone destruído a %.0f m: cai" % altura)
	for i in 400:
		await get_tree().physics_frame
		if p.is_on_floor():
			break
	var chao0 := p.global_position
	await _esperar(0.2)
	_ok(p.health < p.max_health, "queda depois do drone destruído dá dano (%.0f de %.0f)" % [p.health, p.max_health])
	_ok(p.alive and p.rolando(), "caiu de muito alto: rola no chão")
	await _foto("rolando")
	await _esperar(1.0)
	_ok(not p.rolando() and p.visual.rolar < 0.0, "levantou do rolamento e devolveu o controle (andou %.1f m)" % chao0.distance_to(p.global_position))
	# pulo baixo não rola
	p.health = p.max_health
	p.global_position.y += 3.0
	p._peak_y = p.global_position.y
	await _esperar(0.9)
	_ok(p.is_on_floor() and not p.rolando(), "queda de 3 m não rola")
