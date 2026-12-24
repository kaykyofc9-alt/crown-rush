extends Node
## Fotos do minimapa, do mapa grande e da marcação no mundo. Devolve o perfil.
## Uso: res://tests/foto_mapa.tscn -- --saida=<pasta> [--toque]
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]

func _q(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _foto(p: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)

func _ready() -> void:
	var saida := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--saida="):
			saida = a.trim_prefix("--saida=")
	var g := {}
	for a in ARQS:
		g[a] = FileAccess.get_file_as_bytes(a) if FileAccess.file_exists(a) else null
	Settings.force_touch = "--toque" in OS.get_cmdline_user_args()
	Settings.quality = 1
	Settings.participantes = 50
	Settings.hud_layout = {}
	Settings.mapa_rotativo = "--girar" in OS.get_cmdline_user_args()
	var m: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _q(20)
	m._fechar_sala()
	m.ship.progress = 0.42
	await _q(60)
	m.marcacoes.set_waypoint(m.player, Vector2(3, 660))
	await _q(20)
	await _foto(saida + "/nave.png")
	m.mapa.abrir()
	await _q(30)
	await _foto(saida + "/mapa_nave.png")
	m.mapa.fechar()
	m.eject(m.player)
	var y := m.island.height_at(58, 820)
	m.player.velocity = Vector3.ZERO
	m.player.global_position = Vector3(58, y + 0.4, 820)
	m.player.state = Actor.State.GROUND
	m.player.health = 100000.0      # a foto não pode acabar em eliminação
	m.rig.yaw = 0.35
	m.rig.pitch = -0.05
	m.zone.start(0.05)
	await _q(170)
	m.player.health = 100.0
	await _foto(saida + "/chao.png")
	m.mapa.abrir()
	m.mapa.center_on_player()
	m.mapa._segue = false
	m.mapa.zoom = 3.4
	await _q(30)
	await _foto(saida + "/mapa_perto.png")
	print("ABRIR ", _medir_abrir(m))
	await _quadros(m, true)
	m.mapa.fechar()
	await _q(20)
	await _quadros(m, false)
	for a in ARQS:
		if g[a] != null:
			FileAccess.open(a, FileAccess.WRITE).store_buffer(g[a])
	print("FOTO_FIM")
	get_tree().quit()

func _medir_abrir(m: MatchController) -> String:
	m.mapa.fechar()
	var t := Time.get_ticks_usec()
	m.mapa.abrir()
	return "%.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0)

## Tempo dos quadros dando zoom, arrastando e marcando sem parar (e com o mapa fechado).
func _quadros(m: MatchController, aberto: bool) -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var ms := PackedFloat32Array()
	var antes := Time.get_ticks_usec()
	for i in 240:
		if aberto:
			var c := m.mapa.carta.tela.get_center()
			m.mapa.dar_zoom(1.03 if i % 120 < 60 else 1.0 / 1.03, c + Vector2(100, 40))
			m.mapa.carta.centro.x += sin(i * 0.1) * 6.0
			if i % 20 == 0:
				m.marcacoes.set_waypoint(m.player, m.mapa.carta.mundo(c))
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		ms.append((t - antes) / 1000.0)
		antes = t
	ms.sort()
	print("QUADROS mapa %s: mediana %.1f ms, pior1%% %.1f ms" % ["aberto" if aberto else "fechado", ms[120], ms[237]])
