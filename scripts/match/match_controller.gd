class_name MatchController
extends Node3D
## Partida solo: balão → salto → loot → combate → zona → vitória (a coroa).

signal kill_feed(text: String, headshot: bool)
signal message(text: String)
signal match_ended(victory: bool, place: int)
## O jogador já caiu e sobrou só um: quem venceu.
signal vencedor_definido(vencedor: Actor)

const BOT_NAMES := ["Pipoca", "Trovinha", "Biscoito", "Zumbido", "Faísca", "Rabanete", "Mochi", "Bolota", "Cometa", "Gengibre",
	"Tufão", "Jujuba", "Pirata", "Coral", "Neblina", "Caramelo", "Tatu", "Brigadeiro", "Lampião", "Quindim", "Radar", "Polvo",
	"Paçoca", "Trovão", "Canjica", "Marola", "Fubá", "Cajuína", "Faro Fino", "Sagu", "Girassol", "Toró",
	"Xodó", "Mandioca", "Peteca", "Vagalume", "Curió", "Tapioca", "Rojão", "Amora", "Siri", "Bambu",
	"Pitanga", "Brisa", "Farofa", "Guaraná", "Capivara", "Zagueiro", "Cuscuz", "Jacaré", "Sereno", "Pamonha",
	"Ventania", "Goiabada", "Sabiá", "Pinhão", "Cadarço", "Bem-te-vi", "Maré", "Broa", "Cascudo", "Lagarta",
	"Ouriço", "Chimarrão", "Tucano", "Açaí", "Beiju", "Moleque", "Quiabo", "Relâmpago", "Dendê", "Esquilo",
	"Cambalhota", "Melado", "Granizo", "Tainha", "Rapadura", "Mingau", "Sardinha", "Corisco", "Jambo", "Buriti",
	"Pé de Moleque", "Catavento", "Umbu", "Garoa", "Berimbau", "Lambari", "Pimenta", "Seriema", "Bicho-Preguiça", "Cocada",
	"Tangerina", "Arara", "Estilingue", "Cupuaçu", "Pipa", "Tamanduá", "Marmota"]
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
var mochila: Mochila
var mapa: MapaGrande
var marcacoes: Marcacoes
var controller: PlayerController
var player: Actor
var actors: Array[Actor] = []
var brains: Array[BotBrain] = []
var weapons: Array[WeaponData] = []
var melee: WeaponData
var alive_count := 0
var finished := false
var match_time := 0.0
var ciclo: DayNightCycleManager     # null = iluminação original
var stress := false
var servidor := false    # partida do servidor dedicado (PartidaServidor)
var cliente := false     # partida online neste aparelho (PartidaCliente)
var autopilot := false   # teste: o jogador é controlado por um bot

var _rng := RandomNumberGenerator.new()
## Destruição modular: torres de peças (grade + sustentação) e o ponto fraco da picareta.
var ponto_fraco: PontoFraco
var estruturas: Node3D
var _estruturas_sala: Node3D
var _pickup_grid := {}
var _all_pickups: Array[LootPickup] = []
var _crown_holder: Actor
var _crown_timer := 0.0
var _anim_index := 0
var efeito_queda: EfeitoQueda
var _baus: Array[Bau] = []
## Sala de espera: sem dano até o balão sair.
var aquecendo := false
var abates: KillAnnouncerManager
var espera_restante := 0.0
var sala: SalaEspera
var _sala_pickups: Array[LootPickup] = []
## Como o jogador morreu (para a tela de eliminado).
var causa_morte := ""
## Quem eliminou o jogador (o espectador começa por ele).
var algoz: Actor
## Quem a câmera e o HUD acompanham: o jogador ou, no modo espectador, o assistido.
var foco: Actor
var espectador: Espectador
var vencedor: Actor
var _ultimo_seg := -1

## Total de participantes (jogador + bots): o escolhido no lobby. "--participantes=N" só para teste.
const MODOS := {50: "res://config/modo_classico.tres", 100: "res://config/modo_intenso.tres"}
var modo: ModoConfig
static func participantes() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--participantes="):
			return clampi(int(a.get_slice("=", 1)), 2, 100)
	return Settings.participantes

func _ready() -> void:
	process_physics_priority = -10   # bots decidem antes dos Actors se moverem
	Diagnostico.mudar_fase("carregando partida")
	MusicManager.prepare_match()
	stress = "--stress" in OS.get_cmdline_user_args()
	autopilot = "--autopilot" in OS.get_cmdline_user_args()
	if not cliente and not servidor:
		CenarioRede.limpar()
	_semear()
	var seed_value := _rng.randi()
	var yamato := so_yamato or Settings.map_id == "yamato"
	rules = load("res://config/match_yamato.tres" if yamato else "res://config/match_default.tres")
	rules = rules.duplicate()
	modo = load(MODOS[100 if _total() > 50 else 50])
	if yamato:                      # a ilha antiga continua com os 20 dela
		rules.bot_count = _total() - 1
	movement = load("res://config/movement_default.tres")
	camera_cfg = load("res://config/camera_default.tres")
	zone_cfg = load("res://config/zone_yamato.tres" if yamato else "res://config/zone_default.tres")
	for f in ["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"]:
		weapons.append(load("res://resources/weapons/%s.tres" % f))
	melee = load("res://resources/weapons/martelo.tres")
	WeaponModels.preparar(weapons)

	var env_sun := _build_environment()
	island = YamatoMap.new() if yamato else IslandBuilder.new()
	add_child(island)
	island.lado_mapa = rules.map_size
	island.build(rules, seed_value, Settings.quality)
	island.configure_environment(env_sun[0], env_sun[1], Settings.quality)
	_sol = env_sun[1]
	_sombra_base = _sol.shadow_enabled
	if yamato and DayNightCycleManager.ligado():
		ciclo = DayNightCycleManager.new()
		add_child(ciclo)
		ciclo.setup(env_sun[0], _sol, island, func() -> float: return match_time, Settings.quality)
		if OS.is_debug_build():
			var painel := DayNightDebugPanel.new()
			add_child(painel)
			painel.setup(ciclo)
	effects = Effects.new()
	effects.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(effects)
	Vidracas.efeitos = effects
	agua = WaterManager.new()
	agua.name = "Agua"
	add_child(agua)
	agua.setup(island, self, Settings.quality)
	ponto_fraco = PontoFraco.new()
	ponto_fraco.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ponto_fraco)
	zone = ZoneController.new()
	zone.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(zone)
	zone.setup(zone_cfg, island, seed_value)
	zone.warning.connect(func(t: String) -> void: message.emit(t))
	_spawn_loot()
	_spawn_veiculos()
	BuildingGridManager.limpar()
	estruturas = Node3D.new()
	estruturas.name = "Estruturas"
	add_child(estruturas)
	_spawn_estruturas.call_deferred(seed_value)
	_spawn_actors(seed_value)
	_build_ui()
	_comecar()

