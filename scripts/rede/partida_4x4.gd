class_name Partida4x4
extends PartidaServidor
## 4x4 por rodadas no servidor: dois times de quatro, bots completam. Vence a rodada quem
## eliminar o outro time; vence a partida quem chegar primeiro a cfg.rodadas_para_vencer.
## Todos recebem as mesmas armas em cada rodada; a tempestade fecha no centro e não deixa enrolar.

enum Fase { PREPARO, LUTA, FIM }

const DISTANCIA := 46.0          # m do centro até cada time
const TEMPO_FIM := 4.0
const PRORROGACAO := 20.0        # s com a tempestade já fechada
const RAIO_INICIAL := 85.0
const RAIO_FINAL := 5.0

var rodada := 0
var placar := [0, 0]
var fase: Fase = Fase.PREPARO
var _fase_t := 0.0
var _venceu := -1                # time que levou a última rodada (-1 = empate)
var _acabou := false
var _pos: Array = []             # onde cada um nasce nesta rodada

func _spawn_actors(seed_value: int) -> void:
	super(seed_value)
	equipes = true
	for i in actors.size():
		actors[i].team = i % 2    # quem entra vai alternando: os times ficam equilibrados

func _start_ship() -> void:
	_nova_rodada()

func _nova_rodada() -> void:
	rodada += 1
	fase = Fase.PREPARO
	_fase_t = cfg.preparo
	var c := _escolher_arena()
	var w1 := weapons[_rng.randi() % weapons.size()]
	var w2 := weapons[_rng.randi() % weapons.size()]
	_pos.clear()
	for i in actors.size():
		var a := actors[i]
		# os lados trocam a cada rodada
		var lado: Dictionary = c.lados[(a.team + rodada) % 2]
		var p: Vector3 = lado.pontos[i / 2 % lado.pontos.size()]
		_pos.append(p)
		a.renascer(p, melee)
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
		if a.humano:
			a.set_physics_process(false)
		else:
			var b := BotBrain.new()
			b.setup(a, self, _rng.randi())
			b.mode = BotBrain.Mode.ROAM
			brains[i] = b
		var ps := _pessoa_de(a)
		if ps:
			ps.inv = true
			ps.assiste = null
	alive_count = actors.size()
	zone.center = c.centro
	zone.radius = RAIO_INICIAL
	_fechar_zona(RAIO_INICIAL, cfg.preparo + 15.0)
	_para_todos(_pacote_nave())        # fecha a sala de quem ainda está nela
	_para_todos(_pacote_rodada())
	_para_todos(_pacote_zona())

## A tempestade: parada até a hora, depois fecha até quase sumir.
func _fechar_zona(ate: float, tempo: float) -> void:
	zone._from_center = zone.center
	zone._from_radius = zone.radius
	zone.next_center = zone.center
	zone.next_radius = ate
	zone.phase_index = zone_cfg.phases.size() - 1     # dano da última fase: ficar fora não compensa
	zone.phase = ZoneController.Phase.SHRINK
	zone.time_left = tempo
	zone._phase_total = tempo

## Um lugar povoado do mapa com chão livre dos dois lados: {centro, lados: [{pontos, yaw}, ...]}.
func _escolher_arena() -> Dictionary:
	var esp := get_world_3d().direct_space_state
	var lugares: Array = island.village_info
	var centro := Vector2.ZERO
	for t in 80:
		var v: Dictionary = lugares[_rng.randi() % lugares.size()]
		centro = Vector2(v.pos.x, v.pos.z) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * minf(v.radius * 0.5, 80.0)
		var ang := _rng.randf() * TAU
		var lados := []
		for s: float in [1.0, -1.0]:
			var d := Vector2.from_angle(ang) * s
			var pontos := []
			for k in 12:
				var q := centro + d * (DISTANCIA + float(k / 6) * 3.0) + d.orthogonal() * (float(k % 6) - 2.5) * 3.0
				var h: float = island.height_at(q.x, q.y)
				if not island.is_land(q.x, q.y):
					continue
				var hit := esp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 40.0, q.y), Vector3(q.x, h - 1.0, q.y), Actor.LAYER_WORLD))
				if hit and hit.position.y < h + 0.6 and hit.normal.y > 0.85:
					pontos.append(hit.position + Vector3.UP * 0.1)
			lados.append({"pontos": pontos, "yaw": atan2(d.x, d.y)})
		if lados[0].pontos.size() >= 4 and lados[1].pontos.size() >= 4 and absf(lados[0].pontos[0].y - lados[1].pontos[0].y) < 6.0:
			return {"centro": centro, "lados": lados}
	# nunca aconteceu nos testes; ainda assim a partida continua
	var p := island.random_land_point(_rng, 300.0)
	return {"centro": Vector2(p.x, p.z), "lados": [{"pontos": [p], "yaw": 0.0}, {"pontos": [p + Vector3(6, 0.5, 0)], "yaw": PI}]}

