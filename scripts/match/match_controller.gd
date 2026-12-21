class_name MatchController
extends Node3D
## Partida solo: balão → salto → loot → combate → zona → vitória (a coroa).

signal kill_feed(text: String, headshot: bool)
signal message(text: String)
signal match_ended(victory: bool, place: int)

const BOT_NAMES := ["Pipoca", "Trovinha", "Biscoito", "Zumbido", "Faísca", "Rabanete", "Mochi", "Bolota", "Cometa", "Gengibre",
	"Tufão", "Jujuba", "Pirata", "Coral", "Neblina", "Caramelo", "Tatu", "Brigadeiro", "Lampião", "Quindim", "Radar", "Polvo"]
const BOT_COLORS := [Color(0.95, 0.3, 0.4), Color(0.3, 0.75, 1), Color(0.55, 0.9, 0.35), Color(0.75, 0.45, 1), Color(1, 0.85, 0.25),
	Color(0.2, 0.85, 0.75), Color(1, 0.5, 0.8), Color(0.45, 0.5, 0.95), Color(0.9, 0.6, 0.3), Color(0.6, 0.6, 0.65)]
const PICKUP_CELL := 20.0

var rules: MatchConfig
var movement: MovementConfig
var camera_cfg: CameraConfig
var zone_cfg: ZoneConfig
var island: GameMap
var zone: ZoneController
var effects: Effects
var ship: DropShip
var rig: CameraRig
var hud: HUD
var touch: TouchControls
var controller: PlayerController
var player: Actor
var actors: Array[Actor] = []
var brains: Array[BotBrain] = []
var weapons: Array[WeaponData] = []
var melee: WeaponData
var alive_count := 0
var finished := false
var match_time := 0.0
var stress := false
var autopilot := false   # teste: o jogador é controlado por um bot

var _rng := RandomNumberGenerator.new()
var _pickup_grid := {}
var _all_pickups: Array[LootPickup] = []
var _crown_holder: Actor
var _crown_timer := 0.0
var _anim_index := 0
var _baus: Array[Bau] = []
## Sala de espera: sem dano até o balão sair.
var aquecendo := false
var espera_restante := 0.0
var sala: SalaEspera
var _sala_pickups: Array[LootPickup] = []
## Como o jogador morreu (para a tela de eliminado).
var causa_morte := ""
var _ultimo_seg := -1

func _ready() -> void:
	process_physics_priority = -10   # bots decidem antes dos Actors se moverem
	stress = "--stress" in OS.get_cmdline_user_args()
	autopilot = "--autopilot" in OS.get_cmdline_user_args()
	_rng.randomize()
	var seed_value := _rng.randi()
	var yamato := Settings.map_id == "yamato"
	rules = load("res://config/match_yamato.tres" if yamato else "res://config/match_default.tres")
	movement = load("res://config/movement_default.tres")
	camera_cfg = load("res://config/camera_default.tres")
	zone_cfg = load("res://config/zone_yamato.tres" if yamato else "res://config/zone_default.tres")
	for f in ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"]:
		weapons.append(load("res://resources/weapons/%s.tres" % f))
	melee = load("res://resources/weapons/martelo.tres")

	var env_sun := _build_environment()
	island = YamatoMap.new() if yamato else IslandBuilder.new()
	add_child(island)
	island.build(rules, seed_value, Settings.quality)
	island.configure_environment(env_sun[0], env_sun[1], Settings.quality)
	effects = Effects.new()
	effects.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(effects)
	zone = ZoneController.new()
	zone.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(zone)
	zone.setup(zone_cfg, island, seed_value)
	zone.warning.connect(func(t: String) -> void: message.emit(t))
	_spawn_loot()
	_spawn_actors(seed_value)
	_build_ui()
	if stress:
		_start_stress()
	elif rules.waiting_time > 0.0 and not "--sem-espera" in OS.get_cmdline_user_args():
		_abrir_sala()
	else:
		_start_ship()