func _semear() -> void:
	_rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--semente="):
			_rng.seed = int(a.get_slice("=", 1))

func _total() -> int:
	return participantes()

## Distância até quem está vendo (a câmera; no servidor, a pessoa mais perto).
func distancia_publico(p: Vector3) -> float:
	return p.distance_to(rig.camera.global_position)

func _comecar() -> void:
	if stress:
		MusicManager.transition_to_match()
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
	var internos: Dictionary = island._content.construcoes.loot_interno if island is YamatoMap else {}
	var municao: Dictionary = island._content.construcoes.municao if island is YamatoMap else {}
	for p in island.loot_points:
		if modo.loot != 1.0:
			# ajuste de quantidade do modo: menos pontos, ou um segundo item ao lado
			if _rng.randf() > modo.loot:
				continue
			if _rng.randf() < modo.loot - 1.0:
				_random_loot(p + Vector3(-0.8, 0, -0.4), p + Vector3(-0.4, 0, -1.0))
		var primeiro := _all_pickups.size()
		if _rng.randf() < rules.chest_chance:
			_spawn_bau(p)
			if internos.has(p):
				Toon.set_range(_baus[-1], KitConstrucao.MOBILIA)
		else:
			_random_loot(p, municao.get(p, p + Vector3(0.9, 0, 0.3)))
			if internos.has(p):
				for i in range(primeiro, _all_pickups.size()):
					Toon.set_range(_all_pickups[i], KitConstrucao.MOBILIA)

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
	if _rng.randf() < 0.45:
		_spawn_item(LootPickup.Kind.GRENADE, _rng.randi_range(1, 2), c - frente * 0.6)
	var extra := _rng.randf()
	if extra < 0.16:
		_spawn_item(LootPickup.Kind.NUCLEO, 1, c - frente * 0.6 + lado * 0.8)
	elif extra < 0.26:
		_spawn_item(LootPickup.Kind.DRONE, 1, c - frente * 0.6 + lado * 0.8)
	if a == player:
		hud.toast("Baú aberto!")
		rig.shake = maxf(rig.shake, 0.4)
	return true

# ---------------------------------------------------------------- picareta no cenário
func golpear_cenario(a: Actor, hit: Dictionary, dano: float, dir: Vector3) -> void:
	var eu := a == player
	var col: Object = hit.collider
	var forma := int(hit.get("shape", 0))
	if col is DestructiblePiece:
		_golpear_peca(a, col as DestructiblePiece, hit, dano * DestruicaoDados.MULT_PICARETA)
		return
	if Vidracas.tentar(hit, dir):
		return
	# ponto fraco também vale para árvores, pedras e carros (só o jogador)
	var critico := false
	if eu and not island.consultar(col, forma).is_empty():
		critico = ponto_fraco.golpe(col, forma, hit.position, hit.normal, get_world_3d().direct_space_state)
		if critico:
			dano *= 2.0
	var r: Dictionary = island.golpear(col, forma, hit.position, dano)
	if r.is_empty():
		# parede, chão, casa: só lascas e som (não destrói)
		if eu:
			effects.estilhacos(hit.position, Color(0.6, 0.58, 0.55), 4, 2.5, 0.06)
			Sfx.play_at("golpe_pedra", hit.position, -6.0)
		return
	var mat: String = r.material
	var cor: Color = r.cor
	# material de construção para quem golpeou
	var tipo_mat: int = {"madeira": 0, "pedra": 1, "metal": 2}.get(mat, 1)
	a.inventory.ganhar_material(tipo_mat, DestruicaoDados.MATERIAL_POR_GOLPE[tipo_mat] + (DestruicaoDados.MATERIAL_AO_DESTRUIR[tipo_mat] if r.destruido else 0))
	if eu:
		hud.material_ganho(tipo_mat)
	if not eu and a.global_position.distance_squared_to(foco.global_position) > 60.0 * 60.0:
		return
	effects.estilhacos(hit.position, cor, 8 if eu else 4, 3.5, 0.09)
	Sfx.play_at("golpe_" + mat, hit.position, 0.0 if eu else -6.0)
	if eu:
		hud.hit_marker(false, false)
		hud.golpe_obj(r.frac)
		rig.shake = maxf(rig.shake, 0.25)
		_feedback_critico(critico, hit.position, dano)
	if r.destruido:
		if eu:
			ponto_fraco.esconder()
		Sfx.play_at("quebra_" + mat, r.pos, 2.0 if eu else -4.0)
		effects.estilhacos(r.pos + Vector3(0, 1.0, 0), cor, 22, 6.0, 0.16)
		effects.estilhacos(r.pos + Vector3(0, 2.2, 0), cor.lightened(0.2), 14, 5.0, 0.12)
		if r.has("malha") and mat == "madeira":
			effects.queda_arvore(r.malha, r.xf, dir, r.get("custom", Color(0.5, 0.5, 0.5, 0.0)))
		if eu:
			rig.shake = 0.8
			hud.toast("Destruído!")
			Settings.vibrar(40)

