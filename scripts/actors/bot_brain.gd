class_name BotBrain
extends RefCounted
## IA dos bots: máquina de estados simples que preenche o mesmo ActorInput do
## jogador (mesmas regras de arma, dano e movimento).
## Estados: navio → queda → lootear → patrulhar → combater → fugir da zona → curar.

enum Mode { SHIP, SKY, LOOT, ROAM, FIGHT, ZONE, HEAL, FARM, INVESTIGAR }

var actor: Actor
var arena: Node
var mode: Mode = Mode.SHIP
var skill := 0.5
var jump_at := 0.5
var landing := Vector3.ZERO
var _atalho_queda := false
var _avaliou_pouso := false
var target_pos := Vector3.ZERO
var target_pickup: LootPickup
var enemy: Actor

var _rng := RandomNumberGenerator.new()
var _think := 0.0
var _reaction := 0.0
var _strafe := 1.0
var _strafe_timer := 0.0
var _jump_timer := 0.0
var _stuck_timer := 0.0
var _last_pos := Vector3.ZERO
var _aim_error := Vector3.ZERO
var _aim_error_timer := 0.0
var _crouch_timer := 0.0
var _rota := PackedVector3Array()
var _passo := 0
var _destino := Vector3.INF
var _modo_rota := Mode.SHIP
# combate tático
var _cover_t := 0.0             # segurando atrás da cobertura (s)
var _cover_pos := Vector3.INF   # ponto de cobertura para onde está indo
var _cover_cd := 0.0
var _quer_construir := false
var _granada_cd := 0.0
var _jogando_granada := 0.0     # >0: trocou para a granada e vai lançar
var _slide_cd := 0.0
var _lancadas_antes := 0
var _slide_prep := 0.0          # >0: correndo para pegar velocidade antes de deslizar
var _dano_rec := 0.0            # dano levado nos últimos segundos (decai)
var _recuo_t := 0.0             # >0: recuando (de costas atirando, ou fugindo se só tem a picareta)
var _fuga_t := 0.0              # >0: só com a picareta, foge de quem atira e vai atrás de arma
# coleta de material
var _farm_cd := 0.0
var _farm_alvo := Vector3.INF
var _farm_t := 0.0
var _farm_virtual := false      # longe da câmera não há colisão de árvore: coleta simulada
var _farm_golpe := 0.0
const LONGE_CAMERA := 110.0

## Números da IA tática (balanceamento).
const COVER_CD := 3.5
const COVER_SEGURA := Vector2(1.2, 2.4)
const GRANADA_CD := Vector2(6.0, 12.0)
const GRANADA_ALCANCE := Vector2(6.0, 17.0)
const FARM_MIN_MATERIAL := 40    # abaixo disso o bot procura árvore/objeto para quebrar
const FARM_INTERVALO := 9.0
## Distância mínima que o bot armado mantém (não fica colado em quem combate).
const ESPACO_MIN := 4.0
const ESPACO_MIN_ESCOPETA := 2.4
## Recuo: dano levado em ~2 s (fração da vida) e vida+escudo baixos que fazem o bot recuar.
const RECUO_DANO := 0.15
const RECUO_VIDA := 0.6
const MELEE_PAUSA := Vector2(0.7, 1.3)   # depois de cada golpe da picareta, se afasta um pouco
var _melee_pausa := 0.0
var _melee_atacou := false
var _evitar: Actor = null                # quem atirou nele quando só tinha a picareta
var _evitar_t := 0.0
const RECUO_TEMPO := Vector2(1.2, 2.4)
const FUGA_TEMPO := Vector2(4.0, 7.0)

func setup(p_actor: Actor, p_arena: Node, seed_value: int) -> void:
	actor = p_actor
	arena = p_arena
	_rng.seed = seed_value
	skill = _rng.randf()
	jump_at = _rng.randf_range(0.12, 0.85)
	actor.damaged.connect(_on_damaged)

func _on_damaged(_amount: float, _head: bool, attacker: Actor) -> void:
	if attacker != null and attacker.alive and attacker != actor:
		if enemy == null or _rng.randf() < 0.6:
			enemy = attacker
			_reaction = minf(_reaction, 0.25)
	_dano_rec += _amount
	if actor.state == Actor.State.GROUND and attacker != null and attacker != actor:
		var maximo := actor.max_health + actor.max_shield
		var arma_dele := attacker.inventory.held()
		var tem_arma := actor.inventory.best_slot() >= 0
		var levou_tiro := arma_dele != null and not arma_dele.is_melee()
		var na_mao := actor.inventory.held()
		if levou_tiro and na_mao != null and na_mao.is_melee() and tem_arma:
			# estava de picareta e levou tiro: saca a arma e recua para trocar tiro
			actor.input.switch_to = actor.inventory.best_slot()
			_recuo_t = maxf(_recuo_t, _rng.randf_range(RECUO_TEMPO.x, RECUO_TEMPO.y))
		if not tem_arma and levou_tiro:
			# só com a picareta contra uma arma: foge (e procura arma), não corre para cima
			_evitar = attacker
			_evitar_t = 15.0
			if _fuga_t <= 0.0:
				_fuga_t = _rng.randf_range(FUGA_TEMPO.x, FUGA_TEMPO.y)
				_cover_pos = Vector3.INF
		elif _recuo_t <= 0.0 and (_dano_rec > actor.max_health * RECUO_DANO or actor.health + actor.shield < maximo * RECUO_VIDA):
			# apanhando muito: recua atirando e trocando de lado; os melhores procuram cobertura
			_recuo_t = _rng.randf_range(RECUO_TEMPO.x, RECUO_TEMPO.y) * lerpf(1.3, 0.9, skill)
			if _cover_pos == Vector3.INF and _rng.randf() < 0.55 + skill * 0.4:
				_cover_pos = _achar_cobertura(attacker)
	# reação ao dano: construir (se tiver material) ou procurar cobertura
	if _cover_cd <= 0.0 and actor.state == Actor.State.GROUND:
		_cover_cd = COVER_CD * lerpf(1.4, 0.7, skill)
		var mat := Construcao.material_para(actor.inventory, 0)
		if DestruicaoDados.CONSTRUCAO_ATIVA and mat >= 0 and _rng.randf() < 0.45 + skill * 0.45:
			_quer_construir = true
		elif attacker != null and (actor.health < actor.max_health * 0.9 or _rng.randf() < 0.5):
			_cover_pos = _achar_cobertura(attacker)

