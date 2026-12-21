extends Node
## TestDestructionMobile.tscn: abre uma partida com os controles de toque ligados (só nesta
## execução, nada é salvo). Na sala de espera há uma torre de pedra de treino: segure o botão
## da picareta (canto inferior direito) para minerar, acerte o ponto fraco azul e derrube
## as duas colunas para ver a queda em cadeia.
func _ready() -> void:
	Settings.force_touch = true
	get_tree().change_scene_to_file.call_deferred("res://scenes/match.tscn")