## Golpe de picareta numa peça da grade (parede, piso, rampa, pilar, bloco).
func _golpear_peca(a: Actor, pc: DestructiblePiece, hit: Dictionary, dano: float) -> void:
	var eu := a == player
	var critico := false
	if eu:
		critico = ponto_fraco.golpe(pc, -1, hit.position, hit.normal, get_world_3d().direct_space_state)
	var feito := pc.take_damage(dano, critico)
	if not (pc is PecaConstruida):
		a.inventory.ganhar_material(pc.material_type, DestruicaoDados.MATERIAL_POR_GOLPE[pc.material_type])
		if eu:
			hud.material_ganho(pc.material_type)
	if not eu and a.global_position.distance_squared_to(foco.global_position) > 60.0 * 60.0:
		return
	var mat: String = ["madeira", "pedra", "metal"][pc.material_type]
	var cor: Color = [Color(0.62, 0.42, 0.22), Color(0.6, 0.6, 0.63), Color(0.55, 0.6, 0.68)][pc.material_type]
	effects.estilhacos(hit.position, cor, 7 if eu else 3, 3.5, 0.08)
	Sfx.play_at("golpe_" + mat, hit.position, 0.0 if eu else -6.0)
	if eu:
		hud.hit_marker(false, false)
		hud.golpe_obj(maxf(pc.hp, 0.0) / pc.max_hp)
		rig.shake = maxf(rig.shake, 0.25)
		_feedback_critico(critico, hit.position, feito)
	if pc.destruida:
		Sfx.play_at("quebra_" + mat, pc.centro(), 1.0 if eu else -4.0)
		if eu:
			ponto_fraco.esconder()
			rig.shake = 0.6
			Settings.vibrar(30)

## Efeito de objeto do cenário destruído por explosão (árvore tomba, lascas, som).
func efeito_quebra(r: Dictionary, dir: Vector3) -> void:
	var mat: String = r.get("material", "pedra")
	var cor: Color = r.get("cor", Color(0.5, 0.5, 0.5))
	Sfx.play_at("quebra_" + mat, r.pos, 0.0)
	effects.estilhacos((r.pos as Vector3) + Vector3(0, 1.0, 0), cor, 14, 6.0, 0.14)
	if r.has("malha") and mat == "madeira":
		effects.queda_arvore(r.malha, r.xf, dir, r.get("custom", Color(0.5, 0.5, 0.5, 0.0)))

## Número do golpe (branco; dourado no ponto fraco) e som de acerto crítico.
func _feedback_critico(critico: bool, pos: Vector3, dano: float) -> void:
	if Settings.exibir_dano:
		effects.damage_number(pos, dano, critico, false)
	if critico:
		Sfx.play("headshot", -5.0)
		Settings.vibrar(15)

## Tiros e projéteis também quebram peças (fração do dano).
func atingir_estrutura(atirador: Actor, pc: DestructiblePiece, dano: float, ponto: Vector3) -> void:
	var feito := pc.take_damage(dano * DestruicaoDados.MULT_BALA)
	if atirador == player and feito > 0.0:
		hud.golpe_obj(maxf(pc.hp, 0.0) / pc.max_hp)
		if Settings.exibir_dano:
			effects.damage_number(ponto, feito, false, false)

## O que está na mira da picareta (para a HUD): {vida, total, nome} ou {}.
func info_destrutivel(hit: Dictionary) -> Dictionary:
	if hit.is_empty():
		return {}
	var col: Object = hit.collider
	if col is DestructiblePiece:
		var pc := col as DestructiblePiece
		return {} if pc.destruida else {"vida": pc.hp, "total": pc.max_hp, "nome": pc.nome()}
	return island.consultar(col, int(hit.get("shape", 0)))

## Torres de vigia de madeira em pontos planos e livres do mapa (esperam 1 quadro de física
## para os raios enxergarem as casas e não montar torre dentro de nenhuma).
var so_yamato := false           # 4x4: sempre no Yamatō, qualquer que seja o mapa escolhido
var equipes := false             # há times: aliados não se ferem e o espectador fica no time
var tregua := false              # entre as rodadas: ninguém se machuca
var congelado := false           # começo de rodada: ninguém anda nem atira
var torres: Array = []           # [posição, giro] das torres de vigia montadas
func _spawn_estruturas(seed_value: int) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 77
	var space := get_world_3d().direct_space_state
	var feitas: Array[Vector3] = []
	for tentativa in 300:
		if feitas.size() >= DestruicaoDados.TORRES_NO_MAPA:
			break
		var p: Vector3 = island.random_land_point(rng, rules.island_radius * 0.85)
		var longe := true
		for f in feitas:
			if f.distance_to(p) < 70.0:
				longe = false
				break
		if not longe:
			continue
		var hmin := INF
		var hmax := -INF
		var livre := true
		for o in [Vector3(0, 0, 0), Vector3(4.5, 0, 4.5), Vector3(-4.5, 0, 4.5), Vector3(4.5, 0, -4.5), Vector3(-4.5, 0, -4.5), Vector3(0, 0, -8.5)]:
			var q: Vector3 = p + o
			var h: float = island.height_at(q.x, q.z)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 30.0, q.z), Vector3(q.x, h - 1.0, q.z), Actor.LAYER_WORLD))
			if hit.is_empty() or (hit.position as Vector3).y > h + 0.4 or not island.is_land(q.x, q.z):
				livre = false
				break
		if not livre or hmax - hmin > 1.2:
			continue
		torres.append([Vector3(p.x, hmin - 0.05, p.z), rng.randi() % 4])
		Estruturas.torre_vigia(estruturas, torres[-1][0], torres[-1][1])
		feitas.append(p)

# ---------------------------------------------------------------- sala de espera
const NA_SALA := 16

