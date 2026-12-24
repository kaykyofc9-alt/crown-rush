class_name Carros
extends Node3D
## Carros parados nas ruas (posições geradas em tools/yamato/gerar_construcoes.gd).
## Cada carro é um corpo próprio com vida: a picareta amassa e destrói.

const VIDA := 320.0
const ALCANCE := 320.0

static var _malhas := {}
var _por_numero: Array[StaticBody3D] = []
var _carros := {}      # StaticBody3D -> {"mi": MeshInstance3D, "vida": float, "cor": Color}

func setup(dados: PackedFloat32Array) -> void:
	var forma := BoxShape3D.new()
	forma.size = Vector3(1.85, 1.5, 4.25)
	for i in range(0, dados.size(), 7):
		var cor := Color(dados[i + 4], dados[i + 5], dados[i + 6])
		var xf := Transform3D(Basis(Vector3.UP, dados[i + 3]), Vector3(dados[i], dados[i + 1], dados[i + 2]))
		var corpo := StaticBody3D.new()
		corpo.collision_layer = 1
		corpo.transform = xf
		add_child(corpo)
		var cs := CollisionShape3D.new()
		cs.shape = forma
		cs.position = Vector3(0, 0.78, 0)
		corpo.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = malha(cor)
		mi.material_override = LootPickup.material_item()
		mi.visibility_range_end = ALCANCE
		corpo.add_child(mi)
		_carros[corpo] = {"mi": mi, "vida": VIDA, "cor": cor, "n": i / 7}
		_por_numero.append(corpo)

## Online: o servidor avisou que este acabou.
func destruir(n: int) -> Dictionary:
	if n < 0 or n >= _por_numero.size() or not is_instance_valid(_por_numero[n]) or not _carros.has(_por_numero[n]):
		return {}
	var ver := CenarioRede.so_ver
	CenarioRede.so_ver = false
	var r := golpear(_por_numero[n], VIDA * 2.0)
	CenarioRede.so_ver = ver
	return r

func consultar(collider: Object) -> Dictionary:
	if not _carros.has(collider):
		return {}
	return {"vida": float(_carros[collider].vida), "total": VIDA, "nome": "Carro"}

## Golpe de picareta. Devolve o que aconteceu (vazio se não é um carro).
func golpear(collider: Object, dano: float) -> Dictionary:
	if not _carros.has(collider):
		return {}
	var c: Dictionary = _carros[collider]
	c.vida -= dano
	if CenarioRede.so_ver:
		c.vida = maxf(c.vida, 1.0)
	var mi: MeshInstance3D = c.mi
	var corpo := collider as StaticBody3D
	if c.vida <= 0.0:
		_carros.erase(collider)
		CenarioRede.contar(["c", c.n])
		var pos := corpo.global_position + Vector3(0, 0.8, 0)
		# amassa e some
		var tw := corpo.create_tween()
		tw.tween_property(mi, "scale", Vector3(1.15, 0.35, 1.05), 0.12)
		tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), 0.35).set_ease(Tween.EASE_IN)
		tw.tween_callback(corpo.queue_free)
		for cs in corpo.get_children():
			if cs is CollisionShape3D:
				cs.set_deferred("disabled", true)
		return {"material": "metal", "cor": c.cor, "destruido": true, "pos": pos, "frac": 0.0}
	# tranco: o carro pula um pouco e volta
	var tw2 := corpo.create_tween()
	var k: float = 1.0 - float(c.vida) / VIDA
	tw2.tween_property(mi, "scale", Vector3(1.04, 0.94 - k * 0.08, 1.02), 0.05)
	tw2.tween_property(mi, "scale", Vector3(1.0, 1.0 - k * 0.1, 1.0), 0.12)
	return {"material": "metal", "cor": c.cor, "destruido": false, "pos": corpo.global_position + Vector3(0, 0.8, 0), "frac": c.vida / VIDA}

## Malha do carro (uma só, cor por vértice), em cache por cor.
static func malha(cor: Color) -> ArrayMesh:
	var chave := cor.to_html()
	if _malhas.has(chave):
		return _malhas[chave]
	var j := LootPickup._Junta.new()
	var bx := func(c: Vector3, t: Vector3, cc: Color) -> void:
		var b := BoxMesh.new()
		b.size = t
		j.add(b, cc, Transform3D(Basis(), c))
	var vidro := Color(0.45, 0.62, 0.78)
	var escuro := Color(0.13, 0.13, 0.15)
	bx.call(Vector3(0, 0.6, 0), Vector3(1.8, 0.62, 4.2), cor)                     # carroceria
	bx.call(Vector3(0, 0.94, 1.35), Vector3(1.74, 0.08, 1.3), cor.darkened(0.05))   # capô
	bx.call(Vector3(0, 1.22, -0.3), Vector3(1.62, 0.56, 2.2), vidro)               # cabine (vidros)
	bx.call(Vector3(0, 1.52, -0.3), Vector3(1.64, 0.07, 2.1), cor)                 # teto
	for x in [-0.8, 0.8]:
		bx.call(Vector3(x, 1.22, -0.3), Vector3(0.06, 0.56, 0.12), cor)             # coluna central
	bx.call(Vector3(0, 0.38, 2.12), Vector3(1.86, 0.2, 0.12), escuro)              # para-choques
	bx.call(Vector3(0, 0.38, -2.12), Vector3(1.86, 0.2, 0.12), escuro)
	for x in [-0.65, 0.65]:
		bx.call(Vector3(x, 0.72, 2.11), Vector3(0.34, 0.14, 0.04), Color(1.0, 0.95, 0.7))   # faróis
		bx.call(Vector3(x, 0.72, -2.11), Vector3(0.34, 0.12, 0.04), Color(0.9, 0.12, 0.1))  # lanternas
	bx.call(Vector3(0, 0.62, 2.11), Vector3(0.7, 0.14, 0.03), escuro)              # grade
	for x in [-0.86, 0.86]:
		for z in [-1.35, 1.35]:
			var roda := CylinderMesh.new()
			roda.top_radius = 0.34
			roda.bottom_radius = 0.34
			roda.height = 0.26
			roda.radial_segments = 14
			j.add(roda, escuro, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, 0.34, z)))
			var calota := CylinderMesh.new()
			calota.top_radius = 0.17
			calota.bottom_radius = 0.17
			calota.height = 0.27
			calota.radial_segments = 10
			j.add(calota, Color(0.7, 0.72, 0.75), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, 0.34, z)))
	_malhas[chave] = j.st.commit()
	return _malhas[chave]