# ---------------------------------------------------------------- cena
func _build_environment() -> Array:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.62, 1.0)
	sm.sky_horizon_color = Color(1.0, 0.86, 0.94)
	sm.ground_horizon_color = Color(1.0, 0.86, 0.94)
	sm.ground_bottom_color = Color(0.25, 0.6, 0.85)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	if Settings.quality >= 1:
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.2
		env.adjustment_contrast = 1.06
	if Settings.quality >= 2:
		env.fog_enabled = true
		env.fog_light_color = Color(1.0, 0.9, 0.95)
		env.fog_density = 0.0016
		env.fog_sky_affect = 0.0
		env.glow_enabled = true
		env.glow_intensity = 0.4
		env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.0
	sun.shadow_enabled = Settings.quality >= 1 and Settings.sombras
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Settings.quality < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 40.0 if Settings.quality < 2 else 60.0
	sun.shadow_blur = 0.0
	add_child(sun)
	return [env, sun]

func _spawn_loot() -> void:
	for p in island.loot_points:
		if _rng.randf() < rules.chest_chance:
			_spawn_bau(p)
		else:
			_random_loot(p)

# ---------------------------------------------------------------- baús
func _spawn_bau(p: Vector3) -> void:
	var b := Bau.new()
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(b)
	b.global_position = Vector3(p.x, _loot_y(p), p.z)
	b.rotation.y = _rng.randf() * TAU
	_baus.append(b)

func bau_perto(pos: Vector3, raio := 2.2) -> Bau:
	var r2 := raio * raio
	for b in _baus:
		if not b.aberto and b.global_position.distance_squared_to(pos) < r2:
			return b
	return null

## Abre o baú perto do personagem (jogador pelo botão, bots sozinhos). true = abriu.
func abrir_bau_perto(a: Actor) -> bool:
	if a.state != Actor.State.GROUND:
		return false
	var b := bau_perto(a.global_position)
	if b == null or not b.abrir():
		return false
	var c := b.global_position
	effects.estilhacos(c + Vector3(0, 0.7, 0), Color(1.0, 0.82, 0.25), 16, 4.5, 0.07)
	# arma melhor que a do chão + munição + um item
	var pesos := {"rojao": 10, "vespa_smg": 25, "faisca_ar": 30, "trovao": 20, "agulha": 15}
	var total := 0
	for v in pesos.values():
		total += v
	var roll := _rng.randi_range(1, total)
	var w: WeaponData = weapons[0]
	for d in weapons:
		roll -= int(pesos.get(d.id, 0))
		if roll <= 0:
			w = d
			break
	var frente := b.global_basis.z
	var lado := b.global_basis.x
	spawn_weapon_pickup(w, c + frente * 1.1)
	_spawn_item(LootPickup.Kind.AMMO, _ammo_amount(w.ammo_type) * 2, c + frente * 0.9 + lado * 0.9, w.ammo_type)
	var r := _rng.randf()
	if r < 0.4:
		_spawn_item(LootPickup.Kind.SHIELD, 1, c + frente * 0.9 - lado * 0.9)
	elif r < 0.75:
		_spawn_item(LootPickup.Kind.BANDAGE, 3, c + frente * 0.9 - lado * 0.9)
	else:
		_spawn_item(LootPickup.Kind.MEDKIT, 1, c + frente * 0.9 - lado * 0.9)
	if a == player:
		hud.toast("Baú aberto!")
		rig.shake = maxf(rig.shake, 0.4)
	return true

