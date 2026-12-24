extends Node
## Partidas seguidas: abre e fecha a partida várias vezes e confere se memória e nós voltam.
## Uso: godot --headless --fixed-fps 60 --path . res://tests/teste_seguidas.tscn -- --sem-espera --autopilot --participantes=100
func _ready() -> void:
	var mem := []
	var nos := []
	var orfaos := []
	for i in 5:
		var m: MatchController = load("res://scenes/match.tscn").instantiate()
		add_child(m)
		for q in 60 * 75:
			await get_tree().physics_frame
		var n: int = m.actors.size()
		m.queue_free()
		for q in 20:
			await get_tree().process_frame
		mem.append(OS.get_static_memory_usage() / 1048576.0)
		nos.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		orfaos.append(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
		print("SEGUIDA %d participantes=%d mem=%.0fMB nos=%d orfaos=%d objetos=%d" % [i + 1, n, mem[i], nos[i], orfaos[i], int(Performance.get_monitor(Performance.OBJECT_COUNT))])
	var cresce: float = mem[4] - mem[1]
	print("SEGUIDAS_FIM falhas=%d cresceu=%.1fMB (da 2ª à 5ª)" % [int(cresce > 12.0) + int(nos[4] > nos[1] + 20) + int(orfaos[4] > orfaos[1] + 20), cresce])
	get_tree().quit()
