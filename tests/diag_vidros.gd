extends Node
## Todas as vidraças do mapa (vidros.dat) e todas as janelas das construções exploráveis (vaos):
## dos dois lados, com o jogador de pé em frente, o botão de pular passa pela janela?
## Uso: godot --headless --path . res://tests/diag_vidros.tscn -- [--detalhes] [--so=vidro|vao|local] [--parte=1/2] [--real]
##   --real: pula de verdade uma amostra (uma por tipo/altura/tamanho) e confere que atravessou.
var p: Actor
var esp: PhysicsDirectSpaceState3D
var det := false
const TIPOS := ["biblioteca","escola","castelo","hospital","hotel","delegacia","bombeiros","prefeitura",
	"residencial","residencial_grande","arranha_ceu","casa_sunset","torre_neo","casa_tropical","chale_gelo",
	"casa_adobe","galpao_ferro","loja_crow","terminal_aero","lab_omega","vestiario_arena"]
## Reaproveita a leitura das janelas de diag_janelas (caixas de peitoril e verga).
class Leitor extends "res://tests/diag_janelas.gd":
	var lista := []
	func _ready() -> void:
		pass
	func _testar(tipo: String, topo: Vector3, normal: Vector3, _altura: float, vao: float, largura: float) -> void:
		lista.append([tipo, topo, normal, vao, largura])
var exemplos := {}
var reais := {}
var tot := {}
var feitos := {}

func _ready() -> void:
	det = "--detalhes" in OS.get_cmdline_user_args()
	Settings.map_id = "yamato"
	var m: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	m.espera_restante = 9999.0
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.brains.clear()
	for i in 3:
		await get_tree().physics_frame
	p = m.player
	p.state = Actor.State.GROUND
	p.velocity = Vector3.ZERO
	p.process_mode = Node.PROCESS_MODE_DISABLED
	esp = p.get_world_3d().direct_space_state
	var so := ""
	var parte := PackedStringArray(["1", "1"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--so="):
			so = a.split("=")[1]
		elif a.begins_with("--parte="):
			parte = a.split("=")[1].split("/")
	var cont := 0
	if so in ["", "vao"]:
		var l := Leitor.new()
		l._varrer(FileAccess.open(YamatoMap.DIR + "construcoes.dat", FileAccess.READ).get_var().colisoes)
		for j: Array in l.lista:
			cont += 1
			if cont % int(parte[1]) == int(parte[0]) % int(parte[1]):
				_janela("vao_" + j[0], Transform3D(Basis(Vector3.UP.cross(j[2]), Vector3.UP, j[2]), j[1] + Vector3.UP * j[3] * 0.5), Vector2(j[4], j[3]))
		l.free()
	if so in ["", "local"]:
		for tipo in TIPOS:
			var cena: Node3D = load("res://scenes/buildings/%s.tscn" % tipo).instantiate()
			add_child(cena)
			cena.global_position = Vector3(0, 600, 0)
			var solo := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(200, 1, 200)
			cs.shape = bx
			solo.add_child(cs)
			add_child(solo)
			solo.global_position = Vector3(0, 599.5, 0)
			for i in 3:
				await get_tree().physics_frame
			for v: Dictionary in cena.dados.vaos:
				if v.porta:
					continue
				var nv: Vector3 = v.normal
				_janela("local_" + tipo, Transform3D(Basis(Vector3.UP.cross(nv), Vector3.UP, nv), cena.to_global(v.pe) + Vector3.UP * v.altura * 0.5), Vector2(v.largura, v.altura))
			cena.queue_free()
			solo.queue_free()
			await get_tree().physics_frame
	var vids: Dictionary = m.island._content.construcoes.vidracas
	for t in (vids if so in ["", "vidro"] else {}):
		var v: Vidracas = vids[t]
		for i in v.quantos():
			var tam: Vector2 = v._tam[i]
			cont += 1
			if cont % int(parte[1]) != int(parte[0]) % int(parte[1]):
				continue
			_janela("vidro", v._xf[i], tam)
	print("VIDROS total por resultado (cada lado conta 1):")
	var chs := tot.keys()
	chs.sort()
	for c in chs:
		print("  ", c, ": ", tot[c])
	if "--real" in OS.get_cmdline_user_args():
		await _pular_de_verdade()
	print("VIDROS_FIM")
	get_tree().quit()

func _raio(a: Vector3, b: Vector3) -> Dictionary:
	return esp.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, Actor.LAYER_WORLD))