func update(delta: float) -> void:
	if not actor.alive:
		return
	var inp := actor.input
	match actor.state:
		Actor.State.IN_SHIP:
			if arena.ship_progress() >= jump_at:
				arena.eject(actor)
				landing = arena.pick_landing(_rng)
				mode = Mode.SKY
			return
		Actor.State.SKYDIVE, Actor.State.PARACHUTE:
			if not _avaliou_pouso:
				_avaliou_pouso = true
				_escolher_pouso_alcancavel()
			var to := landing - actor.global_position
			to.y = 0.0
			_face(to)
			var dist := to.length()
			var altura := actor.global_position.y - landing.y
			if actor.state == Actor.State.SKYDIVE:
				inp.move = Vector2(0, clampf(dist / 20.0, 0.0, 1.0))
				inp.dive = dist < altura * 1.1
				# Reservar altura para frear e corrigir a aproximação final.
				if _atalho_queda and (altura < 35.0 or dist > altura * 1.4):
					inp.jump_pressed = true
			else:
				# Só encurtar a descida quando o ponto já estiver ao alcance.
				if not _atalho_queda and altura > 65.0 and dist < altura * 0.78 and actor.recarga_asa <= delta:
					inp.jump_pressed = true
					_atalho_queda = true
				inp.dive = dist > 28.0 and dist < altura * 1.7
				# Cruzeiro dá o maior alcance. Nas últimas dezenas de metros,
				# reduzir aos poucos até o freio total sobre o destino.
				var comando := clampf(3.4 - dist / maxf(altura, 1.0), 0.0, 1.0)
				if dist < 24.0:
					comando = minf(comando, clampf((dist - 13.0) / 11.0, -1.0, 1.0))
				inp.move = Vector2(0, comando)
			return
	_dano_rec = maxf(_dano_rec - delta * actor.max_health * 0.14, 0.0)
	_cover_cd -= delta
	_evitar_t -= delta
	_melee_pausa -= delta
	_granada_cd -= delta
	_slide_cd -= delta
	_farm_cd -= delta
	_inv_cd -= delta
	if _na_agua(delta):
		return
	_vigiar(delta)
	_think -= delta
	if _think <= 0.0 and arena.pode_decidir(actor.em_perigo, -_think):
		_decide()
		actor.em_perigo = enemy != null or _evitar_t > 0.0
		_think = _intervalo() * _rng.randf_range(0.85, 1.2)
	_act(delta)

## No mapa grande o sorteio pode dar uma vila do outro lado da ilha.
## Ao entrar em SKY, preferir um alvo ao alcance com abertura automática.
func _escolher_pouso_alcancavel() -> void:
	var cfg := actor.movement
	var pos := actor.global_position
	var melhor := INF
	var ponto := landing
	for i in 12:
		var altura := maxf(0.0, pos.y - ponto.y)
		var asa := minf(altura, cfg.parachute_open_height)
		var alcance := (altura - asa) * cfg.skydive_speed / cfg.skydive_fall + asa * cfg.glider_speed / cfg.glider_fall
		var falta := Vector2(pos.x - ponto.x, pos.z - ponto.z).length() - alcance * 0.88
		if falta < melhor:
			landing = ponto
			melhor = falta
		if melhor <= 0.0:
			break
		ponto = arena.pick_landing(_rng)
	arena.confirmar_pouso(landing)

# ---------------------------------------------------------------- decisão
## Tempo até a próxima decisão: curto em combate e perto da câmera, longo do outro lado do mapa.
func _intervalo() -> float:
	if actor.em_perigo:
		return actor.SIM.pensar_combate
	if actor._lod <= 2:
		return actor.SIM.pensar_perto
	if actor._lod <= actor.SIM.passo_medio:
		return actor.SIM.pensar_medio
	return actor.SIM.pensar_longe

## Quem não sai do lugar por alguns segundos querendo ir a algum lugar (item em outro andar,
## parede sem saída) desiste daquele alvo por um tempo e escolhe outro.
const EMPACAR_T := 6.0
var _desistiu := {}              # item -> quando pode tentar de novo
var _empacado := false
var _vigia_t := 0.0
var _vigia_pos := Vector3.INF
func _vigiar(delta: float) -> void:
	if mode != Mode.LOOT and mode != Mode.ROAM and mode != Mode.ZONE and not (mode == Mode.INVESTIGAR and _espreita <= 0.0):
		_vigia_t = 0.0
		return
	_vigia_t += delta
	if _vigia_t < EMPACAR_T:
		return
	_vigia_t = 0.0
	var p := actor.global_position
	if _vigia_pos != Vector3.INF and p.distance_squared_to(_vigia_pos) < 9.0:
		var agora: float = arena.match_time
		for k in _desistiu.keys():
			if not is_instance_valid(k) or _desistiu[k] < agora:
				_desistiu.erase(k)
		if mode == Mode.LOOT and is_instance_valid(target_pickup):
			_desistiu[target_pickup] = agora + 60.0
		if mode == Mode.INVESTIGAR:
			_inv_t = 0.0
		target_pickup = null
		_empacado = true
		_dar_a_volta(p)
		_destino = Vector3.INF
		actor.yaw += _rng.randf_range(1.5, 4.5)
	elif _vigia_pos != Vector3.INF and p.distance_squared_to(_vigia_pos) > 400.0:
		_vezes_preso = 0
	_vigia_pos = p