func _abrir_sala() -> void:
	Diagnostico.mudar_fase("sala")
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
	# estrutura de treino para testar a picareta, o ponto fraco e o desmoronamento em cadeia
	_estruturas_sala = Node3D.new()
	add_child(_estruturas_sala)
	Estruturas.torre_teste(_estruturas_sala, sala.centro + Vector3(-9.0, 0.0, 14.0), DestructiblePiece.MaterialType.PEDRA, false)
	message.emit("Sala de espera — armas de treino, sem dano. Quebre a torre com a picareta!")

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
	Diagnostico.mudar_fase("balao")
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
	if is_instance_valid(_estruturas_sala):
		_estruturas_sala.queue_free()
	ponto_fraco.esconder()
	sala = null
	_start_ship()

## Botão voltar do Android / ESC: abre (ou fecha) o menu de pausa.
func voltar() -> void:
	if mapa != null and mapa.aberto:
		mapa.fechar()
		return
	if mochila != null and mochila.aberta:
		mochila.fechar()
		return
	hud.toggle_pause()

func _random_loot(p: Vector3, municao: Vector3) -> void:
	var r := _rng.randf()
	if r < 0.45:
		var w := _pick_weapon()
		spawn_weapon_pickup(w, p)
		_spawn_item(LootPickup.Kind.AMMO, _ammo_amount(w.ammo_type), municao, w.ammo_type)
	elif r < 0.68:
		var t := _rng.randi_range(1, 4)
		_spawn_item(LootPickup.Kind.AMMO, _ammo_amount(t), p, t)
	elif r < 0.75:
		_spawn_item(LootPickup.Kind.GRENADE, _rng.randi_range(1, 2), p)
	elif r < 0.775:
		_spawn_item(LootPickup.Kind.NUCLEO, 1, p)
	elif r < 0.79:
		_spawn_item(LootPickup.Kind.DRONE, 1, p)
	elif r < 0.84:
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

func spawn_weapon_pickup(d: WeaponData, pos: Vector3, pente := -1) -> LootPickup:
	var p := LootPickup.new()
	p.pente = pente
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p)
	p.global_position = Vector3(pos.x, _loot_y(pos), pos.z)
	p.setup_weapon(d)
	_register_pickup(p)
	return p

func _spawn_item(k: LootPickup.Kind, amount: int, pos: Vector3, ammo := 1) -> LootPickup:
	var p := LootPickup.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p)
	p.global_position = Vector3(pos.x, _loot_y(pos), pos.z)
	p.setup_item(k, amount, ammo)
	_register_pickup(p)
	return p

func pickups_near(pos: Vector3, radius: float) -> Array:
	var out := []
	var cx := floori(pos.x / PICKUP_CELL)
	var cz := floori(pos.z / PICKUP_CELL)
	var r2 := radius * radius
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Array = _pickup_grid.get(Vector2i(cx + dx, cz + dz), [])
			for p in list:
				if is_instance_valid(p) and not p.taken and not p.em_voo() and p.global_position.distance_squared_to(pos) <= r2:
					out.append(p)
	return out

func nearest_pickup(pos: Vector3, radius: float, who: Actor, ignorar := {}) -> LootPickup:
	var best: LootPickup = null
	var best_d := radius * radius
	var cells := ceili(radius / PICKUP_CELL)
	var cx := floori(pos.x / PICKUP_CELL)
	var cz := floori(pos.z / PICKUP_CELL)
	for dx in range(-cells, cells + 1):
		for dz in range(-cells, cells + 1):
			for p in _pickup_grid.get(Vector2i(cx + dx, cz + dz), []):
				if not is_instance_valid(p) or p.taken or p.em_voo():
					continue
				if p.kind == LootPickup.Kind.WEAPON and (who.inventory.has_weapon_id(p.weapon.id) or (who.inventory.free_slot() < 0)):
					continue
				var d: float = p.global_position.distance_squared_to(pos)
				var dy: float = p.global_position.y - pos.y
				d += dy * dy * 8.0       # outro andar custa bem mais que o mesmo tanto no chão
				if d < best_d and float(ignorar.get(p, -1.0)) < match_time:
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

## Loot de quem foi eliminado: "explode" do corpo em arcos e se espalha em volta (armas mais
## longe, munição e cura mais perto), sem atravessar paredes.
func drop_inventory(a: Actor) -> void:
	var base := a.global_position
	var itens: Array = []   # [tipo, dado, quantidade, munição]
	for w in a.inventory.slots:
		if w != null:
			itens.append([-1, w.data, 0, 0])
	for t in a.inventory.ammo:
		if a.inventory.ammo[t] > 0:
			itens.append([LootPickup.Kind.AMMO, null, a.inventory.ammo[t], t])
	if a.inventory.bandages > 0:
		itens.append([LootPickup.Kind.BANDAGE, null, a.inventory.bandages, 0])
	if a.inventory.medkits > 0:
		itens.append([LootPickup.Kind.MEDKIT, null, a.inventory.medkits, 0])
	if a.inventory.shield_potions > 0:
		itens.append([LootPickup.Kind.SHIELD, null, a.inventory.shield_potions, 0])
	if a.inventory.granadas > 0:
		itens.append([LootPickup.Kind.GRENADE, null, a.inventory.granadas, 0])
	if a.escudo != null:
		itens.append([LootPickup.Kind.NUCLEO, null, 1, 0])
	if a.drone != null:
		itens.append([LootPickup.Kind.DRONE, null, 1, 0])
	if itens.is_empty():
		return
	var space := get_world_3d().direct_space_state
	var origem := base + Vector3(0, 1.0, 0)
	var giro := randf() * TAU
	var n := itens.size()
	for i in n:
		var it: Array = itens[i]
		var ang := giro + TAU * float(i) / float(n) + randf_range(-0.25, 0.25)
		var raio := (randf_range(1.7, 2.6) if int(it[0]) < 0 else randf_range(1.0, 1.9))
		var dir := Vector3(cos(ang), 0, sin(ang))
		var de := base + Vector3(0, 0.5, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(de, de + dir * raio, Actor.LAYER_WORLD))
		if hit:
			raio = maxf(de.distance_to(hit.position) - 0.35, 0.25)
		var alvo := base + dir * raio
		var p: LootPickup
		if int(it[0]) < 0:
			spawn_weapon_pickup(it[1], alvo)
		else:
			_spawn_item(it[0], it[2], alvo, it[3])
		p = _all_pickups[_all_pickups.size() - 1]
		if a.visible:
			p.voar(origem, float(i) * 0.035)
	if a.visible and a.global_position.distance_squared_to(rig.camera.global_position) < 6400.0:
		Sfx.play_at("espalhar", origem, -2.0)

