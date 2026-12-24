class_name WaterProfile
extends Resource
## Um tipo de água (oceano, lago, rio, pântano): aparência, resistência e som.
## Editável no Inspector em res://resources/water/*.tres.

enum Tipo { OCEANO, LAGO, RIO, PANTANO }

@export var nome := "Água"
@export var tipo: Tipo = Tipo.LAGO

@export_group("Cores")
@export var cor_rasa := Color(0.36, 0.86, 0.84)
@export var cor_media := Color(0.12, 0.6, 0.78)
@export var cor_funda := Color(0.04, 0.24, 0.48)
@export var cor_espuma := Color(0.95, 0.99, 1.0)

@export_group("Transparência")
## Opacidade na beira (0 = vidro).
@export_range(0.0, 1.0) var opacidade_rasa := 0.35
## Opacidade máxima, na parte funda.
@export_range(0.0, 1.0) var opacidade_funda := 0.96
## Profundidade (m) em que a água fica opaca. Água turva = valor pequeno.
@export var profundidade_opaca := 6.0

## Quanto do céu aparece na superfície (água suja reflete pouco).
@export_range(0.0, 1.0) var reflexo := 1.0

@export_group("Ondas")
@export var altura_onda := 0.1
@export var velocidade_onda := 1.0
@export_range(0.0, 1.0) var espuma := 0.9
## Correnteza só visual (m/s), no sentido em que o rio desce.
@export var fluxo := 0.0

@export_group("Jogo")
## Perda de velocidade andando (0,15 = 15% mais lento).
@export_range(0.0, 0.9) var resistencia_rasa := 0.08
@export_range(0.0, 0.9) var resistencia_funda := 0.3
@export var intensidade_impacto := 1.0

@export_group("Debaixo d'água")
@export var cor_submersa := Color(0.05, 0.36, 0.46)
## Alcance da visão mergulhado (m).
@export var visibilidade := 26.0

@export_group("Som")
@export_enum("agua", "lama") var som := "agua"

## Material da superfície para este perfil (qualidade 0 usa o shader leve).
func criar_material(qualidade: int, ruido: Texture2D, alturas: Texture2D, tamanho_mapa: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/agua_baixo.gdshader" if qualidade == 0 else "res://shaders/agua.gdshader")
	m.set_shader_parameter("ruido", ruido)
	m.set_shader_parameter("alturas", alturas)
	m.set_shader_parameter("tamanho_mapa", tamanho_mapa)
	m.set_shader_parameter("amplitude", altura_onda)
	m.set_shader_parameter("vel_onda", velocidade_onda)
	m.set_shader_parameter("raso", cor_rasa)
	m.set_shader_parameter("medio", cor_media)
	m.set_shader_parameter("fundo", cor_funda)
	m.set_shader_parameter("cor_espuma", cor_espuma)
	m.set_shader_parameter("submersa", cor_submersa)
	m.set_shader_parameter("opaco_raso", opacidade_rasa)
	m.set_shader_parameter("opaco_fundo", opacidade_funda)
	m.set_shader_parameter("prof_opaca", profundidade_opaca)
	m.set_shader_parameter("espuma", espuma)
	m.set_shader_parameter("fluxo", fluxo)
	m.set_shader_parameter("reflexo", reflexo)
	return m
