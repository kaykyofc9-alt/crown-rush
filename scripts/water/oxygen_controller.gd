class_name OxygenController
extends RefCounted
## Fôlego de uma pessoa. Só a boca debaixo d'água gasta; nada (kit, escudo, carro, trocar de
## equipamento) devolve fôlego: só respirar.

signal oxygen_changed(valor: float, maximo: float)
signal drowning_started

var cfg: WaterConfig
var valor := 100.0
var submerso := false
var afogando := false
var dano_total := 0.0
var _dano_t := 0.0

func _init(p_cfg: WaterConfig) -> void:
	cfg = p_cfg
	valor = cfg.folego_max

func fracao() -> float:
	return valor / cfg.folego_max

func cheio() -> bool:
	return valor >= cfg.folego_max

func reiniciar() -> void:
	valor = cfg.folego_max
	submerso = false
	afogando = false
	_dano_t = 0.0

## Avança o tempo e devolve o dano de afogamento deste passo (0 = nenhum).
func atualizar(delta: float, boca_na_agua: bool) -> float:
	submerso = boca_na_agua
	var antes := valor
	if boca_na_agua:
		valor = maxf(valor - cfg.folego_max / cfg.folego_segundos * delta, 0.0)
	else:
		valor = minf(valor + cfg.recupera_por_segundo * delta, cfg.folego_max)
	if valor != antes:
		oxygen_changed.emit(valor, cfg.folego_max)
	if boca_na_agua and valor <= 0.0:
		if not afogando:
			afogando = true
			_dano_t = 0.0
			drowning_started.emit()
		_dano_t += delta
		if _dano_t >= cfg.intervalo_dano:
			_dano_t -= cfg.intervalo_dano
			dano_total += cfg.dano_afogamento
			return cfg.dano_afogamento
	else:
		afogando = false
	return 0.0
