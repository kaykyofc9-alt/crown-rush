class_name Rodadas4x4
extends RefCounted
## As regras do 4x4, iguais no servidor (Partida4x4) e sem internet (Partida4x4Local): dois
## times de quatro. Vence a rodada quem eliminar o outro time; vence a partida quem chegar
## primeiro a "meta" rodadas. Todos recebem as mesmas armas em cada rodada; a tempestade
## fecha no centro e não deixa enrolar.

signal mudou                     # rodada nova, "lute" ou fim da rodada
signal acabou(time: int)

enum Fase { PREPARO, LUTA, FIM }

const DISTANCIA := 46.0          # m do centro até cada time
const TEMPO_FIM := 4.0
const PRORROGACAO := 20.0        # s com a tempestade já fechada
const RAIO_INICIAL := 85.0
const RAIO_FINAL := 5.0

var m: MatchController
var rng: RandomNumberGenerator
var meta := 4
var preparo := 5.0
var duracao := 110.0
var rodada := 0
var placar := [0, 0]
var fase: Fase = Fase.PREPARO
var fase_t := 0.0
var venceu := -1                 # time que levou a última rodada (-1 = empate)
var pos: Array = []              # onde cada um nasce nesta rodada

func _init(partida: MatchController, sorteio: RandomNumberGenerator) -> void:
	m = partida
	rng = sorteio

## Quem entra vai alternando: os times ficam equilibrados.
func dividir_times() -> void:
	m.equipes = true
	for i in m.actors.size():
		m.actors[i].team = i % 2

func nova_rodada() -> void:
	rodada += 1
	fase = Fase.PREPARO
	fase_t = preparo
	var c := _escolher_arena()
	var w1 := m.weapons[rng.randi() % m.weapons.size()]
	var w2 := m.weapons[rng.randi() % m.weapons.size()]
	pos.clear()
	for i in m.actors.size():
		var a := m.actors[i]
		# os lados trocam a cada rodada
		var lado: Dictionary = c.lados[(a.team + rodada) % 2]
		var p: Vector3 = lado.pontos[i / 2 % lado.pontos.size()]
		pos.append(p)
		a.renascer(p, m.melee)
		a.yaw = lado.yaw
		a.inventory.slots[0] = WeaponInstance.new(w1)
		if w2 != w1:
			a.inventory.slots[1] = WeaponInstance.new(w2)
		for w: WeaponData in [w1, w2]:
			a.inventory.ammo[w.ammo_type] = maxi(a.inventory.ammo[w.ammo_type], w.magazine * 5)
		a.inventory.medkits = 1
		a.inventory.shield_potions = 2
		a.inventory.current = 0
		a._on_weapon_changed()
		if a.humano_remoto():
			a.set_physics_process(false)     # anda pelos comandos que chegam da rede
	for i in m.brains.size():
		var a := m.brains[i].actor
		if not a.humano_remoto():
			var b := BotBrain.new()
			b.setup(a, m, rng.randi())
			b.mode = BotBrain.Mode.ROAM
			m.brains[i] = b
	m.alive_count = m.actors.size()
	m.zone.center = c.centro
	m.zone.radius = RAIO_INICIAL
	_fechar_zona(RAIO_INICIAL, preparo + 15.0)
	mudou.emit()

## A tempestade: parada até a hora, depois fecha até quase sumir.
func _fechar_zona(ate: float, tempo: float) -> void:
	m.zone._from_center = m.zone.center
	m.zone._from_radius = m.zone.radius
	m.zone.next_center = m.zone.center
	m.zone.next_radius = ate
	m.zone.phase_index = m.zone_cfg.phases.size() - 1     # dano da última fase: ficar fora não compensa
	m.zone.phase = ZoneController.Phase.SHRINK
	m.zone.time_left = tempo
	m.zone._phase_total = tempo

