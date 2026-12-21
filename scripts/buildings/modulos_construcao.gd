@tool
class_name ModulosConstrucao
extends RefCounted
## Coordenadas locais em metros. +Z aponta para a fachada e Y=0 para o terreno.
## Um lote por distância e função. Só a estrutura permanente projeta sombra.
const U := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const ID := Basis.IDENTITY
const LADOS := [-1.0, 1.0]
const H := 3.6
const ESP := 0.22
const OSSO := Color("fff0cf")
const NOITE := Color("222941")
const TINTA := Color("374467")
const MEL := Color("ed9c50")
const CEDRO := Color("a55034")
const OURO := Color("ffbd3f")
const JADE := Color("14828b")
const GELO := Color("78fff1")
const LACA := Color("d63a36")
const PAPEL := Color("fff7df")
const PEDRA := Color("64738d")
const ROSA := Color("ff6984")
const CASCA := "Estrutura"
const FINO := "Acabamento"
const DENTRO := "Interior"
const BRILHO := "Letreiros"
const ALCANCE := 95.0
const MOBILIA := 48.0

static var _materiais := {}
static var _formas := {}
var _lotes := {}
var _copias := {}
var _modelo := ""
var lote := FINO
var formas: Array = []
var vaos: Array = []
var escadas: Array = []
var andares: Array[Vector3] = []
var loot: Array[Vector3] = []
var cobertura: Array[Vector3] = []

static func material(luminoso: bool) -> StandardMaterial3D:
	if not _materiais.has(luminoso):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.84
		if luminoso:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materiais[luminoso] = mat
	return _materiais[luminoso]

func superficie() -> SurfaceTool:
	var chave := lote if _modelo.is_empty() else _modelo
	if not _lotes.has(chave):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(material(lote == BRILHO))
		_lotes[chave] = st
	return _lotes[chave]

## O desenho, em torno da origem, só é executado para a primeira cópia.
func repetir(nome: String, p: Vector3, b: Basis, desenho: Callable) -> void:
	if not _copias.has(nome):
		_copias[nome] = {"interno": lote == DENTRO, "poses": []}
		_modelo = nome
		desenho.call()
		_modelo = ""
	_copias[nome].poses.append(Transform3D(b, p))

func finalizar() -> Dictionary:
	var malhas := {}
	for nome in _lotes:
		var st: SurfaceTool = _lotes[nome]
		st.index()
		var m := st.commit()
		if _copias.has(nome):
			var dados: Dictionary = _copias[nome]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m
			mm.instance_count = dados.poses.size()
			for i in mm.instance_count:
				mm.set_instance_transform(i, dados.poses[i])
			malhas[nome] = [mm, dados.interno]
		else:
			malhas[nome] = [m, nome == DENTRO]
	return {"malhas": malhas, "formas": formas, "vaos": vaos, "escadas": escadas,
		"andares": andares, "loot": loot, "cobertura": cobertura}

func colisor(p: Vector3, t: Vector3, b := ID) -> void:
	if not _formas.has(t):
		var caixa := BoxShape3D.new()
		caixa.size = t
		_formas[t] = caixa
	formas.append([Transform3D(b, p), _formas[t]])

func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, cor: Color) -> void:
	var st := superficie()
	var normal := n.normalized()
	st.set_normal(normal)
	# Luz ambiente pintada. As bases escurecem e as faces laterais puxam
	# para o azul, inclusive nos ambientes sem iluminação direta.
	var eixo := absf(normal.x)*0.11+maxf(-normal.y,0.0)*0.17
	var topo := cor*Color(1.0-eixo,1.0-eixo*0.8,1.0-eixo*0.4)
	var minimo := minf(minf(a.y,b.y),minf(c.y,d.y))
	var altura := maxf(maxf(a.y,b.y),maxf(c.y,d.y))-minimo
	var sombra := minf(altura*0.26,0.21)*(1.0-absf(normal.y))
	var base := topo*Color(1.0-sombra,1.0-sombra*0.93,1.0-sombra*0.52)
	var inverter := (b-a).cross(c-a).dot(n) > 0.0
	for v: Vector3 in ([a,c,b] if inverter else [a,b,c]):
		st.set_color(base if v.y==minimo else topo)
		st.add_vertex(v)
	if c != d:
		for v: Vector3 in ([a,d,c] if inverter else [a,c,d]):
			st.set_color(base if v.y==minimo else topo)
			st.add_vertex(v)

func caixa(p: Vector3, t: Vector3, cor: Color, b := ID, solida := false) -> void:
	if solida:
		colisor(p, t, b)
	for eixo in 3:
		var j := (eixo+1)%3
		var k := (eixo+2)%3
		var a := b[j]*t[j]*0.5
		var d := b[k]*t[k]*0.5
		for s: float in LADOS:
			var n := b[eixo]*s
			var centro := p+n*t[eixo]*0.5
			face(centro-a-d, centro+a-d, centro+a+d, centro-a+d, n, cor)

## Prisma com cantos cortados na planta, inclusive em bases rotacionadas.
func chanfro(p: Vector3, t: Vector3, r: float, cor: Color, b := ID, solido := false) -> void:
	if solido:
		colisor(p, t, b)
	var x := t.x*0.5
	var z := t.z*0.5
	r = minf(r, minf(x,z)*0.98)
	var anel := [Vector2(x-r,z),Vector2(-x+r,z),Vector2(-x,z-r),Vector2(-x,-z+r),
		Vector2(-x+r,-z),Vector2(x-r,-z),Vector2(x,-z+r),Vector2(x,z-r)]
	prisma(p,b,anel,t.y,cor)

func disco(p: Vector3, raio: float, h: float, cor: Color, b := ID, n := 12) -> void:
	var anel := []
	for i in n:
		anel.append(Vector2.from_angle(i*TAU/n)*raio)
	prisma(p,b,anel,h,cor)

func prisma(p: Vector3, b: Basis, anel: Array, h: float, cor: Color) -> void:
	var y := b.y*h*0.5
	for i in anel.size():
		var a : Vector3 = p+b.x*anel[i-1].x+b.z*anel[i-1].y
		var c : Vector3 = p+b.x*anel[i].x+b.z*anel[i].y
		face(a-y,c-y,c+y,a+y,b.y.cross(c-a),cor)
		for s: float in LADOS:
			face(p+s*y,a+s*y,c+s*y,c+s*y,b.y*s,cor)

func viga(a: Vector3, fim: Vector3, largura: float, altura: float, cor: Color, solida := false) -> void:
	var eixo := (fim-a).normalized()
	var frente := eixo.cross(U if absf(eixo.y)<0.99 else Z).normalized()
	caixa((a+fim)*0.5,Vector3(a.distance_to(fim),altura,largura),cor,
		Basis(eixo,frente.cross(eixo),frente),solida)

func coluna(p: Vector3, h: float, r: float, cor: Color, solida := true) -> void:
	chanfro(p+U*h*0.5,Vector3(r,h,r),r*0.18,cor,ID,solida)
	for altura: float in [0.15,h-0.15]:
		chanfro(p+U*altura,Vector3(r*1.28,0.28,r*1.28),r*0.23,NOITE)
		chanfro(p+U*(altura+0.145 if altura < 0.5 else altura-0.145),Vector3(r*1.17,0.06,r*1.17),r*0.2,OURO)

func ponto(p: Vector3, abrigo := false) -> void:
	if abrigo:
		cobertura.append(p)
	else:
		loot.append(p)