# ---------------------------------------------------------------- personagens
func _spawn_actors(seed_value: int) -> void:
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	player = _make_actor(Perfil.nome, true, Color(0.36, 0.16, 0.55))
	foco = player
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
	_espera.resize(brains.size())
	for i in actors.size():
		actors[i]._fase = i

func _make_actor(n: String, is_player: bool, color: Color) -> Actor:
	var a := Actor.new()
	add_child(a)
	a.setup(movement, rules, self, n, is_player, color, melee)
	a.died.connect(_on_actor_died)
	a.visible = false
	a.collision_layer = 0
	a.team = actors.size()   # solo: cada um é o seu time (sem isto os avisos de som tratavam todos como aliados)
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
	mochila = Mochila.new()
	layer.add_child(mochila)
	mochila.setup(self)
	marcacoes = Marcacoes.new()
	add_child(marcacoes)
	marcacoes.setup(self)
	mapa = MapaGrande.new()
	layer.add_child(mapa)
	mapa.setup(self)
	hud.setup(self)
	abates = KillAnnouncerManager.new()
	add_child(abates)
	abates.setup(player)
	controller = PlayerController.new()
	add_child(controller)
	controller.setup(player, rig, touch, self)
	player.dealt_damage.connect(_on_player_dealt)
	efeito_queda = EfeitoQueda.new()
	add_child(efeito_queda)
	efeito_queda.setup(self)
	player.parachute_opened.connect(func() -> void:
		rig.shake = maxf(rig.shake, 0.7)
		Settings.vibrar(35))
	player.damaged.connect(func(amt: float, h: bool, att: Actor) -> void: hud.flash_damage(att, amt, h))

func _start_ship() -> void:
	MusicManager.transition_to_match()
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
	message.emit("Toque em SALTAR para pular da aeronave!")

func ship_progress() -> float:
	return ship.progress if is_instance_valid(ship) else 1.0

func pick_landing(rng: RandomNumberGenerator) -> Vector3:
	if rng.randf() < modo.chance_local:
		var v: Dictionary = island.village_info[_sortear_local(rng)]
		var p: Vector3 = v.pos
		var r: float = v.radius
		return p + Vector3(rng.randf_range(-r, r) * 0.6, 0, rng.randf_range(-r, r) * 0.6)
	return island.random_land_point(rng, rules.island_radius * 0.9)

## Quantos bots já escolheram cada localidade.
var _pousos := PackedInt32Array()
## Localidade do pouso. No modo intenso o peso cresce com o tamanho do lugar, cai com quem já
## escolheu ir para lá e sobe perto da rota do balão: há lugares cheios, médios e quase vazios,
## sem todo mundo no mesmo bairro.
func _sortear_local(rng: RandomNumberGenerator) -> int:
	var n := island.village_info.size()
	if not modo.dividir_locais:
		return rng.randi() % n
	if _pousos.size() != n:
		_pousos.resize(n)
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	if is_instance_valid(ship):
		a = Vector2(ship.start_point.x, ship.start_point.z)
		b = Vector2(ship.end_point.x, ship.end_point.z)
	var total := 0.0
	var pesos := PackedFloat32Array()
	for i in n:
		var v: Dictionary = island.village_info[i]
		var raio: float = v.radius
		var peso := raio / (1.0 + _pousos[i] * 60.0 / maxf(raio, 20.0))
		var c := Vector2(v.pos.x, v.pos.z)
		if a != b and Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < 450.0:
			peso *= modo.peso_rota
		pesos.append(peso)
		total += peso
	var x := rng.randf() * total
	for i in n:
		x -= pesos[i]
		if x <= 0.0:
			return i
	return n - 1

## O bot decidiu onde vai pousar: só o destino final conta como lugar ocupado.
func confirmar_pouso(p: Vector3) -> void:
	if not modo.dividir_locais or _pousos.size() != island.village_info.size():
		return
	for i in _pousos.size():
		var v: Dictionary = island.village_info[i]
		if Vector2(p.x - v.pos.x, p.z - v.pos.z).length() < v.radius:
			_pousos[i] += 1
			return

## Últimos tiros ouvidos no mapa (anel fixo, sem alocar): os bots táticos investigam. Eles só
## sabem de onde veio o som, não quem atirou nem onde a pessoa está agora.
const SONS := 24
var _som_pos := PackedVector3Array()
var _som_t := PackedFloat32Array()
var _som_de := PackedInt32Array()
var _som_i := 0
func registrar_tiro(a: Actor) -> void:
	if not modo.taticos:
		return
	if _som_pos.is_empty():
		_som_pos.resize(SONS)
		_som_t.resize(SONS)
		_som_de.resize(SONS)
		_som_t.fill(-100.0)
	# rajada: atualiza o mesmo registro
	for i in SONS:
		if _som_de[i] == a._fase and match_time - _som_t[i] < 3.0:
			_som_t[i] = match_time
			_som_pos[i] = a.global_position
			return
	_som_pos[_som_i] = a.global_position
	_som_t[_som_i] = match_time
	_som_de[_som_i] = a._fase
	_som_i = (_som_i + 1) % SONS

