extends Node3D
## Pisadas detectadas na animação: cadência por velocidade e alternância esquerda/direita.
## Uso: godot --path . res://tests/teste_passos.tscn -- [estilo]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var estilo: String = args[0] if args.size() > 0 else "ghost"
	var arma := load("res://resources/weapons/faisca_ar.tres")
	var falhas := 0
	for caso in [[3.0, 0, true], [5.0, 0, true], [7.8, 0, true], [7.8, 0, false], [2.5, 1, true]]:
		var cv := CharacterVisual.new()
		add_child(cv)
		cv.build(Color(0.4, 0.2, 0.6), Color.WHITE, estilo)
		if caso[2]:
			cv.set_weapon(arma)
		var sp: float = caso[0]
		var tempos := []
		var lados := []
		var forcas := []
		var t := 0.0
		for passo in 240:
			cv.vel_local = Vector3(0, 0, sp)
			cv.update_pose(1.0 / 60.0, sp, true, Actor.State.GROUND, caso[1], 0.0, false, caso[2], true)
			for e: Array in cv.pisadas:
				if t > 1.0:
					tempos.append(t)
					lados.append(e[0])
					forcas.append(snappedf(e[1], 0.01))
			cv.pisadas.clear()
			t += 1.0 / 60.0
			await get_tree().process_frame
		var por_s := tempos.size() / 3.0
		var alterna := true
		for i in range(1, lados.size()):
			if lados[i] == lados[i - 1]:
				alterna = false
		print("PASSOS vel=%.1f %s arma=%s: %.2f/s alterna=%s forcas=%s" % [sp, "agach" if caso[1] == 1 else "pe", caso[2], por_s, alterna, forcas.slice(0, 6)])
		if por_s < 1.2 or por_s > 5.0 or not alterna:
			falhas += 1
			print("FALHA cadencia/alternancia")
		cv.queue_free()
	var limite := Time.get_ticks_msec() + 8000
	while Sfx.stream("espalhar") == null and Time.get_ticks_msec() < limite:
		await get_tree().process_frame
	# níveis: leve x forte, sem estourar
	for sup in SfxRealista.SUPERFICIES:
		var r := []
		for suf in ["", "_forte"]:
			var w: AudioStreamWAV = Sfx.stream("passo_" + sup + suf)
			var pico := 0.0
			var soma := 0.0
			var n := w.data.size() / 2
			for i in n:
				var x := absf(w.data.decode_s16(i * 2) / 32768.0)
				pico = maxf(pico, x)
				soma += x * x
			r.append("pico %.2f rms %.3f" % [pico, sqrt(soma / n)])
			if pico > 0.98:
				falhas += 1
				print("FALHA estouro ", sup, suf)
		print("SOM %s  leve[%s]  forte[%s]" % [sup, r[0], r[1]])
	print("PASSOS_FIM falhas=%d" % falhas)
	get_tree().quit.call_deferred()
