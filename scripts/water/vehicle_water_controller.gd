class_name VehicleWaterController
extends RefCounted
## Um veículo e a água. Rasa: respinga e freia. Funda: o motor morre para sempre nesta
## partida e o carro afunda devagar, com o motorista podendo sair a qualquer momento.

signal vehicle_flooded
signal vehicle_submerged

enum Estado { VEHICLE_DRY, WADING, FLOODING, SINKING, SUBMERGED, DISABLED }
## Pontos medidos (espaço do veículo): quatro rodas, frente, traseira, motor e cabine.
const RODAS := [Vector3(-0.8, 0, -1.2), Vector3(0.8, 0, -1.2), Vector3(-0.8, 0, 1.2), Vector3(0.8, 0, 1.2)]
const FRENTE := Vector3(0, 0.6, -1.9)
const TRASEIRA := Vector3(0, 0.6, 1.9)
const MOTOR := Vector3(0, 0.75, 1.1)
const CABINE := Vector3(0, 1.35, 0.2)

var v: Veiculo
var cfg: WaterConfig
var estado := Estado.VEHICLE_DRY
var apagado := false              # inutilizado até o fim da partida
var superficie := -INF
var fundo := 0.0                  # água acima do chão das rodas (média dos pontos)
var corpo: WaterBody
var _calado := 0.0
var _fundo_t := 0.0
var _submerso := false

func _init(p_v: Veiculo, p_cfg: WaterConfig) -> void:
	v = p_v
	cfg = p_cfg

func molhado() -> bool:
	return corpo != null

## Ponto do veículo debaixo d'água?
func submerso(local: Vector3) -> bool:
	return corpo != null and (v.global_transform * local).y < superficie

## Mede a água e atualiza o estado. true = quem move o carro agora é mover().
func atualizar(dt: float) -> bool:
	var m := WaterManager.atual
	if m == null or v.global_position.y > m.nivel_max + 0.2:
		_seco()
		return false
	var p := v.global_position
	var y := m.superficie(p.x, p.z)
	if y == -INF:
		_seco()
		return false
	superficie = y
	fundo = 0.0
	for r: Vector3 in RODAS:
		fundo += maxf(y - (v.global_transform * r).y, 0.0) * 0.25
	if fundo < 0.02:
		_seco()
		return false
	if corpo == null:
		corpo = m.corpo_em(p.x, p.z)
	# motor debaixo d'água por um instante, ou queda direto em água funda: acabou
	if not apagado:
		_fundo_t = _fundo_t + dt if fundo > cfg.veiculo_fundo and (submerso(MOTOR) or submerso(FRENTE)) else 0.0
		if _fundo_t > cfg.veiculo_apaga or fundo > cfg.veiculo_fundo + 0.6:
			_apagar()
	if apagado:
		var sub := submerso(CABINE)
		if sub and not _submerso:
			vehicle_submerged.emit()
		_submerso = sub
		if fundo < cfg.veiculo_medio:
			estado = Estado.DISABLED
			return false
		estado = Estado.SUBMERGED if sub else Estado.SINKING
		return true
	if fundo < cfg.veiculo_raso:
		estado = Estado.VEHICLE_DRY
	elif fundo < cfg.veiculo_medio:
		estado = Estado.WADING
	else:
		estado = Estado.FLOODING
	return false

func _seco() -> void:
	corpo = null
	_fundo_t = 0.0
	fundo = 0.0
	superficie = -INF
	estado = Estado.DISABLED if apagado else Estado.VEHICLE_DRY

func _apagar() -> void:
	apagado = true
	_calado = clampf(fundo, 0.7, 1.4)
	vehicle_flooded.emit()

## Freio da água com o motor ainda vivo (multiplica a velocidade em cada passo).
func resistencia(dt: float) -> float:
	if corpo == null or fundo < cfg.veiculo_raso:
		return 1.0
	var k := lerpf(0.25, 2.4, smoothstep(cfg.veiculo_raso, cfg.veiculo_fundo, fundo)) * (1.0 + corpo.perfil.resistencia_rasa)
	return exp(-k * dt)

## Força do motor que ainda chega às rodas.
func forca_motor() -> float:
	if apagado:
		return 0.0
	return 1.0 - 0.75 * smoothstep(cfg.veiculo_medio * 0.6, cfg.veiculo_fundo, fundo)

## Carro apagado na água: boia um instante, inclina e desce até o fundo.
func mover(dt: float, chao_y: float) -> void:
	_calado = minf(_calado + cfg.veiculo_afunda * dt, 60.0)
	var alvo := maxf(superficie - _calado, chao_y)
	var vy := clampf((alvo - v.global_position.y) * 3.0, -1.6, 1.0)
	var vh := Vector3(v.velocity.x, 0, v.velocity.z) * exp(-1.1 * dt)
	v.velocity = Vector3(vh.x, lerpf(v.velocity.y, vy, 1.0 - exp(-5.0 * dt)), vh.z)
	v.velocidade = -vh.dot(v.global_basis.z)

## No fundo e parado: não precisa mais simular a cada passo.
func assentado(chao_y: float) -> bool:
	return apagado and chao_y > -INF and v.global_position.y < chao_y + 0.06 and v.velocity.length_squared() < 0.02