# ---------------------------------------------------------------- picareta no cenário
func golpear_cenario(a: Actor, hit: Dictionary, dano: float, dir: Vector3) -> void:
	var r: Dictionary = island.golpear(hit.collider, int(hit.get("shape", 0)), hit.position, dano)
	var eu := a == player
	if r.is_empty():
		# parede, chão, casa: só lascas e som (não destrói)
		if eu:
			effects.estilhacos(hit.position, Color(0.6, 0.58, 0.55), 4, 2.5, 0.06)
			Sfx.play_at("golpe_pedra", hit.position, -6.0)
		return
	var mat: String = r.material
	var cor: Color = r.cor
	if not eu and a.global_position.distance_squared_to(player.global_position) > 60.0 * 60.0:
		return
	effects.estilhacos(hit.position, cor, 8 if eu else 4, 3.5, 0.09)
	Sfx.play_at("golpe_" + mat, hit.position, 0.0 if eu else -6.0)
	if eu:
		hud.hit_marker(false, false)
		hud.golpe_obj(r.frac)
		rig.shake = maxf(rig.shake, 0.25)
	if r.destruido:
		Sfx.play_at("quebra_" + mat, r.pos, 2.0 if eu else -4.0)
		effects.estilhacos(r.pos + Vector3(0, 1.0, 0), cor, 22, 6.0, 0.16)
		effects.estilhacos(r.pos + Vector3(0, 2.2, 0), cor.lightened(0.2), 14, 5.0, 0.12)
		if r.has("malha") and r.get("especie", "") != "pedra":
			effects.queda_arvore(r.malha, r.xf, dir)
		if eu:
			rig.shake = 0.8
			hud.toast("Destruído!")
			Settings.vibrar(40)

# ---------------------------------------------------------------- sala de espera
const NA_SALA := 16

func _abrir_sala() -> void:
	aquecendo = true
	espera_restante = rules.waiting_time
	sala = SalaEspera.new()
	sala.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(sala)
	sala.montar(Vector3(0, island.height_at(0, 0) + 260.0, 0))
	var i := 0
	for a in actors:
		# só 16 na plataforma (os outros já esperam no balão): bem mais leve no celular
		if i >= NA_SALA:
			break
		a.state = Actor.State.GROUND
		a.visible = true
		a.collision_layer = Actor.LAYER_ACTORS
		a.global_position = sala.ponto(i)
		a.yaw = _rng.randf() * TAU
		a.reset_physics_interpolation()
		i += 1
	rig.follow_actor(player)
	rig.yaw = player.yaw
	# armas de treino (somem quando o balão sai)
	var treino := [weapons[0], weapons[4], weapons[1]]
	for k in treino.size():
		var pos: Vector3 = sala.centro + Vector3(-4.0 + k * 4.0, 0.0, -9.0)
		var w: WeaponData = treino[k]
		spawn_weapon_pickup(w, pos)
		_sala_pickups.append(_all_pickups[-1])
		_spawn_item(LootPickup.Kind.AMMO, 200, pos + Vector3(0, 0, 1.4), w.ammo_type)
		_sala_pickups.append(_all_pickups[-1])
	message.emit("Sala de espera — armas de treino, sem dano")

func _tick_sala(delta: float) -> void:
	espera_restante -= delta
	for a in actors:
		if (a != player or autopilot) and a.state == Actor.State.GROUND:
			sala.vagar(a, delta)
	var seg := ceili(espera_restante)
	if seg != _ultimo_seg and seg <= 5 and seg > 0:
		Sfx.play("contagem", -4.0)
	_ultimo_seg = seg
	if espera_restante <= 0.0:
		_fechar_sala()

func _fechar_sala() -> void:
	aquecendo = false
	Sfx.play("vai", -2.0)
	hud.fade(0.35)
	for p in _sala_pickups:
		if is_instance_valid(p) and not p.taken:
			take_pickup(p, null)
	_sala_pickups.clear()
	for a in actors:
		a.reiniciar_para_balao(melee)
	sala.queue_free()
	sala = null
	_start_ship()

## Botão voltar do Android / ESC: abre (ou fecha) o menu de pausa.
func voltar() -> void:
	hud.toggle_pause()

