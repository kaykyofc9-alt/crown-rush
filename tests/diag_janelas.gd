extends Node
## Uso: --headless --path . res://tests/diag_janelas.tscn -- --detalhes
## Lê as caixas geradas, inclusive as de andares altos. Testa a física da partida.

var jogador: Actor
var espaco: PhysicsDirectSpaceState3D
var detalhes := false
var totais := {}
var passam := 0
var falham := 0
var montantes := {}
var centrais := {}
var passam_auto := 0
var auto_no_ponto := false

func _ready() -> void:
	detalhes = "--detalhes" in OS.get_cmdline_user_args()
	Settings.map_id = "yamato"
	var partida: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(partida)
	partida.espera_restante = 999.0
	partida.controller.process_mode = Node.PROCESS_MODE_DISABLED
	partida.brains.clear()
	await get_tree().physics_frame
	await get_tree().physics_frame
	jogador = partida.player
	jogador.state = Actor.State.GROUND
	jogador.velocity = Vector3.ZERO
	espaco = jogador.get_world_3d().direct_space_state
	var dados: Dictionary = FileAccess.open(YamatoMap.DIR + "construcoes.dat", FileAccess.READ).get_var()
	_varrer(dados.colisoes)
	print("DIAG_CENTRO ", centrais)
	print("DIAG_AUTO passam=%d falham=%d" % [passam_auto, passam + falham - passam_auto])
	for tipo: String in totais:
		print("DIAG ", tipo, " ", totais[tipo])
	print("DIAG_FIM total=%d passam=%d falham=%d" % [passam + falham, passam, falham])
	get_tree().quit(1 if passam + falham == 0 else 0)

func _centro(a: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(a[i+9], a[i+10], a[i+11])

func _varrer(colisoes: Dictionary) -> void:
	# Cada registro contém uma transformação e três dimensões. Os montantes
	# podem cair no ladrilho vizinho, por isso são indexados antes da varredura.
	for a: PackedFloat32Array in colisoes.values():
		for i in range(0, a.size(), 15):
			if a[i+13] < 1.0 or a[i+14] > 0.35:
				continue
			var p := _centro(a, i)
			var chave := roundi(p.y * 100.0)
			if not montantes.has(chave):
				montantes[chave] = []
			montantes[chave].append(p)
	for a: PackedFloat32Array in colisoes.values():
		for i in range(0, a.size() - 15, 15):
			# Os dois kits gravam peitoril e verga consecutivos, com o mesmo
			# centro em planta e a mesma largura, em ordens opostas.
			var j := i + 15
			if a[i+12] != a[j+12] or a[i+14] != a[j+14] or a[i+14] > 0.35:
				continue
			var p := _centro(a, i)
			var q := _centro(a, j)
			if p.x != q.x or p.z != q.z or a[i+4] < 0.99:
				continue
			var normal := Vector3(a[i+6], 0, a[i+8]).normalized()
			var baixo := i if p.y < q.y else j
			var alto := j if baixo == i else i
			var topo := _centro(a, baixo) + Vector3.UP * a[baixo+13] * 0.5
			var vao := _centro(a, alto).y - a[alto+13] * 0.5 - topo.y
			if vao < 1.0 or vao > 3.0:
				continue
			if baixo == j and is_equal_approx(a[i+14], 0.2):
				_testar("moderna", topo, normal, a[baixo+13], vao, a[i+12])
			elif baixo == i:
				var escala := a[i+14] / 0.22
				if not (is_equal_approx(a[i+13] / escala, 0.94) or is_equal_approx(a[i+13] / escala, 1.18)):
					continue
				var lado := Vector3(a[i], 0, a[i+2])
				var largura := a[i+12]
				var meio := topo + Vector3.UP * vao * 0.5
				var n := -1
				for k in range(roundi(meio.y * 100.0) - 1, roundi(meio.y * 100.0) + 2):
					for coluna: Vector3 in montantes.get(k, []):
						var d := coluna - meio
						if absf(d.dot(normal)) < 0.002 and absf(d.dot(lado)) < largura * 0.5:
							n += 1
				# _parede distribui n janelas entre n+1 montantes.
				for indice in n:
					var x := largura * ((indice + 0.5) / n - 0.5)
					_testar("japonesa", topo + lado * x, normal, a[i+13], vao, minf(largura / n * 0.65, 2.1 * escala))

func _raio(a: Vector3, b: Vector3) -> Dictionary:
	return espaco.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, Actor.LAYER_WORLD))

