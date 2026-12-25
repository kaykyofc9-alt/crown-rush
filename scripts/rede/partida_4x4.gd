class_name Partida4x4
extends PartidaServidor
## O 4x4 no servidor: as regras são as de Rodadas4x4; aqui, só o que vai pela rede.

var regras: Rodadas4x4
var _acabou := false

func _spawn_actors(seed_value: int) -> void:
	super(seed_value)
	regras = Rodadas4x4.new(self, _rng)
	regras.meta = cfg.rodadas_para_vencer
	regras.preparo = cfg.preparo
	regras.duracao = cfg.duracao_rodada
	regras.dividir_times()
	regras.mudou.connect(_mudou)
	regras.acabou.connect(_fim_partida)

func _start_ship() -> void:
	regras.nova_rodada()

func _mudou() -> void:
	if regras.fase == Rodadas4x4.Fase.PREPARO:
		for p in pessoas:
			p.inv = true
			p.assiste = null
		_para_todos(_pacote_nave())    # fecha a sala de quem ainda está nela
	_para_todos(_pacote_rodada())
	if regras.fase != Rodadas4x4.Fase.FIM:
		_para_todos(_pacote_zona())

func _pacote_rodada() -> PackedByteArray:
	return Protocolo.dic(Protocolo.Msg.RODADA, regras.dados())

func _physics_process(delta: float) -> void:
	regras.antes(aquecendo)
	super(delta)
	if not aquecendo and not _acabou:
		regras.passo(delta)

func _fim_partida(quem: int) -> void:
	_acabou = true
	finished = true
	_fim_t = 0.0
	for a in actors:
		a.place = 1 if a.team == quem else 2
	_pacote_fim = Protocolo.dic(Protocolo.Msg.FIM, {"time": quem, "p": regras.placar})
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
	if regras.rodada > 0:
		rede.enviar(p.peer, _pacote_rodada())
