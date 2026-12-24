class_name SwimmingController
extends RefCounted
## Uma pessoa e a água: em que estado está, como nada, quanto fôlego tem. Jogador e bots usam
## o mesmo código. Não sabe nada de efeitos nem de som: só emite sinais (ver WaterInteraction).

signal water_entered(corpo: WaterBody, velocidade: Vector3)
signal water_exited
signal swimming_started
signal diving_started
signal surfaced

enum Estado { DRY, SHALLOW_WATER, WADING, SWIMMING, FLOATING, DIVING, UNDERWATER, DROWNING, EXITING_WATER }

var dono: Actor
var cfg: WaterConfig
var folego: OxygenController
var estado := Estado.DRY
var corpo: WaterBody                  # região onde está (null = seco)
var superficie := -INF                # altura da água aqui
var imersao := 0.0                    # quanto do corpo está dentro d'água (m)
var profundidade := 0.0               # da superfície até o chão
var nadando := false
var mergulhado := false               # quer ficar embaixo (não é puxado para cima)
var _seco_t := 99.0                   # segundos desde que saiu da água
var _estava_molhado := false
var _chao_t := 0.0
var _chao_y := -INF
var _salto_t := 0.0                   # pulando para fora: a flutuação não puxa de volta
var _sobe_t := 0.0

func _init(p_dono: Actor, p_cfg: WaterConfig) -> void:
	dono = p_dono
	cfg = p_cfg
	folego = OxygenController.new(cfg)

## Dentro d'água para as regras de equipamento (vale em qualquer profundidade).
func molhado() -> bool:
	return corpo != null or _seco_t < cfg.espera_sair

func na_agua() -> bool:
	return corpo != null

func cabeca_submersa() -> bool:
	return folego.submerso

func reiniciar() -> void:
	_parar_nado()
	estado = Estado.DRY
	corpo = null
	superficie = -INF
	imersao = 0.0
	_seco_t = 99.0
	_estava_molhado = false
	folego.reiniciar()

## Chamado pelo Actor em todo passo de física, antes do movimento (também ao volante).
var _folga := 0.0
func atualizar(delta: float) -> void:
	var m := WaterManager.atual
	if m == null or not is_instance_valid(m):
		return
	# bot em terra, seco e com o fôlego cheio: basta conferir de vez em quando
	if not dono.is_player and corpo == null and _seco_t > 1.0 and folego.cheio():
		_folga += delta
		if _folga < 0.15:
			return
		delta = _folga
	_folga = 0.0
	var pos := dono.global_position
	_salto_t -= delta
	# em terra alta nem consulta
	var y := -INF
	if pos.y < m.nivel_max + 0.2:
		y = m.amostrar(pos.x, pos.z)
	var imm := y - pos.y if y > -INF else 0.0
	var dentro := imm > (0.0 if corpo != null else 0.05)
	if dentro:
		superficie = y
		imersao = imm
		var c := m.amostra_corpo
		_terreno = m.amostra_chao
		_medir_chao(delta, pos)
		if corpo == null:
			corpo = c
			_entrou(imm)
		corpo = c
		_seco_t = 0.0
	else:
		if corpo != null:
			corpo = null
			imersao = 0.0
			superficie = -INF
			_parar_nado()
			water_exited.emit()
		_seco_t += delta
	var com_agua := molhado()
	if com_agua != _estava_molhado:
		_estava_molhado = com_agua
		if com_agua:
			dono._guardar_na_agua()
		else:
			dono._sacar_fora_da_agua()
	_decidir_nado()
	var antes := folego.submerso
	var boca := pos.y + _altura_boca()
	# margem: a boca bem na linha d'água não fica piscando entre respirar e não respirar
	var limite := -0.03 if antes else 0.06
	if nadando and not mergulhado:
		limite = 0.3      # boiando: o balanço da onda não tapa a boca
	var sub := corpo != null and superficie - boca > limite
	if sub and not antes:
		diving_started.emit()
	elif antes and not sub:
		surfaced.emit()
	var dano := folego.atualizar(delta, sub)
	_classificar()
	if dano > 0.0:
		dono.take_damage(dano, null, false, "Afogamento", true)

var _terreno := 0.0
## Fora da água na conta deste passo, mas o movimento acabou de levar para dentro dela.
func acabou_de_entrar() -> bool:
	var m := WaterManager.atual
	var p := dono.global_position
	return corpo == null and m != null and p.y < m.nivel_max and m.superficie(p.x, p.z) - p.y > 0.05

func _altura_boca() -> float:
	if dono.veiculo:
		return 0.95
	if nadando:
		return cfg.boca
	match dono.stance:
		Actor.Stance.CROUCH:
			return 0.95
		Actor.Stance.PRONE:
			return 0.4
	return cfg.boca