## Tiro recente mais perto (Vector3.INF = silêncio).
func som_perto(quem: Actor, raio: float) -> Vector3:
	var melhor := Vector3.INF
	var melhor_d := raio * raio
	for i in _som_pos.size():
		if _som_de[i] == quem._fase or match_time - _som_t[i] > 4.0:
			continue
		var d := _som_pos[i].distance_squared_to(quem.global_position)
		if d < melhor_d:
			melhor_d = d
			melhor = _som_pos[i]
	return melhor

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
		efeito_queda.ao_saltar(a.global_position, island.height_at(a.global_position.x, a.global_position.z))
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
func _candidato_serve(a: Actor, me: Actor) -> bool:
	return a != null and a != me and a.alive and a.state == Actor.State.GROUND and a.team != me.team

## Campo de visão de ~220°, mas "ouve" quem está muito perto.
func _no_campo(para: Vector3, d2: float, fwd: Vector3) -> bool:
	return d2 <= 64.0 or fwd.dot(para) >= -0.35 * sqrt(d2)

func _sortear_candidato(me: Actor, p: Vector3, fwd: Vector3) -> int:
	if _candidatos.is_empty():
		return -1
	var i := _rng.randi() % _candidatos.size()
	var a := _candidatos[i]
	if not _candidato_serve(a, me):
		return -1
	var para := a.global_position - p
	return i if _no_campo(para, para.length_squared(), fwd) else -1

## O inimigo mais perto que "me" consegue ver: grade -> distância -> campo de visão -> e só
## então o raio, do mais perto para o mais longe, parando no primeiro visível.
func find_visible_enemy(me: Actor, max_dist: float) -> Actor:
	var p := me.global_position
	var fwd := -me.global_basis.z
	grade.perto(p, max_dist, _candidatos)
	for tent in 4:
		# dois mais perto; depois, dois sorteados: gente atrás de parede não esconde quem está exposto
		var melhor := _sortear_candidato(me, p, fwd) if tent >= 2 else -1
		var melhor_d := INF
		for i in (_candidatos.size() if tent < 2 else 0):
			var a := _candidatos[i]
			if not _candidato_serve(a, me):
				continue
			var para := a.global_position - p
			var d := para.length_squared()
			if d >= melhor_d or not _no_campo(para, d, fwd):
				continue
			melhor_d = d
			melhor = i
		if melhor < 0:
			if tent >= 2:
				continue
			return null
		var alvo := _candidatos[melhor]
		if has_line_of_sight(me, alvo):
			return alvo
		_candidatos[melhor] = null
	return null

func has_line_of_sight(a: Actor, b: Actor) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a.eye_position(), b.eye_position(), Actor.LAYER_WORLD)
	Medidor.raios += 1
	return not get_world_3d().direct_space_state.intersect_ray(q)

# ---------------------------------------------------------------- efeitos
## Buggies nas vagas escolhidas pelo mapa (Yamatō); a ilha antiga não tem veículos.
var agua: WaterManager
var veiculos: Array[Veiculo] = []
func _spawn_veiculos() -> void:
	if not island.has_method("vagas_veiculos"):
		return
	for xf: Transform3D in island.vagas_veiculos():
		var v := Veiculo.new()
		v.arena = self
		add_child(v)
		v.global_transform = xf
		veiculos.append(v)

func spawn_tracer(from: Vector3, to: Vector3, _color: Color, tipo := 0) -> void:
	if from.distance_squared_to(rig.camera.global_position) < 250.0 * 250.0:
		effects.tiro.tracante(from, to, tipo)

func spawn_impact(pos: Vector3, normal: Vector3) -> void:
	if Settings.efeitos and pos.distance_squared_to(rig.camera.global_position) < 80.0 * 80.0:
		effects.tiro.impacto(pos, normal)

## Fogo do cano, fumaça e cápsula (só perto da câmera: longe não se enxerga).
func spawn_tiro(atirador: Actor, d: WeaponData, cano: Vector3, dir: Vector3) -> void:
	if cano.distance_squared_to(rig.camera.global_position) > 90.0 * 90.0:
		return
	var lado := dir.cross(Vector3.UP).normalized()
	effects.tiro.tiro(cano, dir, lado, d.kind, atirador.global_position.y)

## Marcas de tiro de inimigos no HUD, na direção do som (passos: _sons_perto).
## Inimigos perto se movendo (passos) e veículos ligados viram marcas em volta da mira,
## direto pela posição/velocidade (não depende da animação: bot atrás da câmera anima
## devagar e o passo dele quase nunca "tocava", justo quando o aviso mais importa).
const SOM_PASSO_DIST := 32.0
const SOM_AGACHADO_DIST := 10.0
const SOM_VEICULO_DIST := 70.0
var _sons_t := 0.0
func _sons_perto(delta: float) -> void:
	_sons_t -= delta
	if _sons_t > 0.0 or player == null or not player.alive or aquecendo:
		return
	_sons_t = 0.2
	var pp := player.global_position
	var passos := []   # [distância², inimigo]
	for a in actors:
		if a == player or not a.alive or a.team == player.team or a.state != Actor.State.GROUND:
			continue
		var d2 := a.global_position.distance_squared_to(pp)
		if a.veiculo != null:
			if a.veiculo.motorista == a and d2 < SOM_VEICULO_DIST * SOM_VEICULO_DIST and absf(a.veiculo.velocidade) > 1.0:
				hud.marcar_som(a.veiculo.global_position, 2, a.get_instance_id())
			continue
		var hv := Vector2(a.velocity.x, a.velocity.z).length()
		if hv < 1.2 or not a.is_on_floor() or a.stance == Actor.Stance.PRONE:
			continue
		var alcance := SOM_AGACHADO_DIST if a.stance == Actor.Stance.CROUCH else SOM_PASSO_DIST
		if d2 < alcance * alcance:
			passos.append([d2, a])
	# só os mais próximos, e um por direção: muita gente em volta não vira uma roda de pegadas
	passos.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var dirs: Array[float] = []
	for par: Array in passos:
		var quem: Actor = par[1]
		var v := quem.global_position - pp
		var ang := atan2(v.x, v.z)
		if dirs.any(func(o: float) -> bool: return absf(angle_difference(o, ang)) < 0.6):
			continue
		dirs.append(ang)
		hud.marcar_som(quem.global_position, 0, quem.get_instance_id())
		if dirs.size() >= HUD.SOM_MAX[0]:
			break

