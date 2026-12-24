extends Node
## Um jogador de teste: conecta, entra na partida e joga sozinho (--autopilot), relatando a rede.
##   ... res://tests/cliente_rede.tscn -- --conectar=127.0.0.1:7350 --autopilot --tempo=60
var m: PartidaCliente
var _t := 0.0
var _q: PackedFloat32Array = []
var _seg := 0.0
var _tempo := 60.0
var _dano := 0.0
var _ult := [0, 0]
var _cair := -1.0
var _fotos := ""
var _foto_t := 0.0

func _ready() -> void:
	var destino := "127.0.0.1:7350"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--conectar="):
			destino = a.get_slice("=", 1)
		elif a.begins_with("--tempo="):
			_tempo = a.get_slice("=", 1).to_float()
		elif a.begins_with("--cair="):
			_cair = a.get_slice("=", 1).to_float()
		elif a.begins_with("--fotos="):
			_fotos = a.get_slice("=", 1)
		elif a.begins_with("--nome="):
			Perfil.nome = a.get_slice("=", 1)
	if DisplayServer.get_name() == "headless":
		Engine.max_fps = 60
	Rede.falhou.connect(func(e: String) -> void: print("CLI falhou: ", e); get_tree().quit(3))
	Rede.comecou.connect(func() -> void:
		_seg = 0.0
		m = load("res://scenes/partida_online.tscn").instantiate()
		add_child(m)
		print("CLI carregou itens_mapa=%d baus=%d" % [m._itens_do_mapa, m._baus.size()])
		m.player.damaged.connect(func(d: float, _c: bool, _a: Actor) -> void: _dano += d)
		m.kill_feed.connect(func(t: String, _h: bool) -> void: print("CLI abate: ", t))
		m.match_ended.connect(func(v: bool, l: int) -> void: print("CLI fim vitoria=%s lugar=%d" % [v, l])))
	Rede.conectar(destino)

func _process(delta: float) -> void:
	if m == null:
		return
	_t += delta
	_seg += delta
	_q.append(delta)
	if "--olhar" in OS.get_cmdline_user_args():
		# olha um pouco para cima e, eliminado, aperta ASSISTIR
		if m.player.alive:
			m.rig.pitch = 0.3
		elif m.espectador == null and m.hud._end_panel != null:
			m.hud._assistir()
	if _seg >= 5.0:
		var vis: int = m.actors.filter(func(a: Actor) -> bool: return a != m.player and a.visible and a.alive).size()
		print("CLI t=%d %s est=%d pos=%s vida=%d vivos=%d vis=%d ping=%d atraso=%.1f corr=%d tele=%d erro_max=%.2f itens=%d armas=%d abates=%d dano+%d dano-%d rec_kBs=%.1f env_kBs=%.1f" % [_t, "sala" if m.aquecendo else "jogo", m.player.state, m.player.global_position.round(), m.player.health, m.alive_count, vis,
			Rede.ping(), m._atraso, m.correcoes, m.teleportes, m.erro_max, m._itens.size(), m.player.inventory.slots.filter(func(w: Variant) -> bool: return w != null).size(), m.player.kills, m.player.damage_dealt, _dano,
			(Rede.recebidos - _ult[0]) / _seg / 1024.0, (Rede.enviados - _ult[1]) / _seg / 1024.0])
		_q.sort()
		print("CLI quadros fps=%.1f pior1%%=%.1f assiste=%s" % [_q.size() / _seg, 1.0 / _q[int(_q.size() * 0.99)], m.foco.display_name if m.foco != m.player else "-"])
		_q.clear()
		_ult = [Rede.recebidos, Rede.enviados]
		_seg = 0.0
		m.correcoes = 0
		m.erro_max = 0.0
	if _cair > 0.0 and _t > _cair:
		# derruba a conexão sem avisar e volta 4 s depois, como quem perdeu o Wi-Fi
		_cair = -1.0
		print("CLI caindo: pos=%s vida=%d abates=%d eu=%d" % [m.player.global_position.round(), m.player.health, m.player.kills, m.actors.find(m.player)])
		var velho := m
		m = null
		Rede._peer.host.destroy()
		Rede._peer = null
		Rede.sair()
		velho.queue_free()
		await get_tree().create_timer(4.0).timeout
		Rede.conectar(Rede.destino)
		return
	if _fotos != "":
		_foto_t -= delta
		if _foto_t <= 0.0:
			_foto_t = 6.0
			get_viewport().get_texture().get_image().save_jpg("%s/online_%02d.jpg" % [_fotos, _t], 0.85)
	if _t > _tempo:
		print("FIM_LIMPO")
		Rede.sair()
		get_tree().quit()