func _consultar(topo: Vector3, normal: Vector3, altura: float) -> String:
	var fora := topo + normal * 0.90 - Vector3.UP * altura
	var piso := _raio(fora + Vector3.UP * 0.4, fora - Vector3.UP * 40.0)
	var pe: Vector3 = piso.get("position", fora - Vector3.UP * 40.0)
	jogador.global_position = pe + Vector3.UP * 0.005
	jogador.yaw = atan2(normal.x, normal.z)
	jogador.rotation.y = jogador.yaw
	var passou := jogador._tentar_pular_obstaculo(true)
	var motivo := jogador._vault_motivo
	var desnivel := topo.y - pe.y
	# Não confundir outro obstáculo no mesmo raio com a janela procurada.
	auto_no_ponto = false
	if piso.is_empty() or desnivel > Actor.VAULT_ALTURA_JANELA:
		motivo = "sem_piso_externo_ao_alcance"
	elif desnivel < 0.45:
		motivo = "degrau"
	else:
		if passou and jogador._vault_apoio.distance_to(topo) > 0.22:
			motivo = "outro_obstaculo"
		# No jogo essas duas alturas são consultadas em quadros diferentes.
		jogador.velocity = -normal * jogador.movement.run_speed
		jogador.input.move = Vector2(0, 1)
		for altura_auto: float in [Actor.VAULT_CINTURA_ALTA, Actor.VAULT_CINTURA_BAIXA]:
			if jogador._tentar_pular_obstaculo(true, altura_auto) and jogador._vault_apoio.distance_to(topo) <= 0.22:
				auto_no_ponto = true
				break
		jogador.velocity = Vector3.ZERO
	return motivo

func _testar(tipo: String, topo: Vector3, normal: Vector3, altura: float, vao: float, largura: float) -> void:
	var motivo := _consultar(topo, normal, altura)
	var chave := "passam" if motivo.is_empty() else motivo
	centrais[chave] = centrais.get(chave, 0) + 1
	var auto := auto_no_ponto
	var inicio := jogador.global_position
	var desnivel := topo.y - jogador.global_position.y
	# Escadas, divisórias e folhas recolhidas podem cobrir só parte do vão.
	var lado := Vector3.UP.cross(normal)
	var folga := largura * 0.5 - jogador.movement.capsule_radius - 0.03
	var fechado := true
	for fracao: float in [0.0, -0.5, 0.5, -1.0, 1.0]:
		var ponto := topo + lado * folga * fracao
		var centro := ponto + Vector3.UP * vao * 0.5
		if _raio(centro + normal * 0.35, centro - normal * 0.35).is_empty():
			fechado = false
		if fracao != 0.0:
			if _consultar(ponto, normal, altura).is_empty():
				motivo = ""
			auto = auto or auto_no_ponto
		if motivo.is_empty() and auto and not fechado:
			break
	if auto:
		passam_auto += 1
	elif detalhes and motivo.is_empty():
		var livre := jogador._livre(inicio, jogador.movement.stand_height, jogador.movement.capsule_radius)
		print("SO_MANUAL ", tipo, " ", topo, " h=%.2f peitoril=%.2f" % [desnivel, altura], " exterior_livre=", livre)
	if motivo.is_empty():
		passam += 1
		motivo = "passam"
	else:
		falham += 1
		if detalhes:
			print("FALHA ", tipo, " ", topo, " h=%.2f " % desnivel, motivo, " fechado=", fechado)
	if not totais.has(tipo):
		totais[tipo] = {}
	var grupo: Dictionary = totais[tipo]
	grupo[motivo] = grupo.get(motivo, 0) + 1
	if fechado:
		grupo["todos_raios_bloqueados"] = grupo.get("todos_raios_bloqueados", 0) + 1