## Preso: por alguns segundos vai a um ponto em terra ali perto, cada vez mais longe, em vez de
## insistir na linha reta (lago no caminho, telhado, canto de muro). Na segunda vez ignora a
## rota da construção, que pode começar num lugar que ele não alcança.
var _volta := Vector3.INF
var _volta_t := 0.0
var _vezes_preso := 0
var _sem_rota := false
func _dar_a_volta(p: Vector3) -> void:
	_vezes_preso += 1
	_sem_rota = _vezes_preso % 2 == 0
	var raio := minf(12.0 + 14.0 * _vezes_preso, 90.0)
	for i in 8:
		var a := _rng.randf() * TAU
		var x := p.x + cos(a) * raio
		var z := p.z + sin(a) * raio
		if arena.island.is_land(x, z) and (WaterManager.atual == null or WaterManager.atual.superficie(x, z) == -INF):
			_volta = Vector3(x, 0.0, z)
			_volta_t = 4.0 + raio * 0.2
			return

func _decide() -> void:
	Medidor.decisoes += 1
	var pos := actor.global_position
	var rules: MatchConfig = arena.rules
	if enemy != null and (not enemy.alive or pos.distance_to(enemy.global_position) > rules.bot_view_distance * 1.3):
		enemy = null
	if enemy == null:
		var seen: Actor = arena.find_visible_enemy(actor, rules.bot_view_distance * lerpf(0.75, 1.0, skill))
		if seen != null:
			enemy = seen
			_reaction = _rng.randf_range(rules.bot_reaction.x, rules.bot_reaction.y) * lerpf(1.3, 0.7, skill)
	var inv := actor.inventory
	var has_gun := inv.best_slot() >= 0
	var zone: ZoneController = arena.zone
	var outside := not zone.is_inside(pos)
	var outside_next := zone.phase_index >= 0 and Vector2(pos.x, pos.z).distance_to(zone.next_center) > zone.next_radius * 0.9

	if actor.health < actor.max_health * 0.4 and inv.heal_count() > 0 and (inv.medkits > 0 or not actor.agua.molhado()) and (enemy == null or pos.distance_to(enemy.global_position) > 30.0) and not outside:
		mode = Mode.HEAL
		return
	if enemy != null and not has_gun:
		var arma_dele := enemy.inventory.held()
		if (enemy == _evitar and _evitar_t > 0.0) or (arma_dele != null and not arma_dele.is_melee() and enemy.inventory.best_slot() >= 0):
			# só com a picareta contra alguém armado: não vai para cima, foge e procura arma
			if pos.distance_to(enemy.global_position) < 20.0:
				if _fuga_t <= 0.0:
					_fuga_t = _rng.randf_range(FUGA_TEMPO.x, FUGA_TEMPO.y)
				mode = Mode.FIGHT
				return
			enemy = null
	if enemy != null and (has_gun or pos.distance_to(enemy.global_position) < 8.0):
		if mode != Mode.FIGHT:
			var b := inv.best_slot()
			actor.input.switch_to = b
		mode = Mode.FIGHT
		return
	if outside or (outside_next and zone.phase == ZoneController.Phase.SHRINK):
		mode = Mode.ZONE
		var c: Vector2 = zone.next_center if zone.phase_index >= 0 else zone.center
		target_pos = Vector3(c.x, 0, c.y)
		return
	if mode == Mode.FARM and _farm_alvo != Vector3.INF and _farm_t > 0.0:
		return
	# sem material: quebra a árvore/objeto mais perto (quem já tem arma, ou sem loot à vista)
	var mats: Array = inv.materiais
	if DestruicaoDados.CONSTRUCAO_ATIVA and _farm_cd <= 0.0 and int(mats[0]) + int(mats[1]) + int(mats[2]) < FARM_MIN_MATERIAL:
		_farm_cd = FARM_INTERVALO * _rng.randf_range(0.7, 1.3)
		if has_gun or arena.nearest_pickup(pos, 30.0, actor) == null:
			_farm_alvo = _achar_coleta()
			_farm_virtual = false
			if _farm_alvo == Vector3.INF and pos.distance_to(arena.rig.camera.global_position) > LONGE_CAMERA:
				# ninguém vê: anda até perto e "quebra" algo (mesmo ritmo da picareta)
				var a := _rng.randf() * TAU
				_farm_alvo = pos + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(4.0, 9.0)
				_farm_virtual = true
			if _farm_alvo != Vector3.INF:
				_farm_t = 7.0
				mode = Mode.FARM
				return
	if mode == Mode.INVESTIGAR and _inv_t > 0.0:
		return
	if has_gun and _ouvir_combate(pos):
		return
	var need_loot := inv.free_slot() >= 0 or inv.heal_count() < 2
	if need_loot:
		if target_pickup == null or not is_instance_valid(target_pickup) or target_pickup.taken:
			target_pickup = arena.nearest_pickup(pos, 70.0, actor, _desistiu)
		if target_pickup != null:
			mode = Mode.LOOT
			target_pos = target_pickup.global_position
			return
	# distância no plano: o destino da patrulha não sabe a altura do chão (e, contando a altura,
	# o bot nunca "chegava" e ficava parado em cima dele)
	if mode != Mode.ROAM or Vector2(pos.x - target_pos.x, pos.z - target_pos.z).length() < 6.0 or _empacado:
		_empacado = false
		var c2: Vector2 = zone.next_center if zone.phase_index >= 0 else zone.center
		var r2: float = (zone.next_radius if zone.phase_index >= 0 else zone.radius) * 0.7
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * r2
		target_pos = Vector3(c2.x + cos(a) * d, 0, c2.y + sin(a) * d)
		if arena.modo.taticos and _rng.randf() < arena.modo.chance_local_patrulha:
			_patrulhar_local(c2, r2)
		if not arena.island.is_land(target_pos.x, target_pos.z):
			target_pos = arena.island.random_land_point(_rng, arena.rules.island_radius * 0.8)
	mode = Mode.ROAM

