extends SceneTree
## Gera os sons realistas, mede o tempo e salva WAVs para ouvir/analisar.
## Uso: godot --headless --path . --script res://tests/exportar_sons.gd -- <pasta>
func _init() -> void:
	var pasta: String = OS.get_cmdline_user_args()[0]
	var t0 := Time.get_ticks_msec()
	var sons := {}
	for sup: String in SfxRealista.SUPERFICIES:
		sons["passo_" + sup + "_andando"] = SfxRealista.passo(sup, 300, 0.15)
		sons["passo_" + sup + "_correndo"] = SfxRealista.passo(sup, 700, 1.0)
	sons["pouso"] = SfxRealista.pouso(false, 81)
	sons["pouso_forte"] = SfxRealista.pouso(true, 82)
	sons["capsula"] = SfxRealista.capsula(61)
	sons["ferrolho"] = SfxRealista.ferrolho(71)
	sons["sirene"] = SfxRealista.sirene()
	print("SINTESE_MS ", Time.get_ticks_msec() - t0)
	for k: String in sons:
		var s: PackedFloat32Array = sons[k]
		var pico := 0.0
		var nan := 0
		for v in s:
			if is_nan(v) or is_inf(v):
				nan += 1
			else:
				pico = maxf(pico, absf(v))
		var data := PackedByteArray()
		data.resize(s.size() * 2)
		for i in s.size():
			data.encode_s16(i * 2, int(clampf(0.0 if is_nan(s[i]) else s[i], -1.0, 1.0) * 32000.0))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = SfxRealista.RATE
		w.data = data
		w.save_to_wav(pasta.path_join(k + ".wav"))
		print("SOM %s dur=%.2f pico=%.2f nan=%d" % [k, s.size() / float(SfxRealista.RATE), pico, nan])
	quit()
