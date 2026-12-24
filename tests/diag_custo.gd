extends Node
## Custo de cada parte do registro de diagnóstico (Diagnostico), dentro da partida.
func _t(nome: String, f: Callable) -> void:
	var v: Array[int] = []
	for i in 12:
		await get_tree().create_timer(0.25).timeout
		var a := Time.get_ticks_usec()
		f.call()
		v.append(Time.get_ticks_usec() - a)
	v.sort()
	print("CUSTO %-14s mediana=%.2f ms pior=%.2f ms" % [nome, v[6] / 1000.0, v[11] / 1000.0])

func _ready() -> void:
	add_child(load("res://scenes/match.tscn").instantiate())
	await get_tree().create_timer(3.0).timeout
	Diagnostico.set_process(false)
	await _t("erros_novos", Diagnostico._erros_novos)
	await _t("vram", func() -> void: RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	await _t("draw", func() -> void: RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	await _t("camera", Diagnostico._camera_txt)
	await _t("proc", func() -> void: Diagnostico._proc_kb("/proc/self/status", "VmRSS:"))
	await _t("gravar+print", func() -> void: Diagnostico.marca("teste"))
	await _t("so gravar", func() -> void: Diagnostico.marca("teste", false))
	await _t("so print", func() -> void: print("[diag] teste"))
	await _t("tudo", func() -> void: Diagnostico._process(1.0))
	get_tree().quit()