# ---------------------------------------------------------------- ação
func _act(delta: float) -> void:
	var inp := actor.input
	inp.fire = false
	inp.aim = false
	inp.sprint = false
	if mode != Mode.FIGHT:
		_flanco = Vector3.INF
	match mode:
		Mode.HEAL:
			inp.move = Vector2.ZERO
			if actor.using_item() == "":
				inp.heal_pressed = true
		Mode.FIGHT:
			if _flanco == Vector3.INF:
				_destino = Vector3.INF
			_fight(delta)
		Mode.FARM:
			_farm(delta)
		Mode.INVESTIGAR:
			_investigar(delta)
		_:
			_volta_t -= delta
			if _volta_t > 0.0 and Vector2(_volta.x - actor.global_position.x, _volta.z - actor.global_position.z).length() > 3.0:
				_go_to(_volta, delta, true)
			else:
				_volta_t = 0.0
				_go_to(target_pos, delta, mode == Mode.ZONE)
	# Recarrega fora de combate.
	var w := actor.inventory.held()
	if w != null and mode != Mode.FIGHT and not w.is_melee() and w.mag < w.data.magazine / 2:
		inp.reload_pressed = true
	_escudo_e_drone(delta)

## Água: as mesmas regras do jogador (sem arma, sem escudo). Ordem: sair do carro que afunda,
## respirar, usar o drone se está longe da margem, nadar até a terra, curar se ninguém ataca.
## A margem é procurada por amostras de altura do terreno (sem malha de navegação).
var _margem := Vector3.INF
var _margem_t := 0.0
func _na_agua(delta: float) -> bool:
	var g := actor.agua
	if actor.veiculo != null:
		if actor.veiculo.agua.apagado:
			actor.swap_with_nearest()
		return false
	if not g.na_agua():
		_margem = Vector3.INF
		return false
	if not g.nadando and g.imersao < 0.9:
		return false                    # água rasa: segue andando para onde ia
	var inp := actor.input
	inp.fire = false
	inp.aim = false
	inp.sprint = true
	inp.mergulhar = false
	inp.jump_held = g.cabeca_submersa()
	var pos := actor.global_position
	_margem_t -= delta
	if _margem_t <= 0.0:
		_margem_t = 1.5
		_margem = _achar_margem(pos)
	var longe := 999.0
	if _margem != Vector3.INF:
		var d := _margem - pos
		d.y = 0.0
		longe = d.length()
		_face(d)
		inp.move = Vector2(0, 1)
	else:
		var z: ZoneController = arena.zone
		_face(Vector3(z.center.x, 0, z.center.y) - Vector3(pos.x, 0, pos.z))
		inp.move = Vector2(0, 1)
	# batendo num barranco ou píer: tenta subir
	if actor.is_on_wall() and _rng.randf() < delta * 3.0:
		inp.jump_pressed = true
	var dr := actor.drone
	if dr != null and (longe > 45.0 or g.folego.fracao() < 0.3) and dr.impedimento() == "" and actor.usar_drone():
		if _margem != Vector3.INF:
			landing = _margem
			_avaliou_pouso = true
	elif actor.health < actor.max_health * 0.5 and actor.inventory.medkits > 0 and _dano_rec < 1.0 and not g.cabeca_submersa():
		inp.heal_pressed = true
	return true

func _achar_margem(pos: Vector3) -> Vector3:
	var m := WaterManager.atual
	var ini := _rng.randf() * TAU
	for r: float in [6.0, 12.0, 22.0, 38.0, 60.0, 95.0, 150.0, 240.0]:
		for i in 12:
			var a := ini + TAU * i / 12.0
			var x := pos.x + cos(a) * r
			var z := pos.z + sin(a) * r
			if m.superficie(x, z) == -INF:
				return Vector3(x, arena.island.height_at(x, z), z)
	return Vector3.INF

## Escudo: liga quando está vulnerável em combate (recarregando, curando, atrás da cobertura
## levando tiro). Dome para curar, Guard contra inimigo de frente e longe, Bastion perto.
## Atirar desliga sozinho (mesma regra do jogador). Drone: atravessa a zona de longe ou
## foge de uma luta perdida.
var _escudo_t := 0.0
func _escudo_e_drone(delta: float) -> void:
	_escudo_t -= delta
	var inp := actor.input
	var e := actor.escudo
	if e != null and _escudo_t <= 0.0:
		_escudo_t = 0.4
		var w := actor.inventory.held()
		var recarregando := w != null and w.reloading > 0.0
		var curando := actor.using_item() != ""
		var luta := mode == Mode.FIGHT and enemy != null and enemy.alive
		if not e.ligado():
			if luta and (recarregando or curando or (_cover_t > 0.0 and _dano_rec > 0.0)) and _rng.randf() < 0.45 + skill * 0.5:
				var d := actor.global_position.distance_to(enemy.global_position)
				var t := EscudoDados.Tipo.DOME if curando else (EscudoDados.Tipo.GUARD if d > 12.0 else EscudoDados.Tipo.BASTION)
				if e.pode_ligar(t):
					inp.escudo = t
		elif not luta and not curando:
			inp.escudo = e.tipo   # fora de combate: desliga e deixa a energia recarregar
	var dr := actor.drone
	if dr != null and actor.state == Actor.State.GROUND and not dr.ativo() and dr.recarga_restante() <= 0.0:
		var destino := Vector3.INF
		if mode == Mode.ZONE and actor.global_position.distance_to(target_pos) > 140.0:
			destino = target_pos
		elif mode == Mode.FIGHT and _fuga_t > 0.0 and enemy != null:
			var longe := actor.global_position - enemy.global_position
			longe.y = 0.0
			destino = actor.global_position + longe.normalized() * 70.0
		if destino != Vector3.INF and dr.impedimento() == "":
			if actor.usar_drone():
				landing = destino
				_avaliou_pouso = true

