class_name AimAssistProfile
extends Resource
## Assistência de mira de uma categoria de arma. Sniper: "proibida" vale acima de tudo.

@export_range(0.0, 1.0) var intensidade := 0.95
@export_range(0.0, 80.0) var alcance := 65.0
@export_range(0.0, 8.0) var angulo_aquisicao := 4.0
@export var proibida := false