var _raio: PhysicsRayQueryParameters3D
func _medir_chao(delta: float, pos: Vector3) -> void:
	_chao_t -= delta
	if _chao_t > 0.0:
		profundidade = superficie - _chao_y
		return
	_chao_t = 0.1
	var de := Vector3(pos.x, pos.y + 0.9, pos.z)
	if _raio == null:
		_raio = PhysicsRayQueryParameters3D.create(de, de, Actor.LAYER_WORLD, [dono.get_rid()])
		_chao_t = randf() * 0.1      # espalha as sondagens entre os quadros
	_raio.from = de
	_raio.to = de + Vector3.DOWN * 7.0
	var h := dono.get_world_3d().direct_space_state.intersect_ray(_raio)
	_chao_y = h.position.y if h else pos.y - 7.0
	profundidade = superficie - _chao_y

func _entrou(imm: float) -> void:
	var v := dono.velocity
	# a água amortece a queda: funda, não machuca; rasa, tira parte da altura
	if profundidade >= cfg.comeca_nadar:
		dono._peak_y = dono.global_position.y
	else:
		dono._peak_y = maxf(dono._peak_y - profundidade * 3.0, dono.global_position.y)
	water_entered.emit(corpo, v)
	if imm > 0.35 and dono.stance == Actor.Stance.PRONE:
		dono._set_stance(Actor.Stance.STAND)

func _decidir_nado() -> void:
	if corpo == null or dono.veiculo or dono.state != Actor.State.GROUND or not dono.alive:
		if nadando:
			_parar_nado()
		return
	if not nadando:
		if imersao > 0.5 and dono.stance != Actor.Stance.STAND:
			dono._set_stance(Actor.Stance.STAND)
		if imersao > cfg.comeca_nadar and profundidade > cfg.comeca_nadar and dono._vault_t < 0.0:
			nadando = true
			mergulhado = false
			dono._comecar_nado()
			swimming_started.emit()
	elif profundidade < cfg.volta_a_andar and _salto_t <= 0.0:
		_parar_nado()

func _parar_nado() -> void:
	if not nadando:
		return
	nadando = false
	mergulhado = false
	dono._terminar_nado()

func _classificar() -> void:
	if corpo == null:
		estado = Estado.EXITING_WATER if molhado() else Estado.DRY
	elif folego.afogando:
		estado = Estado.DROWNING
	elif nadando:
		if folego.submerso:
			estado = Estado.DIVING if dono.velocity.y < -0.8 else Estado.UNDERWATER
		else:
			estado = Estado.SWIMMING if Vector2(dono.velocity.x, dono.velocity.z).length() > 0.6 else Estado.FLOATING
	else:
		estado = Estado.SHALLOW_WATER if imersao < cfg.ate_joelho else Estado.WADING

## Multiplicador da velocidade andando na água.
func mult_andar() -> float:
	if corpo == null:
		return 1.0
	var p := corpo.perfil
	return 1.0 - lerpf(p.resistencia_rasa, p.resistencia_funda, smoothstep(cfg.ate_joelho * 0.6, cfg.volta_a_andar, imersao))

func pode_correr() -> bool:
	return corpo == null or imersao < cfg.ate_joelho * 1.4

## Movimento de quem está nadando (no lugar do movimento em terra).
func mover(delta: float) -> void:
	var inp := dono.input
	var quer := dono._wish_dir()
	var rapido := inp.sprint and quer.length() > 0.3 and dono.using_item() == ""
	if inp.mergulhar and not mergulhado:
		mergulhado = true
	var alvo_y := superficie - cfg.flutua
	var vel := cfg.nado_submerso
	var v := dono.velocity
	var vy := 0.0
	if mergulhado:
		if inp.jump_held:
			vy = cfg.subir
		elif inp.mergulhar:
			vy = -cfg.descer
		else:
			vy = 0.35                       # o corpo sobe devagar sozinho
		if not inp.mergulhar and dono.global_position.y >= alvo_y - 0.03:
			mergulhado = false
		vy = minf(vy, (alvo_y - dono.global_position.y) * 6.0)
	if not mergulhado:
		vel = cfg.nado_rapido if rapido else cfg.nado_normal
		var onda := WaterManager.atual.onda_de(corpo, superficie - _terreno, dono.global_position.x, dono.global_position.z)
		vy = clampf((alvo_y + onda * 0.6 - dono.global_position.y) * 4.0, -cfg.descer, cfg.subir)
	if dono.using_item() != "":
		vel *= dono.movement.heal_mult
	var hv := Vector2(v.x, v.z).move_toward(Vector2(quer.x, quer.z) * vel, cfg.aceleracao * delta)
	if _salto_t > 0.0:
		v.y -= dono.movement.gravity * 0.5 * delta
	elif absf(v.y - vy) > 6.0:
		v.y = lerpf(v.y, vy, 1.0 - exp(-5.0 * delta))     # entrou caindo: a água freia
	else:
		v.y = move_toward(v.y, vy, 16.0 * delta)
	dono.velocity = Vector3(hv.x, v.y, hv.y)
	# na beira (píer, pedra, barco): pular puxa o corpo para cima
	if inp.jump_pressed and not folego.submerso and _salto_t <= 0.0:
		if dono._tentar_pular_obstaculo():
			return
		if dono.is_on_wall() and quer.length() > 0.3:
			dono.velocity.y = 7.0
			_salto_t = 0.45
	dono._capsula_nado()
	dono._sprinting = rapido and not mergulhado
	dono._slide()
	dono._peak_y = dono.global_position.y
	dono._was_on_floor = false