func _face(dir: Vector3) -> void:
	if dir.length_squared() < 0.01:
		return
	var want := atan2(-dir.x, -dir.z)
	actor.yaw = lerp_angle(actor.yaw, want, 0.25)

func _go_to(goal: Vector3, delta: float, hurry: bool) -> void:
	var inp := actor.input
	var pos := actor.global_position
	if goal != _destino or mode != _modo_rota:
		_destino = goal
		_modo_rota = mode
		_passo = 0
		if arena.island is YamatoMap:
			Medidor.rotas += 1
			_rota = PackedVector3Array() if _sem_rota else arena.island.rota_local(pos, goal, mode == Mode.LOOT)
	while _passo < _rota.size():
		var trecho := _rota[_passo] - pos
		if trecho.length_squared() < 0.35 * 0.35:
			_passo += 1
			continue
		trecho.y = 0
		# Curvas curtas e escadas: não desviar do corrimão nem saltar a rampa.
		actor.yaw = atan2(-trecho.x, -trecho.z)
		actor.pitch = 0
		inp.move = Vector2(0, 0.5 if trecho.length_squared() < 1.0 else 1.0)
		inp.sprint = false
		inp.aim_origin = actor.eye_position()
		inp.aim_dir = -actor.global_basis.z
		if _passo == 0 and trecho.length_squared() > 25.0:
			_avoid_and_unstick(delta)
		else:
			_unstick(delta)
		return
	var to := goal - pos
	to.y = 0.0
	if to.length() < 1.0:
		inp.move = Vector2.ZERO
		return
	_face(to)
	actor.pitch = 0.0
	inp.move = Vector2(0, 1)
	inp.sprint = hurry or to.length() > 25.0
	inp.aim_origin = actor.eye_position()
	inp.aim_dir = -actor.global_basis.z
	_avoid_and_unstick(delta)

var _visao := false
var _visao_t := 0.0
var _visao_de: Actor
var _desvio_t := 0.0
func _avoid_and_unstick(delta: float) -> void:
	if actor.is_vaulting():
		return
	_desvio_t -= delta
	if _desvio_t > 0.0:
		_unstick(delta)
		return
	_desvio_t = actor.SIM.intervalo_desvio
	var inp := actor.input
	var pos := actor.global_position
	var fwd := -actor.global_basis.z
	var space := actor.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.6, pos + Vector3.UP * 0.6 + fwd * 1.6, Actor.LAYER_WORLD)
	Medidor.raios += 1
	var bate := space.intersect_ray(q)
	if bate:
		# O Actor já testa o vault durante a aproximação. Só desvia se a
		# parede também fechar as duas alturas possíveis do vão.
		q.from = pos + Vector3.UP * 1.5
		q.to = q.from + fwd * 1.6
		var alto := space.intersect_ray(q)
		q.from = pos + Vector3.UP * 2.18
		q.to = q.from + fwd * 1.6
		if alto and space.intersect_ray(q):
			actor.yaw += 1.2 * _strafe
			_desvio_t = 0.0             # contornando: confere de novo já
			inp.move = Vector2(_strafe * 0.6, 0.6)
	_unstick(delta)

func _unstick(delta: float) -> void:
	var inp := actor.input
	var pos := actor.global_position
	_stuck_timer += delta
	if _stuck_timer > 1.5:
		if pos.distance_to(_last_pos) < 0.8 and inp.move.length() > 0.1 and actor.pode_pular_obstaculo():
			# preso numa parede escalável (muro, laje): sobe em vez de dar a volta
			inp.jump_pressed = true
		elif pos.distance_to(_last_pos) < 0.8 and inp.move.length() > 0.1:
			_strafe = -_strafe
			inp.jump_pressed = true
			inp.jump_held = true
			actor.yaw += PI * 0.5 * _strafe
			target_pickup = null
			_destino = Vector3.INF
		_last_pos = pos
		_stuck_timer = 0.0