func _soma(tipo: String, r: String) -> void:
	tot[tipo + " " + r] = tot.get(tipo + " " + r, 0) + 1

## Colisão fina (caixilhos, soleiras, telhados) dos ladrilhos em volta, como no jogo.
var _finas := {}
func _fina(c: Vector3) -> void:
	var quer := {}
	for dx: float in [-60.0, 0.0, 60.0]:
		for dz: float in [-60.0, 0.0, 60.0]:
			quer[Vector2i(int((c.x + dx + 1500.0) / 125.0), int((c.z + dz + 1500.0) / 125.0))] = true
	for t in _finas.keys():
		if not quer.has(t):
			if _finas[t] != null:
				_finas[t].free()
			_finas.erase(t)
	for t: Vector2i in quer:
		if _finas.has(t):
			continue
		_finas[t] = null
		var arq := YamatoMap.DIR + "colisao/s_%02d_%02d.res" % [t.x, t.y]
		if ResourceLoader.exists(arq):
			var b := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = load(arq)
			b.add_child(cs)
			add_child(b)
			_finas[t] = b

func _janela(tipo: String, xf: Transform3D, tam: Vector2) -> void:
	if not tipo.begins_with("local_"):
		_fina(xf.origin)
	var c := xf.origin
	var n := Vector3(xf.basis.z.x, 0, xf.basis.z.z)
	if n.length() < 0.9:
		_soma(tipo, "teto_de_vidro")
		return
	n = n.normalized()
	var ax := Vector3.UP.cross(n)
	# aberta de verdade? (atrás de algumas vitrines pintadas há parede)
	var aberta := false
	for x: float in [0.0, -0.3, 0.3]:
		var q := c + ax * tam.x * x
		if _raio(q + n * 0.6, q - n * 0.6).is_empty() and _raio(q - n * 0.6, q + n * 0.6).is_empty():
			aberta = true
	if not aberta:
		_soma(tipo, "FECHADA (parede atrás)")
		return
	if tam.y < 0.95 or tam.x < 0.6:
		_soma(tipo, "pequena")
	for lado: float in [1.0, -1.0]:
		var nn := n * lado
		var fora := c + nn * 0.85
		var ch := _raio(fora, fora + Vector3.DOWN * 40.0)
		var sill := c.y - tam.y * 0.5
		if ch.is_empty() or sill - ch.position.y > 3.6:
			_soma(tipo, "lado sem chão perto (andar alto)")
			continue
		var pe: float = ch.position.y
		var h := sill - pe
		if h < 0.45:
			_soma(tipo, "porta/vitrine rente ao chão")
			continue
		var motivo := ""
		var ok := false
		var ok_auto := false
		for x: float in [0.0, -0.25, 0.25, -0.12, 0.12, -0.38, 0.38]:
			for dist: float in [0.75, 0.5, 1.0]:
				var pos := c + ax * tam.x * x + nn * dist
				# em cima de uma caixa/sacada encostada na janela também vale
				var cx := _raio(Vector3(pos.x, sill + 0.3, pos.z), Vector3(pos.x, pe - 0.5, pos.z))
				p.global_position = Vector3(pos.x, (cx.position.y if cx else pe) + 0.01, pos.z)
				p.yaw = atan2(nn.x, nn.z)
				p.rotation.y = p.yaw
				p.velocity = Vector3.ZERO
				if not p._livre(p.global_position, 1.2, 0.3):
					if motivo == "":
						motivo = "sem_lugar_para_ficar"
					continue
				if p._tentar_pular_obstaculo(true) and absf(p._vault_apoio.y - sill) < 0.45:
					ok = true
					p.velocity = -nn * p.movement.run_speed
					p.input.move = Vector2(0, 1)
					for a: float in [Actor.VAULT_CINTURA_ALTA, Actor.VAULT_CINTURA_BAIXA]:
						ok_auto = ok_auto or p._tentar_pular_obstaculo(true, a)
				elif motivo == "" or motivo == "sem_lugar_para_ficar":
					motivo = p._vault_motivo if p._vault_motivo != "" else "outro_obstaculo %.1f" % (p._vault_apoio.y - sill)
				if ok:
					break
			if ok:
				break
		if ok:
			var rk := "%s %.1fx%.1f %.1f" % [tipo, tam.x, tam.y, h]
			if not reais.has(rk) and not tipo.begins_with("local_"):
				reais[rk] = [p.global_position, p.yaw, c, nn]
			_soma(tipo, "PASSA" if ok_auto or h > 2.1 else "PASSA só com o botão")
		else:
			_soma(tipo, "FALHA " + motivo)
			if det:
				var ch2 := "%s %.2fx%.2f %.1f %s" % [tipo, tam.x, tam.y, h, motivo]
				exemplos[ch2] = exemplos.get(ch2, 0) + 1
				if exemplos[ch2] == 1:
					var linha := ""
					for alt in range(1, 16):
						var o := Vector3(c.x, pe + alt * 0.25, c.z)
						var hh := esp.intersect_ray(PhysicsRayQueryParameters3D.create(o + nn * 1.5, o - nn * 1.5, Actor.MASCARA_MOVER))
						linha += " %.2f:%s" % [alt * 0.25, "-" if hh.is_empty() else ("%+.2f%s" % [(hh.position - c).dot(nn), "v" if hh.collider is Vidracas else ""])]
					print("PERFIL ", ch2, linha)
				print("FALHA ", tipo, " ", c.snapped(Vector3.ONE * 0.01), " n=", nn.snapped(Vector3.ONE * 0.01), " tam=%.2fx%.2f peitoril=%.2f " % [tam.x, tam.y, h], motivo)

