class_name AimAssistConfig
extends Resource
## Balanceamento da assistência de mira (graus, segundos e metros).

@export_group("Perfis por arma")
@export var fuzil: AimAssistProfile
@export var submetralhadora: AimAssistProfile
@export var escopeta: AimAssistProfile
@export var pistola: AimAssistProfile
@export var sniper: AimAssistProfile

@export_group("Alvo")
@export var angulo_manter_mais := 2.0        ## folga (graus) para continuar no mesmo alvo
@export var alcance_maximo := 65.0
@export var buscas_por_segundo := 15.0
@export var conferir_visao := 0.016          ## segundos entre um teste de visão do alvo e outro
@export var vantagem_atual := 0.35           ## histerese: quanto o outro precisa ser melhor
@export_range(0.5, 0.95) var altura_peito := 0.8     ## fração da altura do pescoço
@export_range(0.5, 1.0) var alcance_cheio := 0.55    ## até esta fração do alcance: força toda

@export_group("Atração para o peito")
@export_range(0.0, 1.0) var horizontal := 0.65
@export_range(0.0, 1.0) var vertical := 0.75
@export var velocidade := 10.0
@export var graus_por_segundo := 65.0
@export var entrada := 0.10
@export var saida := 0.15
@export var folga_lado := 0.09               ## metros em volta do peito sem puxar
@export var folga_altura := 0.07
@export_range(0.0, 0.7) var acompanhar := 0.45       ## quanto do movimento do alvo a mira segue

@export_group("Resistência (mira grudada)")
@export_range(0.45, 1.0) var sens_lado := 0.75
@export_range(0.45, 1.0) var sens_altura := 0.60
@export_range(0.45, 1.0) var sens_minima := 0.45
@export var atirando_mais := 0.12            ## tira mais isto da sensibilidade atirando

@export_group("Puxar capa: toque")
@export var toque_inicio := 0.6
@export var toque_fim := 2.0
@export_group("Puxar capa: mouse")
@export var mouse_inicio := 0.5
@export var mouse_fim := 1.7
@export_group("Puxar capa")
@export var janela := 0.15                   ## segundos de movimento somados
@export var sustentado := 1.5                ## arrasto longo e lento: vale este múltiplo do limite
@export var livre_minimo := 0.20
@export var distancia_base := 13.0           ## a esta distância valem os graus acima; longe, menos

@export_group("Miras")
@export var mira_quadril := 1.0
@export var mira_ponto := 0.9
@export var mira_2x := 0.75
@export var mira_4x := 0.45
@export var mira_8x := 0.0

@export_group("Modos do jogador")
@export var modo_padrao := 1.0
@export var modo_precisao := 0.5
@export var fator_mouse := 0.7

func perfil(kind: int) -> AimAssistProfile:
	match kind:
		WeaponData.Kind.RIFLE:
			return fuzil
		WeaponData.Kind.SMG:
			return submetralhadora
		WeaponData.Kind.SHOTGUN:
			return escopeta
		WeaponData.Kind.PISTOL:
			return pistola
		WeaponData.Kind.SNIPER:
			return sniper
	return null

func multiplicador_mira(mirando: bool, zoom: float) -> float:
	if not mirando:
		return mira_quadril
	if zoom >= 6.0:
		return mira_8x
	if zoom >= 3.0:
		return mira_4x
	if zoom > 1.05:
		return mira_2x
	return mira_ponto
