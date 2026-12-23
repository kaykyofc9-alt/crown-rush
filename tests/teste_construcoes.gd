extends Node3D
## Validação sobre o mundo físico do Jolt. As posições da planta são locais.
var falhas := 0
var espaco: PhysicsDirectSpaceState3D
var consulta := PhysicsShapeQueryParameters3D.new()
var raio := PhysicsRayQueryParameters3D.new()
var capsula := CapsuleShape3D.new()
var atual := ""
const U := Vector3.UP
const PASSO := 0.45

func _ok(condicao: bool, msg: String) -> void:
	if not condicao:
		falhas += 1
		print("FALHA ",atual," ",msg)

func _ready() -> void:
	espaco = get_world_3d().direct_space_state
	consulta.shape = capsula
	consulta.collision_mask = 1
	capsula.radius = 0.35
	raio.collision_mask = 1
	raio.hit_from_inside = true
	# Terreno de teste sob a entrada da muralha.
	var solo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var terreno := BoxShape3D.new()
	terreno.size = Vector3(100,0.5,100)
	cs.shape = terreno
	solo.position.y = -0.25
	solo.add_child(cs)
	add_child(solo)
	for nome in ["biblioteca","escola","castelo","hospital","hotel","delegacia","bombeiros","prefeitura","residencial","residencial_grande","arranha_ceu","casa_sunset"]:
		atual = nome
		var cena: Node3D = load("res://scenes/buildings/%s.tscn" % nome).instantiate()
		add_child(cena)
		# As medidas de planta (vãos, rampas, pé-direito) valem para a colisão de caixas.
		# A colisão fiel ao visual (degraus reais, acabamento do piso ~3 cm acima da soleira)
		# fica de fora aqui: andar de verdade por portas e escadas com ela é conferido em
		# teste_construcoes_mapa (bots sobem aos andares e saem de todas as construções).
		var corpo: StaticBody3D = cena.get_node("Construcao/Fisica")
		if ResourceLoader.exists("res://maps/yamato/colisao/local_%s.res" % nome):
			var donos := corpo.get_shape_owners()
			corpo.remove_shape_owner(donos[donos.size() - 1])
		await get_tree().physics_frame
		await get_tree().physics_frame
		_validar(cena)
		cena.free()
	# Aguarda a entrega da síntese assíncrona antes de liberar o autoload.
	var limite := Time.get_ticks_msec()+5000
	while Sfx.stream("espalhar") == null and Time.get_ticks_msec()<limite:
		await get_tree().process_frame
	print("CONSTRUCOES_FIM falhas=%d" % falhas)
	get_tree().quit(0 if falhas==0 else 1)

func _livre(p: Vector3, altura: float) -> bool:
	capsula.height = altura
	consulta.transform = Transform3D(Basis.IDENTITY,p+U*(altura*0.5+0.015))
	return espaco.intersect_shape(consulta,1).is_empty()

func _raio(a: Vector3, b: Vector3) -> Dictionary:
	raio.from = a
	raio.to = b
	return espaco.intersect_ray(raio)

func _piso(p: Vector3) -> bool:
	var hit := _raio(p+U*0.16,p-U*0.12)
	return not hit.is_empty() and hit.normal.y > 0.98 and absf(hit.position.y-p.y)<0.04

