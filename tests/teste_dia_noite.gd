extends Node
## Ciclo de dia e noite: duração, independência do FPS, fases, sinais, meia-noite, luz única.
var falhas := 0
var relogio := 0.0
func ok(c: bool, t: String) -> void:
	print(("ok    " if c else "FALHA ") + t)
	falhas += 0 if c else 1

func novo(hora := 6.0) -> Array:
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	var luz := DirectionalLight3D.new()
	add_child(luz)
	var g := DayNightCycleManager.new()
	g.initial_hour = hora
	add_child(g)
	g.setup(env, luz, self, func() -> float: return relogio, 2)
	g.set_process(false)
	return [g, luz, env]

func rodar(g: DayNightCycleManager, seg: float, fps: float) -> void:
	var n := int(seg * fps)
	for i in n:
		relogio += 1.0 / fps
		g._process(1.0 / fps)

func _ready() -> void:
	var x := novo()
	var g: DayNightCycleManager = x[0]
	var luz: DirectionalLight3D = x[1]
	var env: Environment = x[2]
	ok(absf(g.current_hour - 6.0) < 0.01, "começa às 06:00")
	rodar(g, 45.0, 60.0)
	ok(absf(g.current_hour - 7.0) < 0.02, "45 s reais = 1 hora (%.3f)" % g.current_hour)
	for f in [30.0, 90.0, 120.0]:
		relogio = 0.0
		rodar(g, 270.0, f)
		ok(absf(g.current_hour - 12.0) < 0.02, "a %d FPS: 270 s = 12:00 (%.3f)" % [f, g.current_hour])
	for a in [[6.0, 0.0], [12.0, 48.0], [18.0, 0.0], [0.0, -48.0]]:
		var alt := rad_to_deg(asin(g.direcao_sol(a[0] / 24.0).y))
		ok(absf(alt - a[1]) < 0.6, "sol às %02d h: %.1f°" % [a[0], alt])
	# volta completa: sinais uma vez só, sem saltos
	var cont := {"dia": 0, "noite": 0, "nascer": 0, "por": 0, "fase": 0}
	g.day_started.connect(func() -> void: cont.dia += 1)
	g.night_started.connect(func() -> void: cont.noite += 1)
	g.sunrise_started.connect(func() -> void: cont.nascer += 1)
	g.sunset_started.connect(func() -> void: cont.por += 1)
	g.phase_changed.connect(func(_a: int, _b: int) -> void: cont.fase += 1)
	relogio = 0.0
	g.definir_hora(5.0)
	for k in cont:
		cont[k] = 0
	var salto_cor := 0.0
	var salto_e := 0.0
	var troca := 0.0
	var ant_c := env.fog_light_color
	var ant_e := luz.light_energy
	var ant_b := luz.global_basis.z
	var h0 := g.current_hour
	var us := 0
	var quadros := 0
	for i in 10800:       # 1080 s a 10 atualizações por segundo
		relogio += 0.1
		var t0 := Time.get_ticks_usec()
		g._process(0.1001)
		us += Time.get_ticks_usec() - t0
		quadros += 1
		salto_e = maxf(salto_e, absf(luz.light_energy - ant_e))
		salto_cor = maxf(salto_cor, absf(env.fog_light_color.r - ant_c.r) + absf(env.fog_light_color.b - ant_c.b))
		if luz.global_basis.z.angle_to(ant_b) > 0.05:
			troca = maxf(troca, luz.light_energy)
		ant_b = luz.global_basis.z
		ant_c = env.fog_light_color
		ant_e = luz.light_energy
	ok(absf(fposmod(g.current_hour - h0 + 12.0, 24.0) - 12.0) < 0.02, "1080 s = um dia inteiro")
	ok(cont.dia == 1 and cont.noite == 1 and cont.nascer == 1 and cont.por == 1, "sinais uma vez por dia %s" % cont)
	ok(cont.fase == 8, "8 mudanças de fase")
	ok(salto_e < 0.02 and salto_cor < 0.06, "sem saltos de luz (%.4f) nem de cor (%.4f)" % [salto_e, salto_cor])
	ok(troca < 0.06, "troca sol/lua com a luz quase apagada (%.3f)" % troca)
	ok(find_children("*", "DirectionalLight3D", true, false).size() == 1, "uma única luz direcional")
	print("CUSTO gerente: %.3f ms por atualização, %.4f ms por quadro a 60 FPS" % [us / 1000.0 / quadros, us / 1000.0 / quadros / 6.0])
	# meia-noite, pausa, velocidade, correção suave
	g.definir_hora(23.99)
	rodar(g, 2.0, 60.0)
	ok(g.current_hour < 0.2, "passa da meia-noite (%.3f)" % g.current_hour)
	g.pausar(true)
	var h1 := g.current_hour
	rodar(g, 5.0, 60.0)
	ok(absf(g.current_hour - h1) < 0.001, "pausa")
	g.pausar(false)
	ok(absf(g.current_hour - h1) < 0.01, "volta da pausa sem salto")
	g.definir_velocidade(60.0)
	ok(absf(g.current_hour - h1) < 0.01, "acelerar não muda a hora")
	rodar(g, 1.0, 60.0)
	ok(absf(g.current_hour - h1 - 60.0 / 45.0) < 0.3, "60x: 1 s = 1h20")
	g.definir_velocidade(1.0)
	var h2 := g.current_hour
	g.definir_hora(h2 + 0.05, true)
	ok(absf(g.current_hour - h2) < 0.001, "ressincronizar é suave")
	rodar(g, 8.0, 60.0)
	ok(absf(g.current_hour - h2 - 0.05 - 8.0 / 45.0) < 0.02, "e chega na hora certa")
	var h3 := g.current_hour
	for i in 5:       # cinco avisos seguidos do servidor com a mesma hora: não podem se somar
		g.definir_hora(h3 + 0.05, true)
	rodar(g, 8.0, 60.0)
	ok(absf(g.current_hour - h3 - 0.05 - 8.0 / 45.0) < 0.02, "correções repetidas não se somam")
	# dois "clientes" com o mesmo relógio veem a mesma hora
	relogio = 400.0
	var g2: DayNightCycleManager = novo()[0]
	var g3: DayNightCycleManager = novo()[0]
	ok(absf(g2.current_hour - g3.current_hour) < 0.0001 and absf(g2.current_hour - (6.0 + 400.0 / 45.0)) < 0.01, "quem entra no meio recebe a hora certa")
	print("DIANOITE_FIM falhas=%d" % falhas)
	get_tree().quit()
