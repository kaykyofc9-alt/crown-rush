class_name KillAnnouncerConfig
extends Resource
## Regras e aparência dos anúncios de abate. Tudo ajustável no Inspector
## (kill_announcer_config.tres).

@export_group("Sequências")
## Tempo máximo entre dois abates seguidos para contar como multikill.
@export var janela_multikill := 10.0
## Abates dentro da janela -> conquista.
@export var multikill := {2: "double_kill", 3: "triple_kill", 4: "quadra_kill", 5: "penta_kill"}
## Abates sem morrer -> conquista. A última vale também para números maiores.
@export var streak := {6: "unstoppable", 7: "dominating", 8: "godlike", 9: "legendary", 10: "crown_master", 11: "crown_slayer"}
## Depois da última conquista, a voz só volta a cada tantos abates (a medalha aparece sempre).
@export var repetir_ultima_a_cada := 5

@export_group("Prioridade (menor = mais importante)")
@export var prioridade := {"crown_slayer": 1, "crown_master": 1, "legendary": 2, "godlike": 2, "dominating": 3, "unstoppable": 3,
	"first_blood": 3, "penta_kill": 4, "quadra_kill": 4, "triple_kill": 4, "double_kill": 4, "headshot": 5, "normal": 6}
@export var nomes := {"first_blood": "FIRST BLOOD", "double_kill": "DOUBLE KILL", "triple_kill": "TRIPLE KILL", "quadra_kill": "QUADRA KILL",
	"penta_kill": "PENTA KILL", "unstoppable": "UNSTOPPABLE", "dominating": "DOMINATING", "godlike": "GODLIKE", "legendary": "LEGENDARY",
	"crown_master": "CROWN MASTER", "crown_slayer": "CROWN SLAYER", "headshot": "HEADSHOT", "normal": "ELIMINADO"}

@export_group("Narração")
@export_dir var pasta_vozes := "res://assets/announcer"
## Uma voz que ficou esperando mais do que isto é jogada fora.
@export var validade_na_fila := 1.6
@export var espera_maxima := 1
## Voz mais cheia (dB antes do limitador do canal dela) e mais alta (dB depois dele; o
## limitador da saída geral impede que estoure).
@export var reforco_voz_db := 6.0
@export var ganho_voz_db := 6.0
## Quanto os outros sons abaixam só enquanto o narrador fala (dB).
@export var abaixar_outros_db := -7.0
@export var tempo_abaixar := 0.06
@export var tempo_voltar := 0.3

@export_group("Medalha")
@export var atlas: Texture2D
## Ordem das medalhas no atlas, da esquerda para a direita e de cima para baixo.
@export var ordem_atlas: PackedStringArray = ["normal", "headshot", "double_kill", "triple_kill", "quadra_kill", "penta_kill",
	"unstoppable", "dominating", "godlike", "legendary", "crown_master", "crown_slayer"]
@export var colunas_atlas := 4
@export var lado := 112.0
@export var duracao_normal := 1.2
@export var duracao_headshot := 1.5
@export var duracao_conquista := 1.8
@export var cores := {"normal": Color(0.88, 0.93, 1.0), "headshot": Color(1.0, 0.27, 0.2), "first_blood": Color(1.0, 0.35, 0.25),
	"double_kill": Color(0.35, 0.7, 1.0), "triple_kill": Color(0.75, 0.45, 1.0), "quadra_kill": Color(1.0, 0.8, 0.3),
	"penta_kill": Color(1.0, 0.3, 0.25), "unstoppable": Color(1.0, 0.55, 0.15), "dominating": Color(0.8, 0.86, 0.95),
	"godlike": Color(1.0, 0.86, 0.35), "legendary": Color(0.85, 0.5, 1.0), "crown_master": Color(1.0, 0.82, 0.25), "crown_slayer": Color(1.0, 0.88, 0.45)}

func prio(id: String) -> int:
	return int(prioridade.get(id, 6))
