extends RefCounted
## Grafo local e bidirecional. Os nós nas curvas mantêm a cápsula afastada
## dos corrimãos, estantes, pilares e carteiras. Só se consulta ao mudar de alvo.
var grafo := AStar3D.new()
var _ids := {}
var _externos := 0
var _meia_planta: Vector2
var _base: float
var _topo: float
var _frente: float
var _lado: float
var _fundo: float

func _trilha(pontos: Array) -> void:
	var anterior := -1
	for p: Vector3 in pontos:
		var chave := p.snapped(Vector3.ONE * 0.01)
		if not _ids.has(chave):
			var novo := grafo.get_available_point_id()
			grafo.add_point(novo, p)
			_ids[chave] = novo
		var id: int = _ids[chave]
		if anterior >= 0 and anterior != id and not grafo.are_points_connected(anterior, id):
			grafo.connect_points(anterior, id)
		anterior = id

func montar(tipo: String, dados: Dictionary) -> void:
	if dados.has("meia_planta"):
		_urbanas(dados)
		return
	_meia_planta = {"escola":Vector2(12,7), "biblioteca":Vector2(10,7), "castelo":Vector2(13,11)}[tipo]
	_base = dados.andares[0].y
	_topo = dados.andares[-1].y
	_frente = {"escola":20.5, "biblioteca":11.5, "castelo":17.0}[tipo]
	_lado = _meia_planta.x + 2.8
	_fundo = -_meia_planta.y - 2.8
	var entrada := Vector3(0, 0, _frente)
	for s: float in [-1, 1]:
		_trilha([entrada, Vector3(s*_lado,0,_frente), Vector3(s*_lado,0,0),
			Vector3(s*_lado,0,_fundo), Vector3(0,0,_fundo)])
	if tipo != "castelo":
		_trilha([entrada, Vector3(0,0,11), Vector3(0,0,9)])
	_externos = grafo.get_point_count()
	var corredor := 4.9 if tipo == "castelo" else 4.5
	if tipo == "castelo":
		_trilha([entrada, Vector3(0,0,15), Vector3(0,_base,11), Vector3(0,_base,8),
			Vector3(0,_base,corredor)])
	else:
		_trilha([Vector3(0,0,9), Vector3(0,0,corredor)])
	for e in dados.escadas:
		var a: Vector3 = e.a
		var b: Vector3 = e.fim
		if a.y < _base:
			continue # escadaria externa do castelo
		var pe := Vector3(a.x,a.y,corredor)
		var topo := Vector3(b.x,b.y,-corredor)
		_trilha([Vector3(0,a.y,corredor), pe, a, a.lerp(b,0.5), b, topo])
		if tipo == "escola":
			# A divisória entre as salas e a escada só termina no corredor sul.
			_trilha([topo, Vector3(6.9,b.y,-corredor), Vector3(6.9,b.y,corredor), Vector3(0,b.y,corredor)])
		else:
			_trilha([topo, Vector3(0,b.y,-corredor)])
	# Conectar cada desvio ao eixo central nos dois sentidos, sem forçar
	# quem vem da escada a cruzar o andar inteiro e voltar.
	if tipo != "escola":
		for andar: Vector3 in dados.andares:
			var eixo := [Vector3(0,andar.y,-corredor), Vector3(0,andar.y,corredor)]
			for p: Vector3 in dados.loot:
				if is_equal_approx(p.y, andar.y) and absf(p.z) < corredor:
					eixo.append(Vector3(0,p.y,p.z))
			eixo.sort_custom(func(a,b): return a.z < b.z)
			_trilha(eixo)
	for p: Vector3 in dados.loot:
		var centro := Vector3(0,p.y,corredor)
		if tipo == "escola" and p.z < 2:
			var porta := -10.5 if p.x < 0 else -1.5
			_trilha([centro, Vector3(porta,p.y,corredor), Vector3(porta,p.y,1.2),
				Vector3(p.x,p.y,1.2), p])
		elif p.z >= corredor:
			_trilha([centro, p])
		else:
			_trilha([Vector3(0,p.y,p.z), p])

## Eixo de circulação entre as duas portas e acessos aos quartos.
## Nos pisos técnicos só existe o retorno lateral da escada.
func _urbanas(dados: Dictionary) -> void:
	_meia_planta = dados.meia_planta
	_topo = dados.andares[-1].y
	_lado = _meia_planta.x+2.8
	_frente = 11.5
	_fundo = -9.8
	for s: float in [-1,1]:
		_trilha([Vector3(0,0,9), Vector3(0,0,_frente), Vector3(s*_lado,0,_frente),
			Vector3(s*_lado,0,0), Vector3(s*_lado,0,_fundo), Vector3(0,0,_fundo)])
	_externos = grafo.get_point_count()
	_trilha([Vector3(0,0,9), Vector3(0,0,4.5)])
	_trilha([Vector3(0,0,_fundo), Vector3(0,0,-4.5)])
	for andar: Vector3 in dados.andares:
		var y := andar.y
		var frente := Vector3(andar.x,y,4.5)
		var fundo := Vector3(andar.x,y,-4.5)
		var escada: float = dados.escadas[0].a.x
		if andar.x > 0:
			_trilha([fundo,frente])
		else:
			var porta := Vector3(0,y,-3.5)
			_trilha([fundo,porta,frente])
			for p: Vector3 in dados.loot:
				if is_equal_approx(p.y,y) and p.x < 0:
					_trilha([porta,p])
		if y > 0:
			var retorno := [Vector3(escada,y,-4.5)]
			if andar.x == 0:
				retorno.append(Vector3(2.6,y,-4.5))
			retorno.append(fundo)
			_trilha(retorno)
		else:
			_trilha([fundo,Vector3(2.6,y,-4.5)])
		if y < _topo:
			_trilha([frente,Vector3(escada,y,4.5)])
	for e in dados.escadas:
		var a: Vector3 = e.a
		var b: Vector3 = e.fim
		_trilha([a+Vector3.BACK*1.5,a,a.lerp(b,0.5),b,b+Vector3.FORWARD*1.5])

func dentro(p: Vector3) -> bool:
	if p.y > _topo + 1.25:
		return false
	if _base > 0 and absf(p.x) <= 2.4 and p.z >= 11 and p.z <= 15.2:
		return true
	return absf(p.x) <= _meia_planta.x and absf(p.z) <= _meia_planta.y and p.y >= _base - 0.4

func _proximo(p: Vector3, interno: bool) -> int:
	var melhor := -1
	var custo := INF
	for i in range(_externos if interno else 0, grafo.get_point_count() if interno else _externos):
		var d := grafo.get_point_position(i) - p
		d.y *= 3.0
		var dist := d.length_squared()
		if dist < custo:
			custo = dist
			melhor = i
	return melhor

func caminho(inicio: Vector3, fim: Vector3, loot: bool) -> PackedVector3Array:
	var sai := dentro(inicio)
	var entra := loot and dentro(fim)
	if not sai and not entra:
		return PackedVector3Array()
	var de := _proximo(inicio, sai)
	var ate := _proximo(fim, entra)
	return grafo.get_point_path(de, ate)