func _fight(delta: float) -> void:
	var inp := actor.input
	_recuo_t -= delta
	if enemy == null or not enemy.alive:
		mode = Mode.ROAM
		return
	if _fuga_t > 0.0:
		_fugir(delta)
		return
	var rules: MatchConfig = arena.rules
	var eye := actor.eye_position()
	var aim_at := enemy.global_position + Vector3.UP * (enemy.head_line() * 0.8)
	var to := aim_at - eye
	var dist := to.length()
	# Erro de mira que muda devagar (parece humano, não tremido).
	_aim_error_timer -= delta
	if _aim_error_timer <= 0.0:
		_aim_error_timer = _rng.randf_range(0.25, 0.6)
		var err := deg_to_rad(lerpf(rules.bot_aim_error_deg.y, rules.bot_aim_error_deg.x, skill))
		_aim_error = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1, 1)) * tan(err) * dist
	var dir := (to + _aim_error).normalized()
	actor.yaw = lerp_angle(actor.yaw, atan2(-dir.x, -dir.z), clampf(delta * 10.0, 0.0, 1.0))
	actor.pitch = asin(clampf(dir.y, -1.0, 1.0))
	inp.aim_origin = eye
	inp.aim_dir = dir

	# granada em andamento: mira em arco e lança
	if _jogando_granada > 0.0:
		_lancar_granada(delta, to, dist)
		return
	# levantar parede na direção do inimigo (mesma regra de material do jogador)
	if _quer_construir:
		_quer_construir = false
		inp.aim_dir = Vector3(to.x, 0, to.z).normalized()
		if not actor.construir_agora(DestructiblePiece.Forma.PAREDE):
			_cover_pos = _achar_cobertura(enemy)   # não coube: procura obstáculo
		else:
			_cover_t = _rng.randf_range(COVER_SEGURA.x, COVER_SEGURA.y)
			# os melhores sobem uma rampa logo atrás da parede para ganhar altura
			if skill > 0.6 and _rng.randf() < 0.5:
				actor._build_cd = 0.0
				actor.construir_agora(DestructiblePiece.Forma.RAMPA)
		inp.aim_dir = dir
	# segurando atrás da cobertura: recarrega/cura e espera um pouco
	if _cover_t > 0.0:
		_cover_t -= delta
		inp.move = Vector2(_strafe * 0.15, 0)
		var hw := actor.inventory.held()
		if hw != null and not hw.is_melee() and hw.mag < hw.data.magazine:
			inp.reload_pressed = true
		elif actor.health < actor.max_health * 0.5 and actor.inventory.heal_count() > 0 and actor.using_item() == "":
			inp.heal_pressed = true
		return
	# indo para a cobertura
	if _cover_pos != Vector3.INF:
		var falta := _cover_pos - actor.global_position
		falta.y = 0
		if falta.length() < 0.8 or _cover_cd < COVER_CD * 0.2:
			_cover_pos = Vector3.INF
			_cover_t = _rng.randf_range(COVER_SEGURA.x, COVER_SEGURA.y)
		else:
			var lado := falta.normalized()
			# corre de lado/de costas sem parar de olhar o inimigo
			var fw := -actor.global_basis.z
			var rt := actor.global_basis.x
			inp.move = Vector2(lado.dot(rt), lado.dot(fw)).normalized()
			inp.sprint = true
			_unstick(delta)
			return
	if arena.modo.taticos and _flanquear(delta, dist):
		return
	# granada: inimigo escondido ou de vez em quando, no alcance do arco
	if _granada_cd <= 0.0 and actor.inventory.granadas > 0 and actor.inventory.granada_slot != Inventory.SEM_CASA \
			and dist > GRANADA_ALCANCE.x and dist < GRANADA_ALCANCE.y:
		_granada_cd = _rng.randf_range(GRANADA_CD.x, GRANADA_CD.y)
		if not arena.has_line_of_sight(actor, enemy) or _rng.randf() < 0.35 + skill * 0.25:
			_jogando_granada = 1.2
			_lancadas_antes = actor.granadas_lancadas
			inp.switch_to = actor.inventory.granada_slot
			return
	var w := actor.inventory.held()
	if w == null:
		inp.switch_to = actor.inventory.best_slot()
		return
	var ideal := clampf(w.data.effective_range * 0.6, 3.0, 45.0)
	var minimo := ESPACO_MIN_ESCOPETA if w.data.kind == WeaponData.Kind.SHOTGUN else ESPACO_MIN
	var approach := 0.0
	if dist > ideal + 6.0:
		approach = 1.0
	elif dist < ideal * 0.5:
		approach = -0.6
	if w.is_melee():
		approach = 1.0
	elif dist < minimo or _recuo_t > 0.0:
		# colado no inimigo, ou apanhando: recua de costas (sem parar de atirar)
		approach = -1.0
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = _rng.randf_range(0.6, 1.6) * (0.6 if _recuo_t > 0.0 else 1.0)
		_strafe = -_strafe if _rng.randf() < 0.7 else _strafe
	inp.move = Vector2(_strafe * (1.0 if _recuo_t > 0.0 else 0.8), approach)
	if approach < -0.9:
		inp.move = inp.move.normalized()
	# deslize na troca de lado (mais comum nos bons): corre um instante e desliza
	if _slide_prep > 0.0:
		_slide_prep -= delta
		inp.move = Vector2(_strafe, maxf(approach, 0.5)).normalized()
		inp.sprint = true
		if _slide_prep <= 0.0:
			inp.slide_pressed = true
	elif _slide_cd <= 0.0 and dist < 30.0 and _rng.randf() < 0.3 + skill * 0.35:
		_slide_cd = _rng.randf_range(3.0, 6.0)
		_slide_prep = 0.45
	_jump_timer -= delta
	if _jump_timer <= 0.0:
		_jump_timer = _rng.randf_range(2.0, 5.0)
		if _rng.randf() < 0.35 + skill * 0.3 and dist < 30.0:
			inp.jump_pressed = true
			inp.jump_held = true
	_crouch_timer -= delta
	if _crouch_timer <= 0.0:
		_crouch_timer = _rng.randf_range(2.5, 6.0)
		if _rng.randf() < 0.25 and dist > 20.0:
			inp.crouch_pressed = true

	_reaction -= delta
	if _reaction > 0.0:
		return
	_visao_t -= delta
	if _visao_t <= 0.0 or enemy != _visao_de:
		_visao_t = actor.SIM.memoria_visao
		_visao_de = enemy
		_visao = arena.has_line_of_sight(actor, enemy)
	var los := _visao
	if not los:
		inp.move = Vector2(0, 1)
		_avoid_and_unstick(delta)
		return
	if w.is_melee():
		# golpeia a ~1,5 m e contorna (não fica dentro do corpo do outro)
		if _melee_pausa > 0.0:
			# depois do golpe sai de perto, de lado (dá tempo de reagir, não fica colado)
			inp.move = Vector2(_strafe * 0.7, -0.8 if dist < 3.2 else 0.0).normalized()
			inp.fire = false
			return
		inp.move = Vector2(_strafe * (0.5 if dist > 5.0 else 0.2), 1.0 if dist > 1.8 else (-0.6 if dist < 1.1 else 0.0))
		inp.sprint = dist > 4.0 and dist < 14.0
		if _melee_atacou and w.cooldown > 0.0:
			# o golpe saiu: agora se afasta um pouco antes do próximo
			_melee_atacou = false
			_melee_pausa = _rng.randf_range(MELEE_PAUSA.x, MELEE_PAUSA.y) * lerpf(1.3, 0.8, skill)
		inp.fire = dist < 2.5
		_melee_atacou = inp.fire
		return
	if w.mag <= 0 and w.reloading <= 0.0:
		if actor.inventory.ammo.get(w.data.ammo_type, 0) <= 0:
			var other := actor.inventory.best_slot()
			inp.switch_to = other if other != actor.inventory.current else -1
		else:
			inp.reload_pressed = true
		return
	inp.aim = dist > 25.0 and _rng.randf() < 0.9
	if dist <= w.data.effective_range * 1.8:
		inp.fire = true
		inp.fire_pressed = true

