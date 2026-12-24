class_name CenarioRede
extends RefCounted
## Ligação entre o cenário que quebra (vidros, árvores, carros, peças) e a partida online.
## No jogo solo nada disto está ligado e o custo é uma comparação.

## Servidor: recebe cada mudança, como lista curta. Primeiro item = o quê:
##   "v" vidraça [ladrilho, painel, ponto, direção]   "a" árvore/pedra [célula, índice]
##   "c" carro parado [número]                        "p" peça da grade [coordenada]
##   "k" peça construída [coord., forma, material, transform, apoiada, quem]
##   "g" granada [quem, origem, velocidade]
static var avisar := Callable()
## Cliente: golpes daqui só fazem efeito visual; quem destrói é o servidor.
static var so_ver := false
## Servidor dedicado: ninguém olha, então malhas e efeitos nem são criados.
static var sem_visual := false

static func contar(m: Array) -> void:
	if avisar.is_valid():
		avisar.call(m)

static func limpar() -> void:
	avisar = Callable()
	so_ver = false
