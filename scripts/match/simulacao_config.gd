class_name SimulacaoConfig
extends Resource
## Com que frequência cada bot é simulado, conforme a distância até a câmera e o perigo.
## Vale para 50 e 100 participantes. Ninguém é congelado: quem pula passos anda o mesmo
## tanto (o tempo pulado entra no passo seguinte).

@export_group("Níveis (distância da câmera, em metros)")
@export var perto := 12.0            ## até aqui: todos os passos (60 por segundo)
@export var ameaca := 150.0          ## até aqui: 1 a cada 2 passos, com o corpo extrapolado
@export var medio := 300.0           ## até aqui: 1 a cada 4; daí em diante, "passo_longe"
@export var passo_medio := 4
@export var passo_longe := 6
## Pulando, caindo ou nadando, nunca passa deste intervalo.
@export var passo_combate := 2
## Com inimigo à vista ou levando dano (mesmo do outro lado do mapa), nunca passa deste.
@export var passo_combate_longe := 4
@export var atraso_tiro := 0.07
## Folga para mudar de nível (evita ficar trocando na divisa).
@export_range(0.0, 0.5) var histerese := 0.12
@export var reavaliar := 0.3

@export_group("Movimento leve (longe da câmera)")
@export var movimento_leve := true
@export var leve_desde := 30.0       ## metros da câmera
@export var embalo_ate := 90.0       ## até aqui o corpo segue no embalo nos passos pulados
@export var degrau_leve := 0.35

@export_group("Animação")
@export var poses_por_quadro := 6    ## bots animados por quadro desenhado (fora o jogador)
@export var pose_mais_lenta := 0.07  ## com multidão, quem está perto nunca passa disto (segundos)

@export_group("Decisões da IA (segundos entre uma e outra)")
@export var pensar_combate := 0.1
@export var pensar_perto := 0.16
@export var pensar_medio := 0.3
@export var pensar_longe := 0.6
## Decisões no mesmo passo; quem está em combate passa na frente.
@export var decisoes_por_passo := 8
@export var memoria_visao := 0.1     ## validade do "estou vendo o inimigo" (o tiro sempre confere de novo)
@export var intervalo_desvio := 0.1  ## entre um teste de obstáculo à frente e o próximo

@export_group("Grade espacial")
@export var celula := 48.0
