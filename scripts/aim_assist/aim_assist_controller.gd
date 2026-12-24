class_name AimAssistController
extends RefCounted
## Assistência de mira do jogador local (nunca roda para bots). A mira gruda no PEITO de quem
## o jogador já está mirando e atira, segurando o coice da arma; puxar para cima solta do peito
## e a mira fica onde ele a pôs. Mexe só no giro da câmera: bala, dispersão, dano e hitbox são
## os mesmos.

const CFG: AimAssistConfig = preload("res://resources/aim_assist/geral.tres")
enum Modo { PADRAO, PRECISAO, DESLIGADA }

var seletor := AimTargetSelector.new(CFG)
var puxada := AimBreakout.new()
var forca := 0.0                 # depois de arma, mira, distância e modo (0..1)
var resistencia := Vector2.ONE   # multiplicador de sensibilidade em uso
var correcao := Vector2.ZERO     # graus somados neste quadro (lado, altura)
var na_cabeca := false           # o jogador está mirando acima do pescoço por conta própria
var custo_us := 0
var _entrada := 0.0
var _atirava := false
var _alvo_ant: Actor
var _dir_ant := Vector2.ZERO
var _giro := Vector2.ZERO        # velocidade angular do alvo, suavizada
var _recuo := 0.0                # recuo ainda não compensado (graus)
var _preso := 0.0                # parte da puxada que a mira grudada segurou: devolvida ao soltar
var _passou_t := 0.0             # tempo parado acima da cabeça
var _movido := 0.0

func modo(toque: bool) -> int:
	return Settings.assist_toque if toque else Settings.assist_mouse

## A arma subiu a mira sozinha (não foi o jogador).
func registrar_recuo(graus: float) -> void:
	_recuo = minf(_recuo + graus, 12.0)

func desligar() -> void:
	seletor.soltar()
	puxada.zerar()
	_entrada = 0.0
	forca = 0.0
	resistencia = Vector2.ONE
	correcao = Vector2.ZERO
	na_cabeca = false
	_alvo_ant = null
	_atirava = false
	_recuo = 0.0
	_movido = 0.0
	_preso = 0.0
	_passou_t = 0.0

## Estados em que não há assistência nenhuma.
func _pode(eu: Actor, w: WeaponInstance) -> bool:
	if w == null or w.is_melee() or w.data.kind == WeaponData.Kind.SNIPER:
		return false
	return eu.alive and eu.state == Actor.State.GROUND and eu.veiculo == null and not eu.agua.molhado() \
		and not (eu.drone != null and eu.drone.ativo()) and not (eu.escudo != null and eu.escudo.ligado()) \
		and eu.using_item() == "" and not eu.is_vaulting() and not eu.maos_ocupadas() and not eu.modo_construir

## dx/dy: graus pedidos pelo jogador (dx > 0 direita, dy > 0 baixo). Devolve o giro final.
func aplicar(dx: float, dy: float, dt: float, eu: Actor, rig: CameraRig, arena: Node, atirando: bool, toque: bool) -> Vector2:
	var t0 := Time.get_ticks_usec()
	var r := _aplicar(dx, dy, dt, eu, rig, arena, atirando, toque)
	custo_us = Time.get_ticks_usec() - t0
	return r