func _random_loot(p: Vector3) -> void:
	var r := _rng.randf()
	if r < 0.45:
		var w := _pick_weapon()
		spawn_weapon_pickup(w, p)
		_spawn_item(LootPickup.Kind.AMMO, _ammo_amount(w.ammo_type), p + Vector3(0.9, 0, 0.3), w.ammo_type)
	elif r < 0.68:
		var t := _rng.randi_range(1, 4)
		_spawn_item(LootPickup.Kind.AMMO, _ammo_amount(t), p, t)
	elif r < 0.82:
		_spawn_item(LootPickup.Kind.BANDAGE, 3, p)
	elif r < 0.93:
		_spawn_item(LootPickup.Kind.SHIELD, 1, p)
	else:
		_spawn_item(LootPickup.Kind.MEDKIT, 1, p)

func _pick_weapon() -> WeaponData:
	var weights := {"rojao": 30, "vespa_smg": 25, "faisca_ar": 20, "trovao": 15, "agulha": 7}
	var total := 0
	for v in weights.values():
		total += v
	var roll := _rng.randi_range(1, total)
	for w in weapons:
		roll -= int(weights.get(w.id, 0))
		if roll <= 0:
			return w
	return weapons[0]

func _ammo_amount(t: int) -> int:
	return {1: 40, 2: 30, 3: 10, 4: 6}.get(t, 20)

func _register_pickup(p: LootPickup) -> void:
	var key := Vector2i(floori(p.global_position.x / PICKUP_CELL), floori(p.global_position.z / PICKUP_CELL))
	if not _pickup_grid.has(key):
		_pickup_grid[key] = []
	_pickup_grid[key].append(p)
	_all_pickups.append(p)

## Altura do loot: o piso indicado pelo ponto (andares, plataformas) ou o chão, o que for maior.
func _loot_y(pos: Vector3) -> float:
	var chao := island.height_at(pos.x, pos.z)
	if pos.y > chao - 0.5 and pos.y < chao + 80.0:
		return maxf(pos.y, chao)
	return chao

func spawn_weapon_pickup(d: WeaponData, pos: Vector3) -> void:
	var p := LootPickup.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p)
	p.global_position = Vector3(pos.x, _loot_y(pos), pos.z)
	p.setup_weapon(d)
	_register_pickup(p)

func _spawn_item(k: LootPickup.Kind, amount: int, pos: Vector3, ammo := 1) -> void:
	var p := LootPickup.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p)
	p.global_position = Vector3(pos.x, _loot_y(pos), pos.z)
	p.setup_item(k, amount, ammo)
	_register_pickup(p)

func pickups_near(pos: Vector3, radius: float) -> Array:
	var out := []
	var cx := floori(pos.x / PICKUP_CELL)
	var cz := floori(pos.z / PICKUP_CELL)
	var r2 := radius * radius
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Array = _pickup_grid.get(Vector2i(cx + dx, cz + dz), [])
			for p in list:
				if is_instance_valid(p) and not p.taken and p.global_position.distance_squared_to(pos) <= r2:
					out.append(p)
	return out

func nearest_pickup(pos: Vector3, radius: float, who: Actor) -> LootPickup:
	var best: LootPickup = null
	var best_d := radius * radius
	var cells := ceili(radius / PICKUP_CELL)
	var cx := floori(pos.x / PICKUP_CELL)
	var cz := floori(pos.z / PICKUP_CELL)
	for dx in range(-cells, cells + 1):
		for dz in range(-cells, cells + 1):
			for p in _pickup_grid.get(Vector2i(cx + dx, cz + dz), []):
				if not is_instance_valid(p) or p.taken:
					continue
				if p.kind == LootPickup.Kind.WEAPON and (who.inventory.has_weapon_id(p.weapon.id) or (who.inventory.free_slot() < 0)):
					continue
				var d: float = p.global_position.distance_squared_to(pos)
				if d < best_d:
					best_d = d
					best = p
	return best

func take_pickup(p: LootPickup, who: Actor) -> void:
	p.taken = true
	var key := Vector2i(floori(p.global_position.x / PICKUP_CELL), floori(p.global_position.z / PICKUP_CELL))
	if _pickup_grid.has(key):
		_pickup_grid[key].erase(p)
	p.queue_free()
	if who == player and who != null:
		Sfx.play("pickup", -4.0)
		hud.toast("+ " + p.label())