func _validar(cena: Node3D) -> void:
	var d: Dictionary = cena.dados
	var portas := 0
	var erros := falhas
	if d.has("meia_planta"):
		_ok(d.vaos.filter(func(v): return v.porta and v.pe.y == 0 and absf(v.pe.z) == d.meia_planta.y).size() >= 2,"entradas externas")
	_ok(not d.vaos.is_empty() and not d.loot.is_empty() and not d.cobertura.is_empty(),"planta incompleta")
	for abertura in d.vaos:
		var p: Vector3 = abertura.pe
		var n: Vector3 = abertura.normal
		var porta: bool = abertura.porta
		portas += int(porta)
		var nome := ("porta " if porta else "janela ")+str(p)
		var h := 2.3 if porta else 1.4
		var w := 1.3 if porta else 1.2
		_ok(abertura.altura >= h and abertura.largura >= w,nome+" dimensões")
		var livre := true
		for j in range(-4,5):
			var q := p+n*(j*0.2)
			if not _livre(q,1.85 if porta else 1.29):
				livre = false
				break
		_ok(livre,nome+" passagem bloqueada perto de "+str(p+n*0.8))
		for s: float in [-1.0,1.0]:
			var lado := p+n.cross(U)*s*(w*0.5-0.013)
			_ok(_raio(lado+U*0.03,lado+U*(h-0.01)).is_empty(),nome+" vão mínimo obstruído")
		if not porta:
			var peitoril := _raio(p+U*0.15,p-U*0.25)
			_ok(peitoril and absf(peitoril.position.y-p.y)<0.025,nome+" sem peitoril")
	_ok(portas>=2,"faltam entradas")
	for grupo in ["loot_construcao","cobertura_construcao"]:
		var pontos := get_tree().get_nodes_in_group(grupo)
		_ok(pontos.size()==(d.loot.size() if grupo=="loot_construcao" else d.cobertura.size()),grupo+" marcadores")
		for marcador in pontos:
			var p: Vector3 = marcador.global_position
			_ok(_piso(p) and _livre(p,1.8),grupo+" sem piso ou obstruído em "+str(p))
	if d.has("meia_planta"):
		for p: Vector3 in d.loot:
			var municao := p + Vector3.BACK*0.75
			_ok(_piso(municao) and _livre(municao,0.8),"munição obstruída "+str(municao))
	var chegadas := [0.0]
	for e in d.escadas:
		_validar_lance(e)
		var inicio: Vector3 = e.a
		var fim: Vector3 = e.fim
		_ok(chegadas.any(func(y): return is_equal_approx(y,inicio.y)),"lance isolado em "+str(inicio))
		chegadas.append(fim.y)
	for p: Vector3 in d.andares:
		_ok(chegadas.any(func(y): return is_equal_approx(y,p.y)),"andar sem escada "+str(p))
		_ok(_piso(p) and _raio(p+U*0.04,p+U*2.6).is_empty(),"pé-direito ou piso "+str(p))
		_conectar(p,d)
	_contar(cena)
	print("  portas=%d janelas=%d andares=%d lances=%d loot=%d coberturas=%d falhas=%d" %
		[portas,d.vaos.size()-portas,d.andares.size(),d.escadas.size(),d.loot.size(),d.cobertura.size(),falhas-erros])

func _validar_lance(e: Dictionary) -> void:
	var a: Vector3 = e.a
	var fim: Vector3 = e.fim
	var dir := (fim-a).normalized()
	var lateral := dir.cross(U).normalized()
	_ok(e.largura>=1.4 and (fim.y-a.y)/e.n<=0.3,"degraus fora da medida em "+str(a))
	for s: float in [-0.34,0,0.34]:
		var anterior := a.y
		for i in e.n*2+1:
			var p := a.lerp(fim,float(i)/(e.n*2))+lateral*s
			# Na quina exata, Jolt pode retornar a normal lateral da laje.
			# Amostra o patamar 6 cm além e a rampa 6 cm antes da junção.
			if i == 0 or i == e.n*2:
				var sentido := 1.0 if i==0 else -1.0
				var dentro := p+dir*sentido*0.06
				var borda := _raio(dentro+U*0.25,dentro-U*0.16)
				_ok(borda and borda.normal.y>0.71 and absf(borda.position.y-dentro.y)<0.045,"fim de rampa "+str(dentro))
				p -= Vector3(dir.x,0,dir.z).normalized()*sentido*0.06
			var hit := _raio(p+U*0.4,p-U*0.18)
			if hit.is_empty() or hit.normal.y < 0.71 or absf(hit.position.y-p.y)>0.065 or absf(hit.position.y-anterior)>0.35:
				_ok(false,"rampa descontínua em "+str(p)+" anterior="+str(anterior)+" acerto="+str(hit))
				break
			anterior = hit.position.y
			# Folga da base arredondada ao acompanhar a inclinação.
			if not _livre(p+U*0.09,1.82):
				_ok(false,"escada obstruída em "+str(p))
				break

