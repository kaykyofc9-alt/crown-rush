class_name WaterConfig
extends Resource
## Regras da água para pessoas e veículos (iguais para jogador, bots e, no futuro, servidor).
## Valores em res://resources/water/water_config.tres.

@export_group("Nado (m/s)")
@export var nado_normal := 4.0
@export var nado_rapido := 5.5
@export var nado_submerso := 3.5
@export var subir := 3.0
@export var descer := 2.5
@export var aceleracao := 14.0

@export_group("Profundidades (m, corpo de 1,74)")
## Água acima do pé até aqui: rasa (respinga). Depois: água na cintura.
@export var ate_joelho := 0.5
## Com mais água que isto a pessoa nada sozinha; volta a andar abaixo de "volta_a_andar".
@export var comeca_nadar := 1.28
@export var volta_a_andar := 1.12
## Flutuando, quanto do corpo fica dentro d'água.
@export var flutua := 1.44
## Altura da boca (respira por ela).
@export var boca := 1.52
## Depois de sair, a arma volta depois deste tempo (evita piscar na beira).
@export var espera_sair := 0.35

@export_group("Fôlego")
@export var folego_max := 100.0
## Segundos debaixo d'água até acabar.
@export var folego_segundos := 15.0
@export var recupera_por_segundo := 25.0
@export_range(0.0, 1.0) var aviso := 0.3
@export_range(0.0, 1.0) var critico := 0.15
@export var dano_afogamento := 10.0
@export var intervalo_dano := 1.0

@export_group("Veículos (m de água acima do chão das rodas)")
@export var veiculo_raso := 0.12
@export var veiculo_medio := 0.55
@export var veiculo_fundo := 1.05
## Segundos em água funda até o motor morrer de vez.
@export var veiculo_apaga := 0.6
@export var veiculo_afunda := 0.75