func drop_inventory(a: Actor) -> void:
	var base := a.global_position
	var i := 0
	for w in a.inventory.slots:
		if w != null:
			spawn_weapon_pickup(w.data, base + Vector3(cos(i * 1.3) * 1.2, 0, sin(i * 1.3) * 1.2))
			i += 1
	for t in a.inventory.ammo:
		if a.inventory.ammo[t] > 0:
			_spawn_item(LootPickup.Kind.AMMO, a.inventory.ammo[t], base + Vector3(cos(i * 1.3) * 1.4, 0, sin(i * 1.3) * 1.4), t)
			i += 1
	if a.inventory.bandages > 0:
		_spawn_item(LootPickup.Kind.BANDAGE, a.inventory.bandages, base + Vector3(-1, 0, 1))
	if a.inventory.medkits > 0:
		_spawn_item(LootPickup.Kind.MEDKIT, a.inventory.medkits, base + Vector3(1, 0, -1))
	if a.inventory.shield_potions > 0:
		_spawn_item(LootPickup.Kind.SHIELD, a.inventory.shield_potions, base + Vector3(1, 0, 1))

# ---------------------------------------------------------------- personagens
func _spawn_actors(seed_value: int) -> void:
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	player = _make_actor("Ghost", true, Color(0.36, 0.16, 0.55))
	for i in rules.bot_count:
		var a := _make_actor(names[i % names.size()], false, BOT_COLORS[i % BOT_COLORS.size()])
		var b := BotBrain.new()
		b.setup(a, self, seed_value + i * 31)
		brains.append(b)
	if autopilot:
		var pb := BotBrain.new()
		pb.setup(player, self, seed_value + 999)
		brains.append(pb)
	alive_count = actors.size()

func _make_actor(n: String, is_player: bool, color: Color) -> Actor:
	var a := Actor.new()
	add_child(a)
	a.setup(movement, rules, self, n, is_player, color, melee)
	a.died.connect(_on_actor_died)
	a.visible = false
	a.collision_layer = 0
	actors.append(a)
	return a

func _build_ui() -> void:
	rig = CameraRig.new()
	add_child(rig)
	rig.setup(camera_cfg)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HUD.new()
	layer.add_child(hud)
	touch = TouchControls.new()
	layer.add_child(touch)
	touch.visible = Settings.is_touch()
	hud.setup(self)
	controller = PlayerController.new()
	add_child(controller)
	controller.setup(player, rig, touch, self)
	player.dealt_damage.connect(_on_player_dealt)
	player.damaged.connect(func(_amt: float, _h: bool, att: Actor) -> void: hud.flash_damage(att))

func _start_ship() -> void:
	var a := _rng.randf() * TAU
	var dir := Vector3(cos(a), 0, sin(a))
	var half := rules.map_size * 0.5
	var side := Vector3(-dir.z, 0, dir.x) * _rng.randf_range(-0.2, 0.2) * half
	var from := -dir * half * 0.95 + side + Vector3.UP * rules.ship_height
	var to := dir * half * 0.95 + side + Vector3.UP * rules.ship_height
	ship = DropShip.new()
	ship.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ship)
	ship.setup(from, to, rules.ship_speed)
	ship.finished.connect(_on_ship_finished)
	rig.follow_ship(ship)
	rig.yaw = atan2(-dir.x, -dir.z) + 0.6
	rig.pitch = -0.35
	touch.in_ship = true
	message.emit("Toque em SALTAR para pular do balão!")

func ship_progress() -> float:
	return ship.progress if is_instance_valid(ship) else 1.0

func pick_landing(rng: RandomNumberGenerator) -> Vector3:
	if rng.randf() < 0.65:
		var v: Dictionary = island.village_info[rng.randi() % island.village_info.size()]
		var p: Vector3 = v.pos
		var r: float = v.radius
		return p + Vector3(rng.randf_range(-r, r) * 0.6, 0, rng.randf_range(-r, r) * 0.6)
	return island.random_land_point(rng, rules.island_radius * 0.9)