## Só com a picareta e levando tiro: corre para longe em zigue-zague, pulando de vez em quando.
## Quando acaba, esquece o atacante e volta a procurar arma.
func _fugir(delta: float) -> void:
	var inp := actor.input
	_fuga_t -= delta
	if actor.inventory.best_slot() >= 0:
		_fuga_t = 0.0
		return
	var longe := actor.global_position - enemy.global_position
	longe.y = 0.0
	if longe.length() > 45.0 or _fuga_t <= 0.0:
		_fuga_t = 0.0
		enemy = null
		mode = Mode.LOOT
		return
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = _rng.randf_range(0.5, 1.1)
		_strafe = -_strafe
	var fuga := longe.normalized().rotated(Vector3.UP, _strafe * 0.55)
	_face(fuga)
	inp.move = Vector2(0, 1)
	inp.sprint = true
	inp.fire = false
	_jump_timer -= delta
	if _jump_timer <= 0.0:
		_jump_timer = _rng.randf_range(1.2, 2.6)
		inp.jump_pressed = true
		inp.jump_held = true
	_unstick(delta)

# ---------------------------------------------------------------- tática
# Modo intenso: investigar tiros, emboscar e atacar pelo lado ou por trás.
var _inv_t := 0.0
var _inv_som := Vector3.INF
var _espreita := 0.0
var _inv_cd := 0.0
var _flanco := Vector3.INF
var _flanco_t := 0.0
var _flanco_de: Actor
var _flanco_cd := 4.0

## Ouviu tiros: às vezes vai ver, dando a volta em vez de ir reto no barulho.
func _ouvir_combate(pos: Vector3) -> bool:
	var m: ModoConfig = arena.modo
	if not m.taticos or _inv_cd > 0.0 or actor.health < actor.max_health * 0.55:
		return false
	var som: Vector3 = arena.som_perto(actor, m.ouvir_tiro)
	if som == Vector3.INF:
		return false
	_inv_cd = _rng.randf_range(6.0, 14.0)
	if _rng.randf() > m.chance_investigar + skill * 0.2:
		return false
	var de := pos - som
	de.y = 0.0
	if de.length() < 12.0:
		return false
	# chega por um lado (60° a 150° em volta do som), a uns 20–35 m dele
	var giro := deg_to_rad(_rng.randf_range(60.0, 150.0)) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var alvo := som + de.normalized().rotated(Vector3.UP, giro) * _rng.randf_range(20.0, 35.0)
	if not arena.island.is_land(alvo.x, alvo.z) or not arena.zone.is_inside(alvo):
		return false
	target_pos = alvo
	target_pickup = null
	_inv_som = som
	_inv_t = 12.0 + pos.distance_to(alvo) / 4.0
	_espreita = 0.0
	mode = Mode.INVESTIGAR
	return true

func _investigar(delta: float) -> void:
	_inv_t -= delta
	var falta := target_pos - actor.global_position
	falta.y = 0.0
	if _espreita <= 0.0 and falta.length() > 6.0:
		_go_to(target_pos, delta, falta.length() > 15.0)
		return
	# chegou: agacha virado para o barulho e espera alguém aparecer
	var inp := actor.input
	if _espreita <= 0.0:
		_espreita = _rng.randf_range(arena.modo.emboscada.x, arena.modo.emboscada.y)
		if actor.stance == Actor.Stance.STAND:
			inp.crouch_pressed = true
	_espreita -= delta
	inp.move = Vector2.ZERO
	_face(_inv_som - actor.global_position)
	if _espreita <= 0.0:
		_inv_t = 0.0
		if actor.stance == Actor.Stance.CROUCH:
			inp.crouch_pressed = true
		mode = Mode.ROAM
		target_pos = _inv_som

## No meio da luta, a média distância: sai da frente do inimigo e volta por um lado ou por
## trás dele. Levando tiro ou com o inimigo perto demais, desiste e luta normalmente.
func _flanquear(delta: float, dist: float) -> bool:
	_flanco_cd -= delta
	var m: ModoConfig = arena.modo
	if _flanco != Vector3.INF:
		_flanco_t -= delta
		var falta := _flanco - actor.global_position
		falta.y = 0.0
		if _flanco_t <= 0.0 or falta.length() < 3.0 or dist < 9.0 or enemy != _flanco_de or _dano_rec > actor.max_health * 0.1:
			_flanco = Vector3.INF
			_reaction = 0.0
			return false
		_go_to(_flanco, delta, true)
		return true
	if _flanco_cd > 0.0 or dist < 16.0 or dist > 60.0 or actor.agua.molhado():
		return false
	_flanco_cd = _rng.randf_range(m.flanco_cd.x, m.flanco_cd.y)
	if _rng.randf() > m.chance_flanco + skill * 0.25:
		return false
	var de := actor.global_position - enemy.global_position
	de.y = 0.0
	var giro := deg_to_rad(_rng.randf_range(70.0, 140.0)) * _strafe
	var p := enemy.global_position + de.normalized().rotated(Vector3.UP, giro) * _rng.randf_range(m.flanco_dist.x, m.flanco_dist.y)
	if not arena.island.is_land(p.x, p.z) or not arena.zone.is_inside(p):
		return false
	_flanco = p
	_flanco_de = enemy
	_flanco_t = 8.0
	return true

