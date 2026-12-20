extends RefCounted
## Vale Sakura. A origem fica no solo, no centro da formação.
const MS = preload("res://scripts/yamato/kit/materiais_kit.gd")
static var _cache: Dictionary = {}

# Contornos em XZ, em ordem horária vistos de cima. As arestas curtas são
# cortes de canto. Cada bloco tem uma planta, um deslocamento e um caimento.
const PLANTAS := [
	[Vector2(-.94,-.48), Vector2(-.54,-.91), Vector2(.58,-.82), Vector2(.99,-.28),
	 Vector2(.89,.49), Vector2(.52,.87), Vector2(-.67,.73), Vector2(-1,.31)],
	[Vector2(-.93,-.64), Vector2(.08,-.96), Vector2(.74,-.7), Vector2(.95,.14),
	 Vector2(.65,.72), Vector2(-.21,.94), Vector2(-.81,.55), Vector2(-1,-.19)],
	[Vector2(-.86,-.31), Vector2(-.58,-.85), Vector2(.39,-.95), Vector2(.96,-.58),
	 Vector2(1,.37), Vector2(.25,.91), Vector2(-.51,.79), Vector2(-.97,.43)]
]
const DERIVA := [Vector2(-.14,.02), Vector2(.17,-.09), Vector2(-.06,-.14)]
const QUEDA := [Vector2(-.11,-.08), Vector2(.14,-.12), Vector2(-.23,-.13)]
# tons escurecidos na integracao: com a luz do mapa as pedras ficavam quase brancas
const TONS := [Color("686c75"), Color("726e70"), Color("5d6670")]

static func malhas(tamanho: String, v: int) -> Dictionary:
	v = posmod(v, 3)
	var chave := "%s_%d" % [tamanho, v]
	if _cache.has(chave):
		return _cache[chave]
	var perto := _montar(chave, true)
	var caixa := perto.get_aabb()
	# Cilindro aproximado pelo diâmetro médio da planta, descontando os cantos.
	var raio := (caixa.size.x + caixa.size.z) * .225
	var dados := {"perto": perto, "longe": _montar(chave, false), "raio": raio, "altura": caixa.end.y}
	_cache[chave] = dados
	return dados