func _aplicar(dx: float, dy: float, dt: float, eu: Actor, rig: CameraRig, arena: Node, atirando: bool, toque: bool) -> Vector2:
	var pedido := Vector2(dx, dy)
	var w := eu.inventory.held()
	var qual := modo(toque)
	if qual == Modo.DESLIGADA or dt <= 0.0 or rig.olho_livre or not _pode(eu, w):
		desligar()
		return pedido
	var p := CFG.perfil(w.data.kind)
	var mult := CFG.multiplicador_mira(eu.aiming, rig.zoom) * (CFG.modo_padrao if qual == Modo.PADRAO else CFG.modo_precisao) * (1.0 if toque else CFG.fator_mouse)
	if p == null or p.proibida or mult <= 0.0:
		desligar()
		return pedido
	# o recuo que o jogador já puxou de volta deixa de contar; o resto some devagar sem atirar
	if dy > 0.0:
		_recuo = maxf(_recuo - dy * resistencia.y, 0.0)
	if not atirando:
		_recuo = move_toward(_recuo, 0.0, dt * 20.0)
	# nova intenção depois de um abate: soltou o gatilho ou mexeu a mira de propósito
	_movido = maxf(_movido * exp(-dt / 0.3) + pedido.length(), 0.0)
	if seletor.esperando_intencao and (not atirando or _movido > 2.5):
		seletor.esperando_intencao = false
	var cam := rig.camera.global_position
	var frente := rig.aim_forward_base()
	seletor.atualizar(dt, eu, arena, cam, frente, p, pedido)
	var alvo := seletor.alvo
	if alvo != _alvo_ant:
		if alvo == null or _alvo_ant == null:
			puxada.zerar()          # trocar de alvo no meio da puxada não a cancela
		_alvo_ant = alvo
		_entrada = 0.0
		_giro = Vector2.ZERO
		_dir_ant = Vector2.INF
		_preso = 0.0
		_passou_t = 0.0
		na_cabeca = false
	if alvo == null:
		forca = 0.0
		resistencia = resistencia.move_toward(Vector2.ONE, dt / CFG.saida)
		correcao = Vector2.ZERO
		_atirava = atirando
		return pedido * resistencia

	# --- geometria: erro angular até o peito e altura da cabeça, em graus
	var peito := alvo.ponto_peito()
	var para := peito - cam
	var dist := maxf(para.length(), 0.5)
	var quer := Vector2(rad_to_deg(atan2(-para.x, -para.z)), rad_to_deg(asin(clampf(para.y / dist, -1.0, 1.0))))
	var erro := Vector2(wrapf(quer.x - rad_to_deg(rig.yaw), -180.0, 180.0), quer.y - rad_to_deg(rig.pitch))
	var grau := rad_to_deg(1.0 / dist)                      # graus por metro nesta distância
	var pescoco := (alvo.head_line() * (1.0 - CFG.altura_peito)) * grau    # do peito ao pescoço
	var acima := rad_to_deg(rig.pitch) - quer.y             # mira acima do peito (graus)
	var alcance := minf(p.alcance, CFG.alcance_maximo)
	var longe := clampf(inverse_lerp(alcance, alcance * CFG.alcance_cheio, eu.global_position.distance_to(alvo.global_position)), 0.0, 1.0)
	forca = p.intensidade * mult * longe

	# --- intenção do jogador (antes da resistência)
	var escala := clampf(CFG.distancia_base / dist, 0.25, 1.6)
	if eu.aiming:
		escala *= rig.escala_sens_mira()        # com zoom o mesmo arrasto rende menos graus
	puxada.atualizar(dt, -dy, -dx, erro.x, CFG.toque_inicio if toque else CFG.mouse_inicio, CFG.toque_fim if toque else CFG.mouse_fim, escala, CFG)
	if atirando and not _atirava and acima > pescoco * 0.75:
		na_cabeca = true                # já mirava na cabeça: não puxa para baixo
	elif puxada.fator > 0.6 and acima - _recuo > pescoco * 0.6:
		na_cabeca = true                # chegou lá puxando: fica com ele
	elif acima < pescoco * 0.35 and puxada.fator < 0.2:
		na_cabeca = false
	# passou por cima da cabeça e parou de puxar: gruda de novo no peito
	if na_cabeca and dy >= -0.02 and acima - _recuo > pescoco + (CFG.altura_cabeca + 0.08) * grau:
		_passou_t += dt
		if _passou_t > CFG.passou_volta:
			na_cabeca = false
			puxada.zerar()
	else:
		_passou_t = 0.0
	if not atirando and _atirava:
		na_cabeca = false
	_atirava = atirando
	var solto := 1.0 if na_cabeca else puxada.fator

	# --- resistência perto do tronco (nunca trava, nunca muda o que está salvo)
	var perto := 1.0 - smoothstep(0.35 * grau, 0.35 * grau + 1.6, Vector2(erro.x, maxf(absf(acima) - pescoco * 0.5, 0.0)).length())
	var mais := CFG.atirando_mais if atirando else 0.0
	var segura := perto * forca / maxf(p.intensidade, 0.01) * (1.0 - puxada.fuga)
	resistencia.x = maxf(lerpf(1.0, CFG.sens_lado - mais, segura), CFG.sens_minima)
	resistencia.y = maxf(lerpf(1.0, CFG.sens_altura - mais, segura * (1.0 - solto)), CFG.sens_minima)

	# --- atração, só atirando
	_entrada = move_toward(_entrada, 1.0 if atirando else 0.0, dt / (CFG.entrada if atirando else CFG.saida))
	var ang := Vector2(quer.x, quer.y)
	if _dir_ant != Vector2.INF:
		var v := Vector2(wrapf(ang.x - _dir_ant.x, -180.0, 180.0), ang.y - _dir_ant.y) / dt
		_giro = _giro.lerp(v.limit_length(90.0), 1.0 - exp(-dt * 14.0))
	_dir_ant = ang
	correcao = Vector2.ZERO
	var k := _entrada * forca * (1.0 - puxada.fuga)
	if k > 0.001:
		var ex := signf(erro.x) * maxf(absf(erro.x) - CFG.folga_lado * grau, 0.0)
		var ey := signf(erro.y) * maxf(absf(erro.y) - CFG.folga_altura * grau, 0.0)
		correcao.x = ex * (1.0 - exp(-CFG.velocidade * CFG.horizontal * k * dt))
		correcao.y = ey * (1.0 - exp(-CFG.velocidade * CFG.vertical * k * (1.0 - solto) * dt))
		# acompanha só parte do deslocamento do alvo; o resto é do jogador
		var segue := CFG.acompanhar * k
		correcao.x += _giro.x * segue * dt
		correcao.y += _giro.y * segue * dt
		# o coice não tira a mira de onde ela está: no peito ou onde o jogador a pôs
		var coice := _recuo * (1.0 - exp(-CFG.segurar_recuo * k * dt))
		_recuo -= coice
		if solto > 0.0:
			correcao.y -= coice * solto    # grudada no peito, a atração já desfaz a subida
		correcao = correcao.limit_length(CFG.graus_por_segundo * dt)
	var sobe := -dy * resistencia.y
	if dy < 0.0 and atirando:
		# o que a mira grudada segurou da puxada volta quando ela solta: puxar 2° sobe 2°
		_preso += -dy - sobe + maxf(-correcao.y, 0.0) * (1.0 - solto)
		_preso = minf(_preso, puxada.arrasto)
		var devolve := _preso * solto
		_preso -= devolve
		sobe += devolve
	elif puxada.fator < 0.05:
		_preso = 0.0
	if sobe > 0.0 and atirando:
		sobe = _atrito(sobe, acima - _recuo, pescoco + 0.06 * grau, pescoco + CFG.altura_cabeca * grau, lerpf(1.0, CFG.atrito_cabeca, minf(forca * 1.25, 1.0) * (1.0 - puxada.fuga)))
	return Vector2(dx * resistencia.x - correcao.x, -sobe - correcao.y)

## Movimento para cima passando pela faixa da cabeça (ini..fim, em graus acima do peito): dentro
## dela rende só "taxa". Conta por trechos, igual com um puxão num quadro só ou em vários.
func _atrito(sobe: float, de: float, ini: float, fim: float, taxa: float) -> float:
	if de >= fim:
		return sobe
	var livre := maxf(ini - de, 0.0)
	if sobe <= livre:
		return sobe
	var faixa := fim - maxf(de, ini)
	var dentro := minf((sobe - livre) * taxa, faixa)
	return livre + dentro + maxf(sobe - livre - faixa / taxa, 0.0)