func on_tiro_inimigo(a: Actor) -> void:
	if player == null or not player.alive or a.team == player.team:
		return
	if a.global_position.distance_squared_to(player.global_position) < 110.0 * 110.0:
		hud.marcar_som(a.global_position, 1, a.get_instance_id())

func spawn_sangue(pos: Vector3, dir: Vector3, forte: bool) -> void:
	if Settings.efeitos and pos.distance_squared_to(rig.camera.global_position) < 70.0 * 70.0:
		effects.tiro.sangue(pos, dir, forte)

func spawn_poeira(pos: Vector3, forca: float, anel: bool) -> void:
	if Settings.efeitos and pos.distance_squared_to(rig.camera.global_position) < 60.0 * 60.0:
		effects.tiro.poeira(pos, forca, anel)

func spawn_projectile(shooter: Actor, d: WeaponData, from: Vector3, dir: Vector3) -> void:
	var p := Projectile.new()
	add_child(p)
	p.launch(shooter, d, from, dir)

func on_player_fired(d: WeaponData) -> void:
	# Recuo previsível (sobe) + pequena aleatoriedade lateral.
	rig.add_look(_rng.randf_range(-d.recoil_yaw, d.recoil_yaw), -d.recoil_pitch * (0.6 if player.aiming else 1.0))
	if controller:
		controller.assist.registrar_recuo(d.recoil_pitch * (0.6 if player.aiming else 1.0))
	hud.on_fired()

func _on_player_dealt(target: Actor, amount: float, headshot: bool, point: Vector3, shield_broke: bool) -> void:
	if Settings.exibir_dano:
		var esc := player.ultimo_no_escudo
		var vida := player.ultimo_na_vida
		if headshot:
			effects.damage_number(point, esc + vida, true, false)
		else:
			# escudo e vida no mesmo tiro: dois números (azul e branco) lado a lado
			var dois := esc > 0.5 and vida > 0.5
			effects.damage_number(point, esc, false, true, -0.35 if dois else 0.0)
			effects.damage_number(point, vida, false, false, 0.35 if dois else 0.0)
	hud.hit_marker(headshot, not target.alive)
	if not target.alive:
		pass   # medalha, voz e som do abate: KillAnnouncerManager
		if Settings.efeitos_abate:
			hud.efeito_abate()
		Settings.vibrar(60)
	elif shield_broke:
		Sfx.play("shield_break", -2.0)
	elif headshot:
		Sfx.play("headshot", -2.0)
	else:
		Sfx.play("hit", -4.0)

## Drones coletores ativos (no máximo alguns ao mesmo tempo; longe da câmera o corpo só some).
var _drones: Array[DroneAlma] = []
const MAX_DRONES := 4

func _coletar_alma(victim: Actor) -> void:
	if not victim.visible or victim.visual == null:
		return
	# limpa os que já foram embora (sem lambda tipada: drones liberados não convertem para DroneAlma)
	for i in range(_drones.size() - 1, -1, -1):
		if not is_instance_valid(_drones[i]):
			_drones.remove_at(i)
	var perto := victim.global_position.distance_squared_to(rig.camera.global_position) < 22500.0
	if perto and _drones.size() < MAX_DRONES:
		var d := DroneAlma.new()
		add_child(d)
		d.iniciar(victim.visual, victim.global_position, victim.hoodie_color)
		_drones.append(d)
	else:
		# longe: sem drone, o corpo some depois de um tempo
		# (referência fraca: a partida pode ser fechada antes dos 4 s)
		var ref: WeakRef = weakref(victim.visual)
		get_tree().create_timer(4.0).timeout.connect(func() -> void:
			var vis: Node3D = ref.get_ref()
			if vis:
				vis.visible = false)

## Eliminado: passa a acompanhar quem continua vivo.
func assistir() -> void:
	if espectador != null or player.alive:
		return
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	touch.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	espectador = Espectador.new()
	add_child(espectador)
	espectador.comecar(self, algoz)

# ---------------------------------------------------------------- 4x4 (online e offline)
var _placar: PlacarRodadas
## Placar, avisos e sons de cada mudança de rodada ("d" = Rodadas4x4.dados()).
func mostrar_rodada(d: Dictionary) -> void:
	if _placar == null:
		_placar = PlacarRodadas.new()
		hud.add_child(_placar)
		abates.medalha.abaixo = 60.0
		rig.follow_actor(player)
		touch.in_ship = false
		for a in actors:
			if a != player and a.team == player.team:
				_placar.etiquetar(a)
	var meu := player.team
	_placar.mostrar(d.p[meu], d.p[1 - meu], "RODADA %d" % d.r, d.t)
	congelado = d.f == Rodadas4x4.Fase.PREPARO
	match int(d.f):
		Rodadas4x4.Fase.PREPARO:
			_placar.avisar("PREPARE-SE!  Primeiro a %d vence" % d.meta, d.t)
			Sfx.play("contagem")
		Rodadas4x4.Fase.LUTA:
			if not player.alive and espectador == null:
				hud.assistir_rodada()    # voltou já eliminado nesta rodada
				return
			_placar.avisar("LUTE!", 1.2)
			Sfx.play("vai", -2.0)
		Rodadas4x4.Fase.FIM:
			_placar.avisar("EMPATE" if d.v < 0 else ("RODADA VENCIDA!" if d.v == meu else "RODADA PERDIDA"), 3.5)