func eject(a: Actor) -> void:
	if a.state != Actor.State.IN_SHIP:
		return
	var p := ship.drop_position() if is_instance_valid(ship) else Vector3(0, rules.ship_height, 0)
	a.global_position = p + Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3))
	a.reset_physics_interpolation()
	a.state = Actor.State.SKYDIVE
	a.visible = true
	a.collision_layer = Actor.LAYER_ACTORS
	if is_instance_valid(ship):
		a.velocity = (ship.end_point - ship.start_point).normalized() * 6.0
	if a == player:
		rig.follow_actor(player)
		touch.in_ship = false
		message.emit("Paraquedas abre sozinho a %dm" % int(movement.parachute_open_height))

func _on_ship_finished() -> void:
	for a in actors:
		if a.state == Actor.State.IN_SHIP:
			eject(a)
	zone.start(zone_cfg.delay_after_ship)

func _start_stress() -> void:
	# Teste de estresse: todos nascem perto do centro já armados.
	for a in actors:
		var p := island.random_land_point(_rng, 45.0)
		a.global_position = p + Vector3.UP * 1.0
		a.state = Actor.State.GROUND
		a.visible = true
		a.collision_layer = Actor.LAYER_ACTORS
		var w := weapons[_rng.randi() % weapons.size()]
		a.inventory.slots[0] = WeaponInstance.new(w)
		a.inventory.ammo[w.ammo_type] = 300
		a.inventory.current = 0
		a.visual.set_weapon(w)
	for b in brains:
		b.mode = BotBrain.Mode.ROAM
	rig.follow_actor(player)
	touch.in_ship = false
	zone.start(5.0)

# ---------------------------------------------------------------- consultas para bots
func find_visible_enemy(me: Actor, max_dist: float) -> Actor:
	var best: Actor = null
	var best_d := max_dist * max_dist
	var fwd := -me.global_basis.z
	for a in actors:
		if a == me or not a.alive or a.state != Actor.State.GROUND:
			continue
		var to := a.global_position - me.global_position
		var d := to.length_squared()
		if d >= best_d:
			continue
		# Campo de visão de ~220°, mas "ouve" quem está muito perto.
		if d > 64.0 and fwd.dot(to.normalized()) < -0.35:
			continue
		if not has_line_of_sight(me, a):
			continue
		best_d = d
		best = a
	return best

func has_line_of_sight(a: Actor, b: Actor) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a.eye_position(), b.eye_position(), Actor.LAYER_WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(q)

# ---------------------------------------------------------------- efeitos
func spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	if from.distance_squared_to(rig.camera.global_position) < 200.0 * 200.0:
		effects.tracer(from, to, color)

func spawn_impact(pos: Vector3, _normal: Vector3) -> void:
	if Settings.efeitos and pos.distance_squared_to(rig.camera.global_position) < 80.0 * 80.0:
		effects.impact(pos)

func spawn_projectile(shooter: Actor, d: WeaponData, from: Vector3, dir: Vector3) -> void:
	var p := Projectile.new()
	add_child(p)
	p.launch(shooter, d, from, dir)

func on_player_fired(d: WeaponData) -> void:
	# Recuo previsível (sobe) + pequena aleatoriedade lateral.
	rig.add_look(_rng.randf_range(-d.recoil_yaw, d.recoil_yaw), -d.recoil_pitch * (0.6 if player.aiming else 1.0))
	hud.on_fired()

func _on_player_dealt(target: Actor, amount: float, headshot: bool, point: Vector3, shield_broke: bool) -> void:
	if Settings.exibir_dano:
		effects.damage_number(point, amount, headshot, target.shield > 0.0)
	hud.hit_marker(headshot, not target.alive)
	if not target.alive:
		Sfx.play("kill", -2.0)
		if Settings.efeitos_abate:
			hud.efeito_abate()
		Settings.vibrar(60)
	elif shield_broke:
		Sfx.play("shield_break", -2.0)
	elif headshot:
		Sfx.play("headshot", -2.0)
	else:
		Sfx.play("hit", -4.0)