func _pacote_rodada() -> PackedByteArray:
	return Protocolo.dic(Protocolo.Msg.RODADA, {"r": rodada, "p": placar, "f": fase, "t": _fase_t, "v": _venceu, "pos": _pos if fase == Fase.PREPARO else [],
		"meta": cfg.rodadas_para_vencer})

func _physics_process(delta: float) -> void:
	congelado = not aquecendo and fase == Fase.PREPARO
	tregua = fase != Fase.LUTA
	super(delta)
	if aquecendo or _acabou:
		return
	if congelado:
		for a in actors:
			if not a.humano:
				a.input.clear_pulses()
				a.input.move = Vector2.ZERO
				a.input.fire = false
	_fase_t -= delta
	match fase:
		Fase.PREPARO:
			if _fase_t <= 0.0:
				fase = Fase.LUTA
				_fase_t = cfg.duracao_rodada
				_fechar_zona(RAIO_FINAL, cfg.duracao_rodada)
				_para_todos(_pacote_rodada())
				_para_todos(_pacote_zona())
		Fase.LUTA:
			var vivos := [0, 0]
			for a in actors:
				if a.alive:
					vivos[a.team] += 1
			if vivos[0] == 0 or vivos[1] == 0:
				_fim_rodada(-1 if vivos[0] == vivos[1] else (0 if vivos[0] > 0 else 1))
			elif _fase_t < -PRORROGACAO:
				# ninguém resolveu: mais gente viva; empatou, mais vida somada
				var soma := [vivos[0] * 1000.0, vivos[1] * 1000.0]
				for a in actors:
					if a.alive:
						soma[a.team] += a.health + a.shield
				_fim_rodada(-1 if is_equal_approx(soma[0], soma[1]) else (0 if soma[0] > soma[1] else 1))
		Fase.FIM:
			if _fase_t <= 0.0:
				if maxi(placar[0], placar[1]) >= cfg.rodadas_para_vencer:
					_fim_partida(0 if placar[0] > placar[1] else 1)
				else:
					_nova_rodada()

func _fim_rodada(quem: int) -> void:
	fase = Fase.FIM
	_fase_t = TEMPO_FIM
	if quem >= 0:
		placar[quem] += 1
	zone.phase = ZoneController.Phase.IDLE
	zone.phase_index = -1
	_venceu = quem
	_para_todos(_pacote_rodada())

func _fim_partida(quem: int) -> void:
	_acabou = true
	finished = true
	_fim_t = 0.0
	for a in actors:
		a.place = 1 if a.team == quem else 2
	_pacote_fim = Protocolo.dic(Protocolo.Msg.FIM, {"time": quem, "p": placar})
	_para_todos(_pacote_fim)

func _on_actor_died(victim: Actor, killer: Actor, source: String, headshot: bool) -> void:
	grade.tirar(victim)
	alive_count -= 1
	victim.place = alive_count + 1
	_para_todos(_pacote_morte(victim, killer, source, headshot))

## As armas são iguais para todos: nada cai no chão entre as rodadas.
func drop_inventory(_a: Actor) -> void:
	pass

func _enviar_estado(p: Pessoa) -> void:
	super(p)
	if rodada > 0:
		rede.enviar(p.peer, _pacote_rodada())
