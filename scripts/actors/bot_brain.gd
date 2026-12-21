class_name BotBrain
extends RefCounted
## IA dos bots: máquina de estados simples que preenche o mesmo ActorInput do
## jogador (mesmas regras de arma, dano e movimento).
## Estados: navio → queda → lootear → patrulhar → combater → fugir da zona → curar.

enum Mode { SHIP, SKY, LOOT, ROAM, FIGHT, ZONE, HEAL }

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
	_think -= delta
	if _think <= 0.0:
		_think = 0.25 + _rng.randf() * 0.1
		_decide()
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

# ---------------------------------------------------------------- decisão
func _decide() -> void:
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

	if actor.health < actor.max_health * 0.4 and inv.heal_count() > 0 and (enemy == null or pos.distance_to(enemy.global_position) > 30.0) and not outside:
		mode = Mode.HEAL
		return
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
	var need_loot := inv.free_slot() >= 0 or inv.heal_count() < 2
	if need_loot:
		if target_pickup == null or not is_instance_valid(target_pickup) or target_pickup.taken:
			target_pickup = arena.nearest_pickup(pos, 70.0, actor)
		if target_pickup != null:
			mode = Mode.LOOT
			target_pos = target_pickup.global_position
			return
	if mode != Mode.ROAM or pos.distance_to(target_pos) < 6.0:
		var c2: Vector2 = zone.next_center if zone.phase_index >= 0 else zone.center
		var r2: float = (zone.next_radius if zone.phase_index >= 0 else zone.radius) * 0.7
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * r2
		target_pos = Vector3(c2.x + cos(a) * d, 0, c2.y + sin(a) * d)
		if not arena.island.is_land(target_pos.x, target_pos.z):
			target_pos = arena.island.random_land_point(_rng, arena.rules.island_radius * 0.8)
	mode = Mode.ROAM

# ---------------------------------------------------------------- ação
func _act(delta: float) -> void:
	var inp := actor.input
	inp.fire = false
	inp.aim = false
	inp.sprint = false
	match mode:
		Mode.HEAL:
			inp.move = Vector2.ZERO
			if actor.using_item() == "":
				inp.heal_pressed = true
		Mode.FIGHT:
			_destino = Vector3.INF
			_fight(delta)
		_:
			_go_to(target_pos, delta, mode == Mode.ZONE)
	# Recarrega fora de combate.
	var w := actor.inventory.held()
	if mode != Mode.FIGHT and not w.is_melee() and w.mag < w.data.magazine / 2:
		inp.reload_pressed = true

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
			_rota = arena.island.rota_local(pos, goal, mode == Mode.LOOT)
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

func _avoid_and_unstick(delta: float) -> void:
	if actor.is_vaulting():
		return
	var inp := actor.input
	var pos := actor.global_position
	var fwd := -actor.global_basis.z
	var space := actor.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.6, pos + Vector3.UP * 0.6 + fwd * 1.6, Actor.LAYER_WORLD)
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
			inp.move = Vector2(_strafe * 0.6, 0.6)
	_unstick(delta)

func _unstick(delta: float) -> void:
	var inp := actor.input
	var pos := actor.global_position
	_stuck_timer += delta
	if _stuck_timer > 1.5:
		if pos.distance_to(_last_pos) < 0.8 and inp.move.length() > 0.1:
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
	if enemy == null or not enemy.alive:
		mode = Mode.ROAM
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

	var w := actor.inventory.held()
	var ideal := clampf(w.data.effective_range * 0.6, 3.0, 45.0)
	var approach := 0.0
	if dist > ideal + 6.0:
		approach = 1.0
	elif dist < ideal * 0.5:
		approach = -0.6
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = _rng.randf_range(0.6, 1.6)
		_strafe = -_strafe if _rng.randf() < 0.7 else _strafe
	inp.move = Vector2(_strafe * 0.8, approach)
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
	var los: bool = arena.has_line_of_sight(actor, enemy)
	if not los:
		inp.move = Vector2(0, 1)
		_avoid_and_unstick(delta)
		return
	if w.is_melee():
		inp.move = Vector2(0, 1)
		inp.sprint = true
		inp.fire = dist < 2.5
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