func _on_actor_died(victim: Actor, killer: Actor, source: String, headshot: bool) -> void:
	victim.place = alive_count
	if victim == player:
		if killer != null and killer != player:
			causa_morte = "Eliminado por %s (%s)" % [killer.display_name, source]
		elif source == "Tempestade":
			causa_morte = "Eliminado pela tempestade"
		elif source == "Queda":
			causa_morte = "Eliminado por dano de queda"
		else:
			causa_morte = "Eliminado (%s)" % source
	alive_count -= 1
	var text := ""
	if killer != null:
		text = "%s eliminou %s (%s)" % [killer.display_name, victim.display_name, source]
	else:
		text = "%s foi eliminado (%s)" % [victim.display_name, source]
	kill_feed.emit(text, headshot)
	if killer == player:
		message.emit("Eliminou %s! %d abate(s)" % [victim.display_name, player.kills])
	if finished:
		return
	if victim == player:
		_finish(false, victim.place)
	elif alive_count <= 1 and player.alive:
		player.place = 1
		_finish(true, 1)

func _finish(victory: bool, place: int) -> void:
	finished = true
	if victory:
		player.visual.set_crown(true)
	await get_tree().create_timer(1.2 if victory else 1.0).timeout
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	match_ended.emit(victory, place)

# ---------------------------------------------------------------- laço
var prof_brains_us := 0
func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	if aquecendo:
		_tick_sala(delta)
		return
	for b in brains:
		b.update(delta)
	prof_brains_us = Time.get_ticks_usec() - t0
	zone.tick_damage(delta, actors)

func _process(delta: float) -> void:
	match_time += delta
	island.update_streaming(rig.camera.global_position)
	# Personagens dentro do balão acompanham o balão.
	if is_instance_valid(ship):
		for a in actors:
			if a.state == Actor.State.IN_SHIP:
				a.global_position = ship.global_position
	# Anima só o loot perto da câmera (barato).
	var cam := rig.camera.global_position
	var n := _all_pickups.size()
	if n > 0:
		for k in mini(60, n):
			_anim_index = (_anim_index + 1) % n
			var p := _all_pickups[_anim_index]
			if is_instance_valid(p) and not p.taken and p.global_position.distance_squared_to(cam) < 1600.0:
				p.animate(delta * float(n) / 60.0)
	for b in _baus:
		if not b.aberto and b.global_position.distance_squared_to(cam) < 1600.0:
			b.animar(delta, cam)
	_crown_timer -= delta
	if _crown_timer <= 0.0:
		_crown_timer = 1.0
		_bots_abrem_baus()
		_update_crown()
		var kept: Array[LootPickup] = []
		for p in _all_pickups:
			if is_instance_valid(p) and not p.taken:
				kept.append(p)
		_all_pickups = kept
	var near := player.nearest_weapon_pickup() if player.inventory.free_slot() < 0 else null
	touch.context_swap = ("Trocar: " + near.weapon.display_name) if near != null else ""
	if player.state == Actor.State.GROUND and bau_perto(player.global_position) != null:
		touch.context_swap = "Abrir baú"
	hud.swap_hint = touch.context_swap

## O líder de abates usa a coroa (visível a todos).
func _update_crown() -> void:
	var best: Actor = null
	for a in actors:
		if a.alive and a.kills > 0 and (best == null or a.kills > best.kills):
			best = a
	if best != _crown_holder:
		if is_instance_valid(_crown_holder) and not (finished and _crown_holder == player):
			_crown_holder.visual.set_crown(false)
		_crown_holder = best
		if best != null:
			best.visual.set_crown(true)
			if best == player:
				message.emit("Você é o Rei da Partida! A coroa é sua (por enquanto).")

## Bots abrem baús em que esbarram (checado 1x por segundo).
func _bots_abrem_baus() -> void:
	for a in actors:
		if a == player or not a.alive or a.state != Actor.State.GROUND:
			continue
		abrir_bau_perto(a)
