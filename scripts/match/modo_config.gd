class_name ModoConfig
extends Resource
## O que muda entre a partida clássica (50) e a intensa (100). Mapa, armas, zona e regras são
## os mesmos: aqui só ficam os parâmetros que dependem do número de participantes.

@export var participantes := 50
@export var nome := "BATTLE ROYALE CLÁSSICO"
@export var detalhe := "50 JOGADORES"

@export_group("Pouso dos bots")
## Chance de pousar numa localidade (o resto cai em qualquer terra firme).
@export_range(0.0, 1.0) var chance_local := 0.65
## Acima de 0: divide os bots pelas localidades, pesando pela área; perto da rota do balão vale mais.
@export var dividir_locais := false
@export var peso_rota := 1.5

@export_group("Loot (multiplica o que o mapa já tem)")
@export var loot := 1.0

@export_group("Tática dos bots")
## Investigar tiros, atacar pelo lado ou por trás, emboscar e procurar lugares movimentados.
@export var taticos := false
@export var ouvir_tiro := 150.0
@export_range(0.0, 1.0) var chance_investigar := 0.45
@export_range(0.0, 1.0) var chance_flanco := 0.4
@export var flanco_cd := Vector2(7.0, 14.0)
@export var flanco_dist := Vector2(18.0, 32.0)     ## distância do inimigo ao fechar o flanco
@export var emboscada := Vector2(3.0, 7.0)         ## segundos agachado esperando
@export_range(0.0, 1.0) var chance_local_patrulha := 0.6
