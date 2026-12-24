extends Node
## Par de rede_cenario_servidor: o 1º a entrar pega o buggy e dirige; todos imprimem o mundo.
const Srv := preload("res://tests/rede_cenario_servidor.gd")
var m: PartidaCliente
var _t := 0.0
var _fez := 0
var _cair := false
var _maior := 0.0
var _ant := Vector3.INF

func _ready() -> void:
	Engine.max_fps = 60
	process_physics_priority = -20   # antes de a partida capturar o comando
	_cair = "--cair" in OS.get_cmdline_user_args()
	Rede.falhou.connect(func(e: String) -> void: print("TC falhou ", e); get_tree().quit(3))
	Rede.comecou.connect(func() -> void:
		m = load("res://scenes/partida_online.tscn").instantiate()
		add_child(m))
	Rede.conectar("127.0.0.1:7350")

func _physics_process(delta: float) -> void:
	if m == null or m.aquecendo or not m._estado_certo:
		return
	_t += delta
	var a := m.player
	a.input.clear_pulses()
	a.input.move = Vector2.ZERO
	if not _cair:
		if _fez == 0 and _t > 8.5 and a.global_position.distance_to(m.veiculos[0].global_position) < 3.0:
			_t = 8.5
			_fez = 1
			a.swap_with_nearest()
			print("TC interage pos=", a.global_position, " vivo=", a.alive, " est=", a.state)
		elif _fez == 1 and _t > 10.0:
			_fez = 2
			print("TC dirigindo=", a.veiculo != null)
		elif _fez == 2 and a.veiculo:
			a.input.move = Vector2(0.4, 1.0) if _t < 14.0 else Vector2.ZERO
			a.input.jump_held = _t > 14.0
			if _ant != Vector3.INF:
				_maior = maxf(_maior, _ant.distance_to(a.veiculo.global_position))
			_ant = a.veiculo.global_position
			if _t > 19.0:
				_fez = 3
				a.swap_with_nearest()
		elif _fez == 3 and _t > 21.0:
			_fez = 4
			print("TC saiu=%s maior_pulo=%.2f m teleportes=%d erro_max=%.2f" % [a.veiculo == null, _maior, m.teleportes, m.erro_max])
	elif _fez == 0 and _t > 13.0:
		_fez = 1
		print("TC viu_motorista=", m.veiculos[0].motorista != null, " andou=", m.veiculos[0].velocidade > 2.0)
		var velho := m
		m = null
		Rede._peer.host.destroy()
		Rede._peer = null
		Rede.sair()
		velho.queue_free()
		await get_tree().create_timer(1.0).timeout
		_t = 16.0
		Rede.conectar(Rede.destino)
		return
	if _t > 27.0:
		print("TC fim ", Srv.resumo(m))
		Rede.sair()
		get_tree().quit()