## Percorre o chão em volta da caixa da escada. Também detecta patamares
## fechados por divisórias mesmo quando a inclinação da rampa está correta.
func _conectar(origem: Vector3, d: Dictionary) -> void:
	var alvos: Array[Vector3] = []
	for e in d.escadas:
		var frente := Vector3(e.fim.x-e.a.x,0,e.fim.z-e.a.z).normalized()
		if is_equal_approx(e.a.y,origem.y):
			alvos.append(e.a-frente*0.64)
		if is_equal_approx(e.fim.y,origem.y):
			alvos.append(e.fim+frente*0.64)
	for p: Vector3 in d.loot:
		if is_equal_approx(p.y,origem.y):
			alvos.append(p)
	for p in alvos:
		_ok(_livre(p,1.8) and _piso(p),"patamar ou loot inacessível "+str(p))
	var fila: Array[Vector2i] = [Vector2i.ZERO]
	var vistos := {Vector2i.ZERO:true}
	var i := 0
	while i<fila.size() and not alvos.is_empty():
		var cel := fila[i]
		i += 1
		var p := origem+Vector3(cel.x,0,cel.y)*PASSO
		for k in range(alvos.size()-1,-1,-1):
			if alvos[k].distance_to(p)<0.46:
				alvos.remove_at(k)
		for deslocamento: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var vizinho := cel+deslocamento
			if vistos.has(vizinho):
				continue
			vistos[vizinho] = true
			var q := origem+Vector3(vizinho.x,0,vizinho.y)*PASSO
			if absf(q.x)>14 or absf(q.z)>16 or not _piso(q) or not _livre(q,1.8):
				continue
			_ok(_raio(q+U*1.82,q+U*2.6).is_empty(),"pé-direito baixo "+str(q))
			fila.append(vizinho)
	_ok(alvos.is_empty(),"pontos desconectados do andar "+str(alvos))

func _contar(cena: Node3D) -> void:
	var simples := cena.find_children("*","MeshInstance3D",true,false)
	var multiplas := cena.find_children("*","MultiMeshInstance3D",true,false)
	var perto := 0
	var longe := 0
	var tris := 0
	var tris_longe := 0
	for mi in simples+multiplas:
		var multi := mi is MultiMeshInstance3D
		var m: ArrayMesh = mi.multimesh.mesh if multi else mi.mesh
		var quantidade: int = mi.multimesh.instance_count if multi else 1
		for s in m.get_surface_count():
			var indices := m.surface_get_array_index_len(s)
			var triangulos := (indices if indices>0 else m.surface_get_array_len(s))*quantidade/3
			if mi.visible:
				perto += 1
				tris += triangulos
			if mi.name == "Panorama" or (not cena.dados.has("meia_planta") and mi.visibility_range_end == 0):
				longe += 1
				tris_longe += triangulos
	if cena.dados.has("meia_planta"):
		_ok(tris_longe < 600,"panorama pesado")
	var corpo: StaticBody3D = cena.get_node("Construcao/Fisica")
	var formas := 0
	for dono in corpo.get_shape_owners():
		formas += corpo.shape_owner_get_shape_count(dono)
	_ok(perto<=25 and longe<=2 and longe>0,"orçamento de superfícies")
	print("%s MeshInstance3D=%d MultiMeshInstance3D=%d superficies=%d longe=%d triangulos=%d longe=%d colisores=%d" %
		[atual,simples.size(),multiplas.size(),perto,longe,tris,tris_longe,formas])
