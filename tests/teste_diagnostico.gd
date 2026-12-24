extends Node
## O aviso "o jogo fechou sozinho" só pode aparecer depois de uma queda de verdade.
## Uso: godot --headless --path . res://tests/teste_diagnostico.tscn
func _ready() -> void:
	var falhas := 0
	var casos := {
		"saída normal": ["   1.0 fase menu\n  18.3 " + Diagnostico.FIM + "\n", false],
		"app pausado e fechado": ["   1.0 fase menu\n  18.3 " + Diagnostico.PAUSA + "\n", false],
		"voltou da pausa e caiu": ["  18.3 " + Diagnostico.PAUSA + "\n  19.0 == voltou\n  20.0 partida fps=60\n", true],
		"queda no meio da partida": ["   1.0 fase partida\n  20.0 partida fps=60\n", true],
	}
	var guardado := FileAccess.get_file_as_string(Diagnostico.ATUAL)
	for nome: String in casos:
		var f := FileAccess.open(Diagnostico.ATUAL, FileAccess.WRITE)
		f.store_string(casos[nome][0])
		f.close()
		Diagnostico.crash_texto = ""
		Diagnostico._ler_anterior()
		var ok: bool = (Diagnostico.crash_texto != "") == casos[nome][1]
		falhas += 0 if ok else 1
		print("%s %s" % ["OK    " if ok else "FALHA ", nome])
	var g := FileAccess.open(Diagnostico.ATUAL, FileAccess.WRITE)
	g.store_string(guardado)
	print("DIAGNOSTICO_FIM falhas=%d" % falhas)
	get_tree().quit()