static func _montar(chave: String, perto: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Centro XZ, semilargura/altura/semiprofundidade, giro, planta e pétalas.
	# Uma contagem positiva também assinala a presença de musgo.
	match chave:
		"pequena_0":
			_bloco(st, perto, Vector2.ZERO, Vector3(.43,.34,.36), -.18, 0, 8)
		"pequena_1":
			_bloco(st, perto, Vector2.ZERO, Vector3(.36,.53,.32), .27, 1, 0)
		"pequena_2":
			_bloco(st, perto, Vector2.ZERO, Vector3(.49,.27,.39), .14, 2, 10)
		"media_0":
			_bloco(st, perto, Vector2(-.22,-.08), Vector3(.94,1.26,.86), .15, 1, 16)
			_bloco(st, perto, Vector2(.68,.32), Vector3(.53,.52,.56), -.29, 2, 0)
		"media_1":
			_bloco(st, perto, Vector2.ZERO, Vector3(1.2,.95,.94), -.38, 2, 0)
		"media_2":
			_bloco(st, perto, Vector2(-.27,.19), Vector3(.71,.87,.71), .42, 0, 12)
			_bloco(st, perto, Vector2(.39,-.25), Vector3(.62,1.58,.68), -.16, 1, 9)
		"grande_0":
			_bloco(st, perto, Vector2(-.77,-.37), Vector3(2.14,3.28,1.94), -.14, 0, 34)
			_bloco(st, perto, Vector2(1.55,.24), Vector3(1.53,1.94,1.63), .34, 2, 15)
			_bloco(st, perto, Vector2(-.36,1.44), Vector3(1.19,.82,1.01), -.42, 1, 0)
		"grande_1":
			_bloco(st, perto, Vector2(.36,-.15), Vector3(2.02,4.79,1.94), .23, 1, 0)
			_bloco(st, perto, Vector2(-1.52,.57), Vector3(1.06,2.45,1.32), -.21, 0, 23)
			_bloco(st, perto, Vector2(1.44,1.03), Vector3(.94,1.29,1.06), -.74, 2, 0)
		"grande_2":
			_bloco(st, perto, Vector2(.65,-.43), Vector3(2.67,2.57,2.06), -.11, 2, 44)
			_bloco(st, perto, Vector2(-1.99,.32), Vector3(1.37,1.46,1.71), .43, 1, 19)
			_bloco(st, perto, Vector2(1.67,1.28), Vector3(1.3,.68,.91), .18, 0, 0)
	return _fechar(st)

static func _fechar(st: SurfaceTool) -> ArrayMesh:
	st.index()
	var m := st.commit()
	m.surface_set_name(0, "fosco")
	return MS.aplicar(m)

# O Godot usa a ordem horária para a face visível. Não suavizar as quinas.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, cor: Color) -> void:
	if a == b or b == c or c == a:
		return # Fim de uma fratura, onde os dois contornos coincidem.
	var normal := (c-a).cross(b-a).normalized()
	st.set_normal(normal)
	st.set_color(cor)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _faixa(st: SurfaceTool, baixo: PackedVector3Array, alto: PackedVector3Array, cor: Color, tipo: int) -> void:
	for i: int in baixo.size():
		var j := (i+1) % baixo.size()
		var tom := cor.lightened(.035 * sin(i*4.1 + tipo))
		_tri(st, baixo[i], baixo[j], alto[j], tom)
		_tri(st, baixo[i], alto[j], alto[i], tom)

static func _tampa(st: SurfaceTool, pontos: PackedVector3Array, cor: Color, base: bool) -> void:
	# O topo pode ter uma quina reentrante. Partir do centro mantém as
	# diagonais dentro do contorno também nesses blocos.
	var centro := Vector3.ZERO
	for p: Vector3 in pontos:
		centro += p
	centro /= float(pontos.size())
	for i: int in pontos.size():
		var j := (i+1) % pontos.size()
		if base:
			_tri(st, centro, pontos[j], pontos[i], cor)
		else:
			_tri(st, centro, pontos[i], pontos[j], cor)

static func _bloco(st: SurfaceTool, perto: bool, centro: Vector2, escala: Vector3, giro: float, tipo: int, petalas: int) -> void:
	var tr := Transform3D(Basis(Vector3.UP, giro) * Basis.from_scale(escala), Vector3(centro.x,0,centro.y))
	var cor: Color = TONS[tipo]
	var queda: Vector2 = QUEDA[tipo]
	var deriva: Vector2 = DERIVA[tipo]
	var pe := PackedVector3Array()
	var saia := PackedVector3Array()
	var borda := PackedVector3Array()
	var fenda := PackedVector3Array()
	var labio := PackedVector3Array()
	var ombro := PackedVector3Array()
	var topo := PackedVector3Array()
	for i: int in 8:
		var p: Vector2 = PLANTAS[tipo][i]
		var corte := sin(2.4*i + 1.3*tipo)
		var q := p * (.695 + .13*corte) + deriva
		var h := 1.0 + q.dot(queda)
		var u := p * (.94 + .045*cos(i*3.5)) + deriva*.76
		var altura := h - .21 - .117*corte
		pe.append(tr * Vector3(p.x*.93,-.075,p.y*.93))
		ombro.append(tr * Vector3(u.x,altura,u.y))
		topo.append(tr * Vector3(q.x,h,q.y))
		if perto:
			# A fratura se abre de um lado e quase some do outro.
			var k := maxf(0, .31 + .69*cos(i*PI*.25 + tipo*2.5 + 1.6))
			var y := altura*(.42+.09*tipo) + .058*sin(i*1.5+tipo)
			var b := p.lerp(u,.41) * (1.0 + .062*cos(2.1*i+tipo))
			var r := b * (1.0 - .145*k)
			var l := b * (1.0 + .046*k)
			saia.append(tr * Vector3(p.x,.12+.045*corte,p.y))
			borda.append(tr * Vector3(b.x,y-.042*k,b.y))
			fenda.append(tr * Vector3(r.x,y,r.y))
			labio.append(tr * Vector3(l.x,y+.054*k,l.y))
	_tampa(st, pe, cor.darkened(.32), true)
	if perto:
		_faixa(st, pe, saia, cor.darkened(.28), tipo)
		_faixa(st, saia, borda, cor.darkened(.115), tipo)
		_faixa(st, borda, fenda, cor.darkened(.21), tipo)
		_faixa(st, fenda, labio, cor.darkened(.32), tipo)
		_faixa(st, labio, ombro, cor, tipo)
	else:
		_faixa(st, pe, ombro, cor.darkened(.065), tipo)
	_faixa(st, ombro, topo, cor.lightened(.105), tipo)
	var clara := cor.lightened(.125)
	if petalas == 0:
		_tampa(st, topo, clara, false)
	elif perto:
		_musgo(st, tr, topo, clara, tipo, petalas)
	else:
		_tampa(st, topo, clara.lerp(Color("86a64e"), .6), false)

static func _musgo(st: SurfaceTool, tr: Transform3D, topo: PackedVector3Array, pedra: Color, tipo: int, n: int) -> void:
	# Recorte no próprio plano do topo, sem sobreposição de superfícies.
	var queda: Vector2 = QUEDA[tipo]
	var meio: Vector2 = DERIVA[tipo] + Vector2(-.18,.09).rotated(tipo*2.3)
	var centro := tr * Vector3(meio.x, 1.0+meio.dot(queda), meio.y)
	var limite := PackedVector3Array()
	var miolo := PackedVector3Array()
	for i: int in topo.size():
		var f := clampf(.79 + .19*sin(3.6*i+tipo) + .23*cos(i*.79+tipo*2.3+1.3), .35, .997)
		limite.append(centro.lerp(topo[i], f))
		miolo.append(centro.lerp(topo[i], f-.13-.085*cos(i*2.7)) + Vector3.UP*.009)
	# A borda avança em pequenos tufos, com espessura irregular. Cada
	# recorte é compartilhado pela pedra e pelo musgo, sem frestas.
	for i: int in topo.size():
		var j := (i+1) % topo.size()
		var f := .46+.18*sin(i*2.1)
		var tufo := limite[i].lerp(limite[j],f).lerp(topo[i].lerp(topo[j],f), .35+.31*cos(i*3.5))
		var verde := Color("6a8a3e").lightened(.065*sin(i*2.7))
		_tri(st, topo[i], topo[j], tufo, pedra)
		_tri(st, topo[j], limite[j], tufo, pedra)
		_tri(st, topo[i], tufo, limite[i], pedra)
		_tri(st, limite[i], tufo, miolo[i], verde.darkened(.12))
		_tri(st, tufo, limite[j], miolo[j], verde.darkened(.09))
		_tri(st, miolo[i], tufo, miolo[j], verde)
		_tri(st, centro+Vector3.UP*.009, miolo[i], miolo[j], verde.lightened(.045))
	# Pétalas fendidas, inclinadas conforme o plano da rocha.
	var rng := RandomNumberGenerator.new()
	rng.seed = 831 + n*17 + tipo
	var normal := (topo[2]-topo[0]).cross(topo[1]-topo[0]).normalized()
	var eixo := normal.cross(Vector3.FORWARD).normalized()
	var raio := minf(tr.basis.x.length(), tr.basis.z.length())
	for i: int in n:
		var j := rng.randi_range(0,7)
		var ponta := miolo[j].lerp(miolo[(j+1)%8],rng.randf())
		var distancia := sqrt(rng.randf_range(.04,.97))
		var p := (centro+Vector3.UP*.009).lerp(ponta,distancia) + normal*(.002+i*.00018)
		var a := eixo.rotated(normal,rng.randf()*TAU) * minf(.095,raio*.118) * rng.randf_range(.68,1.18)
		var b := normal.cross(a)*.62
		var rosa := Color("dc497d").lerp(Color("f899b7"),rng.randf())
		var raiz := p-a
		_tri(st, raiz, p+b, p+a*.89+b*.37, rosa)
		_tri(st, raiz, p+a*.89+b*.37, p+a*.62, rosa)
		_tri(st, raiz, p+a*.62, p+a*.89-b*.37, rosa)
		_tri(st, raiz, p+a*.89-b*.37, p-b, rosa)