## Patrulha por lugares movimentados dentro da próxima zona.
func _patrulhar_local(c: Vector2, r: float) -> void:
	var vilas: Array = arena.island.village_info
	for i in 6:
		var v: Dictionary = vilas[_rng.randi() % vilas.size()]
		if Vector2(v.pos.x, v.pos.z).distance_to(c) < r:
			var raio: float = v.radius * 0.5
			target_pos = v.pos + Vector3(_rng.randf_range(-raio, raio), 0.0, _rng.randf_range(-raio, raio))
			return
## Ponto atrás de um obstáculo que esconde do atacante (8 raios em volta, raio 10 m).
func _achar_cobertura(de: Actor) -> Vector3:
	var space := actor.get_world_3d().direct_space_state
	var pos := actor.global_position + Vector3.UP * 1.0
	var olho := de.eye_position()
	var melhor := Vector3.INF
	var melhor_d := INF
	var q := PhysicsRayQueryParameters3D.create(pos, pos, Actor.LAYER_WORLD)
	for i in 8:
		var a := i * TAU / 8.0 + _rng.randf() * 0.3
		q.from = pos
		q.to = pos + Vector3(cos(a), 0, sin(a)) * 10.0
		var h := space.intersect_ray(q)
		if h.is_empty():
			continue
		var c: Vector3 = h.position + (h.normal as Vector3) * 0.7
		q.from = olho
		q.to = c + Vector3.UP * 0.4
		if space.intersect_ray(q).is_empty():
			continue   # não esconde
		var d := pos.distance_to(c)
		if d < melhor_d:
			melhor_d = d
			melhor = Vector3(c.x, actor.global_position.y, c.z)
	return melhor

## Mira em arco (alcance da granada) e lança; depois volta para a arma.
func _lancar_granada(delta: float, to: Vector3, _dist: float) -> void:
	var inp := actor.input
	_jogando_granada -= delta
	var inv := actor.inventory
	if inv.current != inv.granada_slot:
		if _jogando_granada <= 0.0:
			inp.switch_to = inv.best_slot()
		return
	var plano := Vector3(to.x, 0, to.z)
	var dh := plano.length()
	var v := Granada.VEL_LANCE
	var ang := 0.5 * asin(clampf(Granada.GRAVIDADE * dh / (v * v), 0.0, 1.0)) + deg_to_rad(_rng.randf_range(-3.0, 4.0))
	var d := plano.normalized() * cos(ang) + Vector3.UP * sin(ang)
	inp.aim_dir = d.normalized()
	inp.aim_origin = actor.eye_position()
	actor.pitch = ang
	inp.move = Vector2.ZERO
	if inv.granadas > 0 and _jogando_granada < 0.9 and _jogando_granada > 0.0:
		inp.fire_pressed = true
	# lançou (pino puxado): volta já para a arma
	if actor.granadas_lancadas != _lancadas_antes:
		_jogando_granada = 0.0
	if _jogando_granada <= 0.0 or inv.granadas == 0:
		_jogando_granada = 0.0
		inp.switch_to = inv.best_slot()

## Árvore/objeto quebrável perto (para juntar material), ou INF.
func _achar_coleta() -> Vector3:
	var space := actor.get_world_3d().direct_space_state
	var esf := SphereShape3D.new()
	esf.radius = 14.0
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = esf
	pq.transform = Transform3D(Basis(), actor.global_position)
	pq.collision_mask = Actor.LAYER_WORLD
	var melhor := Vector3.INF
	var melhor_d := INF
	for h in space.intersect_shape(pq, 24):
		var col: Object = h.collider
		var p := Vector3.INF
		if col is DestructiblePiece and not (col is PecaConstruida):
			p = (col as DestructiblePiece).centro()
		elif arena.island.has_method("consultar"):
			var r: Dictionary = arena.island.consultar(col, int(h.shape))
			if not r.is_empty() and col is CollisionObject3D:
				# posição da forma atingida (cada árvore é uma forma do corpo da célula)
				var co := col as CollisionObject3D
				var dono: Object = co.shape_owner_get_owner(co.shape_find_owner(int(h.shape)))
				p = (dono as Node3D).global_position if dono is Node3D else co.global_position
		if p == Vector3.INF:
			continue
		var d := actor.global_position.distance_squared_to(p)
		if d < melhor_d:
			melhor_d = d
			melhor = p
	return melhor

func _farm(delta: float) -> void:
	var inp := actor.input
	_farm_t -= delta
	if _farm_alvo == Vector3.INF or _farm_t <= 0.0:
		_farm_alvo = Vector3.INF
		mode = Mode.ROAM
		return
	var to := _farm_alvo - actor.global_position
	to.y = 0
	if to.length() > (1.0 if _farm_virtual else 1.9):
		_go_to(_farm_alvo, delta, false)
		return
	inp.move = Vector2.ZERO
	if actor.inventory.current != -1:
		inp.switch_to = -1
		return
	var alvo := Vector3(_farm_alvo.x, actor.global_position.y + 1.0, _farm_alvo.z)
	var dir := (alvo - actor.eye_position()).normalized()
	actor.yaw = atan2(-dir.x, -dir.z)
	actor.pitch = asin(clampf(dir.y, -1.0, 1.0))
	inp.aim_origin = actor.eye_position()
	inp.aim_dir = dir
	inp.fire = true
	if _farm_virtual:
		_farm_golpe -= delta
		if _farm_golpe <= 0.0:
			_farm_golpe = actor.inventory.melee.data.fire_interval() if actor.inventory.melee.data.has_method("fire_interval") else 0.7
			actor.inventory.ganhar_material(0, DestruicaoDados.MATERIAL_POR_GOLPE[0])
	var mats: Array = actor.inventory.materiais
	if int(mats[0]) + int(mats[1]) + int(mats[2]) >= FARM_MIN_MATERIAL * 2:
		_farm_t = 0.0