## O jogador voltou à vida: sai do modo espectador.
func voltar_da_plateia() -> void:
	if espectador:
		espectador.queue_free()
		espectador = null
		rig.espectador = false
		hud.voltar_a_jogar()
		controller.process_mode = Node.PROCESS_MODE_INHERIT
		touch.visible = Settings.is_touch()
		if not Settings.is_touch():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	foco = player
	rig.follow_actor(player)

func _morte_na_rodada(victim: Actor, killer: Actor, source: String, headshot: bool) -> void:
	grade.tirar(victim)
	kill_feed.emit(("%s eliminou %s (%s)" % [killer.display_name, victim.display_name, source]) if killer else "%s foi eliminado (%s)" % [victim.display_name, source], headshot)
	abates.registrar(victim, killer, source, headshot, match_time)
	if espectador:
		espectador.ao_cair(victim, killer)
	if victim == player:
		await get_tree().create_timer(1.6).timeout
		if is_inside_tree() and not player.alive and not finished and espectador == null:
			hud.assistir_rodada()

func _on_actor_died(victim: Actor, killer: Actor, source: String, headshot: bool) -> void:
	if equipes:
		_morte_na_rodada(victim, killer, source, headshot)
		return
	grade.tirar(victim)
	victim.place = alive_count
	_coletar_alma(victim)
	if victim == player:
		algoz = killer
		if killer != null and killer != player:
			causa_morte = "Eliminado por %s (%s)" % [killer.display_name, source]
		elif source == "Tempestade":
			causa_morte = "Eliminado pela tempestade"
		elif source == "Afogamento":
			causa_morte = "Você se afogou"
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
	if not aquecendo:
		abates.registrar(victim, killer, source, headshot, match_time)
	if killer == player and not Settings.medalhas_abate:
		message.emit("Eliminou %s! %d abate(s)" % [victim.display_name, player.kills])
	if espectador != null:
		espectador.ao_cair(victim, killer)
	if finished:
		_ver_vencedor()
		return
	if victim == player:
		_finish(false, victim.place)
		_ver_vencedor()
	elif alive_count <= 1 and player.alive:
		player.place = 1
		_finish(true, 1)

## Com o jogador já eliminado, a partida dos bots continua até sobrar um.
func _ver_vencedor() -> void:
	if player.alive or vencedor != null or alive_count > 1:
		return
	for a in actors:
		if a.alive:
			vencedor = a
			a.place = 1
			a.visual.set_crown(true)
			vencedor_definido.emit(a)
			return

func _finish(victory: bool, place: int) -> void:
	finished = true
	if victory:
		# só aqui, na partida ganha (nunca em rodada); a identificação evita tocar duas vezes
		MusicManager.play_victory_music("local_%d" % get_instance_id())
		player.visual.set_crown(true)
	await get_tree().create_timer(1.2 if victory else 1.0).timeout
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# sem isso um clique fora dos botões do resultado prendia o mouse de novo
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	touch.visible = false
	Diagnostico.mudar_fase("resultado")
	match_ended.emit(victory, place)

# ---------------------------------------------------------------- laço
var prof_brains_us := 0
var grade := GradeEspacial.new(Actor.SIM.celula)
var _espera := PackedFloat32Array()
var _vagas := 0
var _candidatos: Array[Actor] = []

## Orçamento de decisões por passo. Combate sempre entra; os outros esperam a vez, no máximo
## meio segundo.
func pode_decidir(urgente: bool, atraso: float) -> bool:
	_vagas -= 1
	return urgente or _vagas >= 0 or atraso > 0.5

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	if aquecendo:
		_tick_sala(delta)
		return
	# quem não foi atendido no passo anterior tem a vez (a prioridade cresce com a espera)
	_vagas = Actor.SIM.decisoes_por_passo
	for i in brains.size():
		var a := brains[i].actor
		_espera[i] += delta
		if a.alive and not a.humano_remoto() and a.vai_simular():
			brains[i].update(_espera[i])
			_espera[i] = 0.0
			if a.state == Actor.State.GROUND:
				grade.mover(a)
	if player != null and player.alive and player.state == Actor.State.GROUND:
		grade.mover(player)
	prof_brains_us = Time.get_ticks_usec() - t0
	zone.tick_damage(delta, actors)

## Sol e sombra: na sala de espera (Médio ou menos) a sombra fica desligada. A 260 m de
## altura ela quase não aparece e custava ~80 mil triângulos a mais no celular fraco.
var _sol: DirectionalLight3D
var _sombra_base := false
var _far_base := 0.0
var _sala_leve := false

func _process(delta: float) -> void:
	if sala == null:          # o relógio da partida (e o do dia) só anda depois da sala de espera
		match_time += delta
	_sons_perto(delta)
	var sem := sala != null and Settings.quality <= 1
	if _sol and sem != _sala_leve:
		_sala_leve = sem
		_sol.shadow_enabled = _sombra_base and not sem
		# e o horizonte da sala mais perto (menos mapa desenhado lá de cima)
		if sem:
			_far_base = rig.camera.far
			rig.camera.far = 750.0
		elif _far_base > 0.0:
			rig.camera.far = _far_base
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
	var near_txt := ""
	if near != null:
		near_txt = "Trocar: " + (near.weapon.display_name if near.kind == LootPickup.Kind.WEAPON else near.label())
	touch.context_swap = near_txt
	if player.state == Actor.State.GROUND and bau_perto(player.global_position) != null:
		touch.context_swap = "Abrir baú"
	if player.veiculo:
		touch.context_swap = "SAIR" if player.veiculo.agua.apagado else "Sair do buggy"
	elif player.veiculo_perto():
		touch.context_swap = "Dirigir"
	hud.swap_hint = touch.context_swap
	if ponto_fraco.ativo() and ponto_fraco.global_position.distance_squared_to(player.global_position) > 64.0:
		ponto_fraco.esconder()

## O líder de abates usa a coroa (visível a todos).
func _update_crown() -> void:
	if equipes:
		return                   # no 4x4 o placar já diz quem está ganhando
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
