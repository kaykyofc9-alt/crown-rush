class_name PerfilCameraVeiculo
extends Resource
## Câmera de perseguição de um tipo de veículo (moto, esportivo, SUV, caminhonete, caminhão...).
## Distância e FOV seguem a velocidade normalizada (|v| / velocidade máxima; acima de 1 =
## turbo) por faixas interpoladas. Presets em res://resources/camera/*.tres.

@export var nome := "suv"
## Altura do ponto que a câmera olha, acima da origem do veículo (m).
@export var altura_pivo := 1.7
## Deslocamento lateral fixo (m, + = direita).
@export var lateral := 0.0
@export var distancia_min := 3.3
@export var distancia_max := 6.0
## Faixas: velocidade normalizada -> distância (m) e FOV (graus).
@export var faixas_vel := PackedFloat32Array([0.0, 0.25, 0.5, 0.8, 1.05])
@export var faixas_dist := PackedFloat32Array([3.6, 3.84, 4.2, 4.62, 4.8])
@export var faixas_fov := PackedFloat32Array([72.0, 75.0, 78.0, 82.0, 85.0])
## Inclinação ao recentralizar (rad, negativo = olha de cima).
@export var pitch := -0.2
## Rapidez de seguir a traseira do veículo depois de recentralizar.
@export var seguir_giro := 3.5
## Segundos sem mexer a câmera para ela voltar para trás do veículo.
@export var recentrar_s := 1.75
## Rapidez da volta (recentralização).
@export var recentrar_vel := 2.2
## Quanto a câmera olha para dentro da curva em velocidade alta (rad no esterço máximo).
@export var antecipar_curva := 0.16
## Deslocamento lateral em curva (m): a câmera abre para fora e mostra a saída da curva.
@export var lateral_curva := 0.35
## Amortecimento da altura (buracos e lombadas): menor = mais macio.
@export var suavizar_altura := 5.0

func _faixa(sn: float, valores: PackedFloat32Array) -> float:
	var n := mini(faixas_vel.size(), valores.size())
	if n == 0:
		return 0.0
	if sn <= faixas_vel[0]:
		return valores[0]
	for i in range(1, n):
		if sn <= faixas_vel[i]:
			var u := (sn - faixas_vel[i - 1]) / maxf(faixas_vel[i] - faixas_vel[i - 1], 0.001)
			return lerpf(valores[i - 1], valores[i], u)
	return valores[n - 1]

func distancia(sn: float) -> float:
	return clampf(_faixa(sn, faixas_dist), distancia_min, distancia_max)

func fov(sn: float) -> float:
	return _faixa(sn, faixas_fov)
