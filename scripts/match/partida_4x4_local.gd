class_name Partida4x4Local
extends MatchController
## 4x4 sem internet: o jogador e três bots contra quatro bots, com as mesmas regras do
## servidor (Rodadas4x4).

const ESPERA := 6.0              # s de sala: o tempo de o mapa terminar de carregar
const ESPERA_MAX := 10.0         # s a mais, no máximo, se as construções ainda não chegaram

var regras: Rodadas4x4
var _acabou := false

func _init() -> void:
	so_yamato = true

func _total() -> int:
	return 8

func _spawn_actors(seed_value: int) -> void:
	super(seed_value)
	regras = Rodadas4x4.new(self, _rng)
	regras.dividir_times()
	regras.mudou.connect(_mudou)
	regras.acabou.connect(_fim_partida)

func _comecar() -> void:
	rules.waiting_time = ESPERA
	_abrir_sala()

func _tick_sala(delta: float) -> void:
	if espera_restante - delta <= 0.0 and espera_restante > -ESPERA_MAX and (island as YamatoMap)._content.construcoes.pending():
		espera_restante -= delta     # os times só nascem com as casas no lugar
		return
	super(delta)

func _start_ship() -> void:
	MusicManager.transition_to_match()
	regras.nova_rodada()

func _mudou() -> void:
	if regras.fase == Rodadas4x4.Fase.PREPARO:
		voltar_da_plateia()
		rig.yaw = player.yaw
	mostrar_rodada(regras.dados())

func _physics_process(delta: float) -> void:
	regras.antes(aquecendo)
	super(delta)
	if not aquecendo and not _acabou:
		regras.passo(delta)

func _on_actor_died(victim: Actor, killer: Actor, source: String, headshot: bool) -> void:
	alive_count -= 1
	super(victim, killer, source, headshot)

## As armas são iguais para todos: nada cai no chão entre as rodadas.
func drop_inventory(_a: Actor) -> void:
	pass

func _fim_partida(quem: int) -> void:
	_acabou = true
	for a in actors:
		a.place = 1 if a.team == quem else 2
	var venci := player.team == quem
	if not player.alive:
		if venci:
			player.renascer(player.global_position, melee)
		voltar_da_plateia()
	_finish(venci, player.place)