## Um lugar povoado do mapa com chão livre dos dois lados: {centro, lados: [{pontos, yaw}, ...]}.
func _escolher_arena() -> Dictionary:
	var esp := m.get_world_3d().direct_space_state
	var lugares: Array = m.island.village_info
	var centro := Vector2.ZERO
	for t in 80:
		var v: Dictionary = lugares[rng.randi() % lugares.size()]
		centro = Vector2(v.pos.x, v.pos.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * minf(v.radius * 0.5, 80.0)
		var ang := rng.randf() * TAU
		var lados := []
		for s: float in [1.0, -1.0]:
			var d := Vector2.from_angle(ang) * s
			var pontos := []
			for k in 12:
				var q := centro + d * (DISTANCIA + float(k / 6) * 3.0) + d.orthogonal() * (float(k % 6) - 2.5) * 3.0
				var h: float = m.island.height_at(q.x, q.y)
				if not m.island.is_land(q.x, q.y):
					continue
				var hit := esp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 40.0, q.y), Vector3(q.x, h - 1.0, q.y), Actor.LAYER_WORLD))
				if hit and hit.position.y < h + 0.6 and hit.normal.y > 0.85:
					pontos.append(hit.position + Vector3.UP * 0.1)
			lados.append({"pontos": pontos, "yaw": atan2(d.x, d.y)})
		if lados[0].pontos.size() >= 4 and lados[1].pontos.size() >= 4 and absf(lados[0].pontos[0].y - lados[1].pontos[0].y) < 6.0:
			return {"centro": centro, "lados": lados}
	# nunca aconteceu nos testes; ainda assim a partida continua
	var p := m.island.random_land_point(rng, 300.0)
	return {"centro": Vector2(p.x, p.z), "lados": [{"pontos": [p], "yaw": 0.0}, {"pontos": [p + Vector3(6, 0.5, 0)], "yaw": PI}]}

func dados() -> Dictionary:
	return {"r": rodada, "p": placar, "f": fase, "t": fase_t, "v": venceu, "pos": pos if fase == Fase.PREPARO else [], "meta": meta}

## Antes de a partida andar: ninguém se mexe no preparo e só há dano na luta.
func antes(aquecendo: bool) -> void:
	m.congelado = not aquecendo and fase == Fase.PREPARO
	m.tregua = fase != Fase.LUTA

## Depois de os bots decidirem e antes de os personagens andarem.
func passo(delta: float) -> void:
	if m.congelado:
		for a in m.actors:
			if not a.humano_remoto():
				a.travar_comandos()
	fase_t -= delta
	match fase:
		Fase.PREPARO:
			if fase_t <= 0.0:
				fase = Fase.LUTA
				fase_t = duracao
				_fechar_zona(RAIO_FINAL, duracao)
				mudou.emit()
		Fase.LUTA:
			var vivos := [0, 0]
			for a in m.actors:
				if a.alive:
					vivos[a.team] += 1
			if vivos[0] == 0 or vivos[1] == 0:
				_fim_rodada(-1 if vivos[0] == vivos[1] else (0 if vivos[0] > 0 else 1))
			elif fase_t < -PRORROGACAO:
				# ninguém resolveu: mais gente viva; empatou, mais vida somada
				var soma := [vivos[0] * 1000.0, vivos[1] * 1000.0]
				for a in m.actors:
					if a.alive:
						soma[a.team] += a.health + a.shield
				_fim_rodada(-1 if is_equal_approx(soma[0], soma[1]) else (0 if soma[0] > soma[1] else 1))
		Fase.FIM:
			if fase_t <= 0.0:
				if maxi(placar[0], placar[1]) >= meta:
					acabou.emit(0 if placar[0] > placar[1] else 1)
				else:
					nova_rodada()

func _fim_rodada(quem: int) -> void:
	fase = Fase.FIM
	fase_t = TEMPO_FIM
	if quem >= 0:
		placar[quem] += 1
	m.zone.phase = ZoneController.Phase.IDLE
	m.zone.phase_index = -1
	venceu = quem
	mudou.emit()