func _pular_de_verdade() -> void:
	var ruins := 0
	p.process_mode = Node.PROCESS_MODE_INHERIT
	var ultimo := Vector3.INF
	for rk: String in reais:
		var e: Array = reais[rk]
		var pos: Vector3 = e[0]
		p.health = p.max_health
		if ultimo.distance_to(pos) > 40.0:
			_fina(pos)
			for i in 2:
				await get_tree().physics_frame
		ultimo = pos
		p.input.move = Vector2.ZERO
		p.velocity = Vector3.ZERO
		p.yaw = e[1]
		p.rotation.y = p.yaw
		p.global_position = pos
		p.reset_physics_interpolation()
		await get_tree().physics_frame
		await get_tree().physics_frame
		if p.global_position.distance_to(pos) > 0.15:
			print("   (empurrado ", (p.global_position - pos).snapped(Vector3.ONE * 0.01), ")")
		if not p.is_vaulting() and not p._tentar_pular_obstaculo():
			ruins += 1
			var vel := p.velocity
			var mot := p._vault_motivo
			var andou := p.global_position - pos
			p.velocity = Vector3.ZERO
			var r2 := p._tentar_pular_obstaculo(true)
			p.global_position = pos
			var r3 := p._tentar_pular_obstaculo(true)
			print("REAL não pulou: ", rk, " ", mot, " vel=", vel, " andou=", andou, " parado:", r2, " na posição:", r3, " yaw ", p.yaw - e[1], " chao=", p.is_on_floor(), " c=", c_txt(e[2]), " n=", e[3])
			continue
		var k := 0
		while p.is_vaulting() and k < 200:
			await get_tree().physics_frame
			k += 1
		for i in 20:
			await get_tree().physics_frame
		var lado: float = (p.global_position - (e[2] as Vector3)).dot(e[3])
		var livre := p._livre(p.global_position + Vector3.UP * 0.05, p.movement.crouch_height, p.movement.capsule_radius * 0.8)
		if lado > -0.05 or not livre:
			ruins += 1
			print("REAL ruim: ", rk, " lado=%.2f livre=%s em " % [lado, livre], p.global_position.snapped(Vector3.ONE * 0.1), " subir=", p._vault_subir)
	print("REAL_FIM janelas=%d ruins=%d" % [reais.size(), ruins])

func c_txt(v: Vector3) -> String:
	return str(v.snapped(Vector3.ONE * 0.01))
