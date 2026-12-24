class_name MusicaConfig
extends Resource
## Ajustes da trilha sonora (resources/audio/musica.tres, editável no Inspector).

@export_file("*.ogg") var lobby := "res://assets/musica/lobby.ogg"
@export_file("*.ogg") var vitoria := "res://assets/musica/vitoria.ogg"
@export_group("Transições (segundos)")
@export_range(0.0, 5.0, 0.1) var entrada_lobby := 1.5
@export_range(0.0, 5.0, 0.1) var saida_partida := 1.5
@export_range(0.0, 5.0, 0.1) var saida_vitoria := 0.8
@export_group("Vitória")
## Quanto os efeitos (combate e ambiente) abaixam enquanto a música de vitória toca.
@export_range(-40.0, 0.0, 0.5) var efeitos_na_vitoria_db := -12.0
@export_range(0.0, 5.0, 0.1) var abaixar_efeitos := 0.8
