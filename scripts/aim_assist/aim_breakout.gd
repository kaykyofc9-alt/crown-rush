class_name AimBreakout
extends RefCounted
## "Puxar capa": mede o quanto o JOGADOR arrastou para cima (antes de qualquer assistência e
## sem contar o recuo) e solta a atração vertical aos poucos. Nada aqui leva à cabeça: só
## deixa de segurar.

var intencao := 0.0        ## graus para cima na janela curta
var arrasto := 0.0         ## graus para cima desde que começou a puxar (arrasto lento também vale)
var fator := 0.0           ## 0 = segurando no peito, 1 = livre
var fuga := 0.0            ## 0..1: o jogador está levando a mira para longe, de lado
var _lado := 0.0
var _parado := 0.0
var _livre_t := 0.0

func zerar() -> void:
	intencao = 0.0
	arrasto = 0.0
	fator = 0.0
	fuga = 0.0
	_lado = 0.0
	_livre_t = 0.0

## subiu/lado: graus pedidos pelo jogador neste quadro. escala: tamanho do tronco visto daqui
## (1 na distância base). erro_lado: para que lado está o alvo.
func atualizar(dt: float, subiu: float, lado: float, erro_lado: float, inicio: float, fim: float, escala: float, cfg: AimAssistConfig) -> void:
	# janela que esquece aos poucos: mesma conta a 30 ou 120 FPS e com qualquer taxa de toque
	var esquece := exp(-dt / cfg.janela)
	var media := (1.0 - esquece) * cfg.janela / dt if dt > 0.0 else 1.0
	intencao = maxf(intencao * esquece + subiu * media, 0.0)
	if subiu > 0.0:
		arrasto += subiu
		_parado = 0.0
	else:
		_parado += dt
		if subiu < 0.0:
			arrasto = maxf(arrasto + subiu * 2.0, 0.0)
		elif _parado > 0.2:
			arrasto = 0.0
	var ini := inicio * escala
	var ate := fim * escala
	var quer := maxf(smoothstep(ini, ate, intencao), smoothstep(ini * cfg.sustentado, ate * cfg.sustentado, arrasto))
	if quer >= fator:
		fator = quer
		if quer > 0.3:
			_livre_t = cfg.livre_minimo
	else:
		_livre_t -= dt
		if _livre_t <= 0.0:
			fator = move_toward(fator, quer, dt / 0.25)
	# movimento lateral contra a direção do alvo: solta de vez
	_lado = _lado * esquece + (lado * media if lado * erro_lado < 0.0 else 0.0)
	fuga = smoothstep(0.8, 2.4, absf(_lado))
