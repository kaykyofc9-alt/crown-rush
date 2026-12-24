class_name WaterActionPolicy
extends RefCounted
## Regra única do que se pode fazer dentro d'água. Jogador, bots, armas, inventário, granadas,
## escudos (e o servidor, quando houver) perguntam aqui; esconder botão no HUD é só aparência.
## Na água, mesmo rasa, só valem o DRONE DE EMERGÊNCIA e o KIT MÉDICO.

enum Acao { ATIRAR, MIRAR, CORPO_A_CORPO, GRANADA, ESCUDO, ENERGETICO, BANDAGEM, KIT, DRONE, CONSTRUIR, RECARREGAR }

static func pode(a: Actor, acao: Acao) -> bool:
	if not a.alive:
		return false
	if a.agua == null or not a.agua.molhado():
		return true
	match acao:
		Acao.KIT:
			return a.drone == null or not a.drone.ativo()
		Acao.DRONE:
			return a.veiculo == null     # o drone interrompe o kit: nunca os dois juntos
	return false
