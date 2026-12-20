extends RefCounted
## Biblioteca local do Vale Sakura. +Z é a frente, o piso de acesso fica em Y = 0.
const MatSakura = preload("res://scripts/yamato/kit/materiais_kit.gd")
const C = MatSakura.C
const ACO = Color("34415a")
const FERRO = Color("647796")
const CREME = C.branco_ind
const VERMELHO = C.vermelho_ind
const AMARELO = C.outono_amarelo
const ESCURO = Color("202840")
const AZUL = C.agua_funda
const FACHADAS = [Color("aa8cde"), Color("579ae4"), Color("efb84c"), Color("c2ccda"), C.sakura, Color("55cbbd")]
const NEONS = [C.neon_rosa, C.neon_ciano, C.neon_roxo, C.neon_amarelo]
const CARGAS = [C.conteiner_azul, C.conteiner_verde, C.conteiner_laranja, VERMELHO, AMARELO]

var _lotes: Dictionary = {}
var _colisoes: Array = []
var _vidros: Array = []
var _loot: Array[Vector3] = []
var _entrada := Vector3.ZERO
var _longe := false
var _variante := 0
var _estampa := 0

static func tipos() -> Array[String]:
	return ["predio_hikari", "loja_hikari", "chamine_usina", "galpao_usina",
		"tanque_usina", "tubulacao", "guindaste_porto", "conteiner", "armazem_porto",
		"barco", "pier", "parabolica", "torre_transmissao", "galpao_tecnico",
		"cerca_arame", "torre_pico"]

static func variacoes(tipo: String) -> int:
	match tipo:
		"predio_hikari": return FACHADAS.size()
		"conteiner": return CARGAS.size()
	return 1

static func construir(tipo: String, variacao: int, semente: int) -> Dictionary:
	if not tipos().has(tipo):
		push_error("Tipo de construção Sakura desconhecido: " + tipo)
		return {}
	var obra = new()
	obra._variante = posmod(variacao, variacoes(tipo))
	obra._estampa = posmod(semente, 12)
	obra._gerar(tipo)
	var malha: ArrayMesh = obra._finalizar()
	var limites := malha.get_aabb()
	var metade := Vector2(maxf(-limites.position.x, limites.end.x), maxf(-limites.position.z, limites.end.z))
	obra._longe = true
	obra._gerar(tipo)
	return {"malha": malha, "longe": obra._finalizar(), "colisoes": obra._colisoes,
		"vidros": obra._vidros,
		"loot": obra._loot, "entrada": obra._entrada, "variacoes": variacoes(tipo),
		"W": metade.x * 2.0, "D": metade.y * 2.0, "H": limites.size.y,
		"planta": Rect2(-metade, metade * 2.0)}

func _gerar(tipo: String) -> void:
	match tipo:
		"predio_hikari", "loja_hikari": _hikari(tipo == "loja_hikari")
		"galpao_usina", "armazem_porto", "galpao_tecnico": _galpao(tipo)
		"chamine_usina": _chamine()
		"tanque_usina": _tanque()
		"tubulacao": _tubos()
		"guindaste_porto": _guindaste()
		"conteiner": _conteiner()
		"barco": _barco()
		"pier": _pier()
		"parabolica": _prato()
		"torre_transmissao", "torre_pico": _torre(tipo == "torre_pico")
		"cerca_arame": _cerca()

func _finalizar() -> ArrayMesh:
	var malha := ArrayMesh.new()
	for nome: String in _lotes:
		var st: SurfaceTool = _lotes[nome]
		st.commit(malha)
		malha.surface_set_name(malha.get_surface_count() - 1, nome)
	_lotes.clear()
	return MatSakura.aplicar(malha)

# Pontos em ordem matemática, índices invertidos para a face frontal do Godot.
func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cor: Color, mat: String = "fosco") -> void:
	if not _lotes.has(mat):
		var novo := SurfaceTool.new()
		novo.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lotes[mat] = novo
	var st: SurfaceTool = _lotes[mat]
	st.set_color(cor)
	st.set_normal((b - a).cross(c - a).normalized())
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)
	if d != c:
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(c)

func _solido(p: Vector3, tamanho: Vector3, giro: Basis = Basis.IDENTITY) -> void:
	if _longe:
		return
	var forma := BoxShape3D.new()
	forma.size = tamanho
	_colisoes.append([Transform3D(giro, p), forma])

func _caixa(p: Vector3, t: Vector3, cor: Color, mat: String = "fosco", col: bool = false, giro: Basis = Basis.IDENTITY) -> void:
	if col:
		_solido(p, t, giro)
	var e := [giro.x * t.x * 0.5, giro.y * t.y * 0.5, giro.z * t.z * 0.5]
	for i in 3:
		var u: Vector3 = e[(i + 1) % 3]
		var v: Vector3 = e[(i + 2) % 3]
		var q: Vector3 = p + e[i]
		_face(q-u-v, q+u-v, q+u+v, q-u+v, cor, mat)
		q = p - e[i]
		_face(q-u-v, q-u+v, q+u+v, q+u-v, cor, mat)

func _base(direcao: Vector3) -> Basis:
	var y := direcao.normalized()
	var x := (Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK).cross(y).normalized()
	return Basis(x, y, x.cross(y))

func _viga(a: Vector3, b: Vector3, largura: float, cor: Color, col: bool = false) -> void:
	_caixa((a+b)*0.5, Vector3(largura, a.distance_to(b), largura), cor, "metal", col, _base(b-a))

func _tubo(a: Vector3, b: Vector3, r: float, cor: Color, n: int = 10, topo: float = -1.0, mat: String = "metal", tampas: bool = true) -> void:
	var giro := _base(b-a)
	var rt := r if topo < 0 else topo
	for i in n:
		var u := giro * Vector3(cos(TAU*i/n), 0, sin(TAU*i/n))
		var v := giro * Vector3(cos(TAU*(i+1)/n), 0, sin(TAU*(i+1)/n))
		_face(a+u*r, b+u*rt, b+v*rt, a+v*r, cor, mat)
		if tampas:
			_face(a, a+u*r, a+v*r, a+v*r, cor, mat)
			_face(b, b+v*rt, b+u*rt, b+u*rt, cor, mat)

func _cilindro(y: float, h: float, r: float, cor: Color, n: int, col: bool = false, mat: String = "metal") -> void:
	_tubo(Vector3.UP*y, Vector3.UP*(y+h), r, cor, n, -1, mat)
	if col and not _longe:
		var forma := CylinderShape3D.new()
		forma.radius = r
		forma.height = h
		_colisoes.append([Transform3D(Basis.IDENTITY, Vector3.UP*(y+h*0.5)), forma])

# Os extremos são pontos no piso. Projeta a altura vertical nos dois eixos
# inclinados para cobrir os montantes e a barra sem fechar a faixa de circulação.
func _guarda(a: Vector3, b: Vector3, esp: float = 0.09, altura: float = 1.05) -> void:
	var x := (b-a).normalized()
	var z := x.cross(Vector3.UP).normalized()
	var giro := Basis(x,z.cross(x),z)
	var comprimento := a.distance_to(b)+altura*absf(x.y)+0.02
	_solido((a+b+Vector3.UP*altura)*0.5,Vector3(comprimento,altura*giro.y.y,esp),giro)

# Escada em -Z. A face de cima da caixa inclinada liga os dois pisos sem ressalto.
func _escada(x: float, z: float, y: float, h: float, curso: float, largura: float, cor: Color) -> void:
	var inicio := Vector3(x, y, z)
	var fim := inicio + Vector3(0, h, -curso)
	var giro := Basis(Vector3.RIGHT, atan2(h, curso))
	_solido((inicio+fim)*0.5-giro.y*0.09, Vector3(largura, 0.18, inicio.distance_to(fim)), giro)
	var passos := ceili(h/0.19)
	for i in passos:
		var a := inicio.lerp(fim, float(i)/passos)
		var b := inicio.lerp(fim, float(i+1)/passos)
		var quina := Vector3(x,b.y,a.z)
		var u := Vector3.RIGHT*largura*0.5
		_face(a-u,a+u,quina+u,quina-u,ACO,"metal")
		_face(quina-u,quina+u,b+u,b-u,cor,"metal")
	var borda := Vector3.RIGHT*largura*0.5
	_face(inicio-borda,fim-borda,fim+borda,inicio+borda,ACO,"metal")
	for lado: int in [-1, 1]:
		var desvio := Vector3(lado*(largura*0.5-0.04), 0, 0)
		_viga(inicio+desvio, fim+desvio, 0.12, ACO)
		_viga(inicio+desvio+Vector3.UP, fim+desvio+Vector3.UP, 0.075, AMARELO)
		_guarda(inicio+desvio,fim+desvio,0.12)
		for i in 4:
			var p := inicio.lerp(fim, i/3.0)+desvio
			_viga(p, p+Vector3.UP, 0.06, ACO)

# Filetes vistos pelos dois lados, sem as faces estreitas escondidas no caixilho.
func _filete(p: Vector3, u: Vector3, v: Vector3, normal: Vector3, cor: Color) -> void:
	for s: int in [-1,1]:
		var q := p+normal*s
		var eixo := u*s
		_face(q-eixo-v,q+eixo-v,q+eixo+v,q-eixo+v,cor,"metal")

# Um vidro por vão, mesmo quando o caixilho tem uma divisão central.
func _parede(p: Vector3, w: float, h: float, vao: float, peitoril: float, topo: float, cor: Color, lateral: bool = false) -> void:
	var giro := Basis(Vector3.UP, signf(p.x)*PI*0.5 if lateral else (PI if p.z < 0 else 0.0))
	for lado: int in [-1, 1]:
		_caixa(p+giro.x*lado*(w+vao)*0.25+Vector3.UP*h*0.5, Vector3((w-vao)*0.5, h, 0.2), cor, "fosco", true, giro)
	_caixa(p+Vector3.UP*(h+topo)*0.5, Vector3(vao, h-topo, 0.2), cor, "fosco", true, giro)
	if peitoril > 0:
		_caixa(p+Vector3.UP*peitoril*0.5, Vector3(vao, peitoril, 0.2), cor, "fosco", true, giro)
		var u := giro.x*vao*0.5
		var baixo := p+Vector3.UP*peitoril
		var alto := p+Vector3.UP*topo
		_vidros.append([Transform3D(giro,(baixo+alto)*0.5),Vector2(vao,topo-peitoril)])
		for q: Vector3 in [baixo, alto]:
			_filete(q,u+giro.x*0.07,giro.y*0.075,giro.z*0.11,ESCURO)
		for i in range(-1, 2):
			_filete((baixo+alto)*0.5+u*i,giro.x*0.064,(alto-baixo)*0.5,giro.z*0.108,ESCURO)

# Pinceladas geométricas inventadas. Cada traço é um só quad luminoso.
func _placa(p: Vector3, vertical: bool, tom: int, lado: bool = false) -> void:
	var giro := Basis(Vector3.UP, PI*0.5 if lado else 0.0)
	var t := Vector3(1.38, 5.4, 0.22) if vertical else Vector3(5.4, 1.08, 0.22)
	var tinta: Color = NEONS[tom % 4]
	_caixa(p, t, ESCURO, "metal", false, giro)
	var f := p+giro.z*0.12
	var u := giro.x*(t.x*0.5-0.07)
	var v := giro.y*(t.y*0.5-0.07)
	_face(f-u-v, f+u-v, f+u+v, f-u+v, tinta.darkened(0.26), "neon")
	if _longe:
		return
	var padroes := [[0,1,2,4,6], [0,2,3,5,7], [1,3,4,5,6], [0,1,3,5,6,7]]
	var tracos := [Vector4(-3,2,2,3), Vector4(-2,0,3,0), Vector4(-1,4,0,-3),
		Vector4(2,2,-2,-3), Vector4(1,0,3,-3), Vector4(-3,-2,3,-3),
		Vector4(-3,1,-2,-1), Vector4(0,4,3,2)]
	for i in 4:
		var meio := f+giro.z*0.012+(giro.y if vertical else giro.x)*(i-1.5)*1.25
		for k: int in padroes[(i+_estampa+tom)%4]:
			var linha: Vector4 = tracos[k]
			var a := meio+giro*Vector3(linha.x, linha.y, 0)*0.105
			var b := meio+giro*Vector3(linha.z, linha.w, 0)*0.105
			var n := giro.z.cross(b-a).normalized()*0.069
			_face(a-n, b-n, b+n, a+n, CREME.lerp(tinta, 0.12), "neon")

func _hikari(loja: bool) -> void:
	var andares := 1 if loja else 3+_variante%3
	var largura := 9.6 if loja else 11.2
	var fundo := 7.2 if loja else 10.8
	var x := largura*0.5
	var z := fundo*0.5
	var altura := andares*3.4
	var cor: Color = FACHADAS[_variante] if not loja else C.sakura_claro
	var detalhe: Color = [VERMELHO, AZUL, C.sakura_escuro, C.conteiner_verde][_variante%4]
	_entrada = Vector3(0, 0, z+1.1)
	if _longe:
		_caixa(Vector3(0, altura*0.5, 0), Vector3(largura, altura, fundo), cor)
		_caixa(Vector3(0, 1.4, z), Vector3(largura-1, 2.8, 0.15), AZUL)
		_caixa(Vector3(0, altura+0.18, 0), Vector3(largura+0.4, 0.36, fundo+0.4), ACO)
		for i in range(1, andares):
			var y := 3.4*i
			_caixa(Vector3(0, y+1.6, z), Vector3(largura-2, 1.55, 0.1), ACO)
			_caixa(Vector3(0, y, z+0.5), Vector3(largura-2, 0.28, 1.0), CREME)
			for s: int in [-1, 1]:
				_caixa(Vector3(s*x, y+1.6, 0), Vector3(0.1, 1.55, fundo-3), ACO)
	else:
		_caixa(Vector3(0,-0.09,0), Vector3(largura,0.18,fundo), FERRO, "fosco", true)
		for i in andares:
			var y := i*3.4
			var parede := cor if i > 0 else ACO
			_parede(Vector3(0,y,-z+0.1), largura,3.22,4,1,2.55,parede)
			for s: int in [-1, 1]:
				_parede(Vector3(s*(x-0.1),y,0),fundo-0.4,3.22,4.5,0.9,2.6,parede,true)
				_parede(Vector3(s*(x+1.05)*0.5,y,z-0.1),x-1.05,3.22,x-1.65,0.28 if i == 0 else 0.82,2.6,parede)
			_caixa(Vector3(0,y+2.91,z-0.1), Vector3(2.1,0.62,0.2),parede,"fosco",true)
			if i == 0:
				_loot.append(Vector3(1.9,0,-1.7))
				_loot.append(Vector3(-2.0,0,1.5))
				_balcao(x,z,detalhe)
			else:
				_parede(Vector3(-1.0,y,-0.5),largura-2.4,3.22,2.1,0,2.45,cor.lightened(0.34))
				_loot.append(Vector3(-2.3,y,2.0))
				_loot.append(Vector3(0.4,y,-2.9))
				_sacada(y,z,cor)
				_ar(Vector3(-x-0.25,y+2.0,3.6))
			var escada := not loja and (i < andares-1 or _variante%2 == 0)
			if escada:
				_escada(4.4,2.95,y,3.4,5.9,1.94,FERRO)
				_caixa(Vector3(-1.1,y+3.31,0),Vector3(largura-2.2,0.18,fundo),CREME,"fosco",true)
				for s: int in [-1,1]:
					_caixa(Vector3(4.5,y+3.31,s*(z+2.95)*0.5),Vector3(2.2,0.18,z-2.95),CREME,"fosco",true)
			else:
				_caixa(Vector3(0,y+3.31,0),Vector3(largura,0.18,fundo),CREME,"fosco",true)
		for s: int in [-1,1]:
			_parapeito(Vector3(s*x,altura,0),fundo,Basis(Vector3.UP,PI*0.5))
			_parapeito(Vector3(0,altura,s*z),largura+0.26,Basis.IDENTITY)
		_ar(Vector3(-x-0.25,2.0,-2.95))
	_placa(Vector3(0,3.32,z+(0.22 if loja else 1.61)),false,_variante+1)
	if not loja:
		_placa(Vector3(-x+0.54,altura-2.55,z+1.55),true,_variante)
		_placa(Vector3(x+0.18,altura-2.6,3.8),true,_variante+2,true)
		_raposa(Vector3(x+0.19,altura-1.72,-3.76))
		var caixa := Vector3(-2.8,altura+0.52,-2.8)
		_caixa(caixa-Vector3.UP*0.26,Vector3(2.5,0.52,2.5),ACO,"metal",true)
		_tubo(caixa,caixa+Vector3.UP*1.9,1.15,Color("91c3da"),8 if _longe else 16)
		_solido(caixa+Vector3.UP*0.95,Vector3(2.1,1.9,2.1))
		if not _longe:
			for y: float in [0.15,1.72]:
				_tubo(caixa+Vector3.UP*y,caixa+Vector3.UP*(y+0.1),1.19,FERRO,16)
			for y: float in [altura-4.7,altura-0.56]:
				_caixa(Vector3(-x+0.54,y,z+0.76),Vector3(0.22,0.2,1.55),ACO,"metal")
	var faixas := 1 if _longe else 11
	for j in faixas:
		var passo := (largura-0.6)/faixas
		var p := Vector3((j-(faixas-1)*0.5)*passo,2.61,z+0.66)
		var tom := detalhe if j%2 == 0 else CREME
		_caixa(p,Vector3(passo,0.12,1.52),tom,"telha",false,Basis(Vector3.RIGHT,0.29))
		if not _longe:
			_caixa(p+Vector3(0,-0.29,0.7),Vector3(passo,0.2,0.1),tom)

func _parapeito(p: Vector3, w: float, giro: Basis) -> void:
	_caixa(p+Vector3.UP*0.29,Vector3(w,0.58,0.26),ACO,"metal",false,giro)
	_caixa(p+Vector3.UP,Vector3(w,0.1,0.14),ACO,"metal",false,giro)
	for i in 5:
		_caixa(p+giro.x*(i-2)*w*0.245+Vector3.UP*0.77,Vector3(0.09,0.4,0.09),ACO,"metal")
	_solido(p+Vector3.UP*0.525,Vector3(w,1.05,0.26),giro)

func _sacada(y: float, z: float, cor: Color) -> void:
	_caixa(Vector3(0,y-0.09,z+0.76),Vector3(9.5,0.18,1.52),CREME,"fosco",true)
	_caixa(Vector3(0,y+0.36,z+1.46),Vector3(9.5,0.72,0.1),cor.darkened(0.18))
	_caixa(Vector3(0,y+1.0,z+1.46),Vector3(9.6,0.08,0.12),ACO,"metal")
	_solido(Vector3(0,y+0.52,z+1.46),Vector3(9.6,1.04,0.12))
	for s: int in [-1,1]:
		_caixa(Vector3(s*4.7,y+0.52,z+0.72),Vector3(0.1,1.04,1.45),ACO,"metal",true)
	for i in range(-2,3):
		_caixa(Vector3(i*1.8,y+0.82,z+1.46),Vector3(0.06,0.3,0.06),ACO,"metal")

func _ar(p: Vector3) -> void:
	_caixa(p,Vector3(0.53,0.83,1.3),CREME,"metal")
	var f := p+Vector3.LEFT*0.28
	for i in 10:
		var a := f+Vector3(0,cos(i*TAU/10),sin(i*TAU/10))*0.34
		var b := f+Vector3(0,cos((i+1)*TAU/10),sin((i+1)*TAU/10))*0.34
		_face(f,b,a,a,ACO,"metal")
	for i in range(-2,3):
		var a := f+Vector3(-0.015,i*0.1,0)
		_filete(a,Vector3.BACK*0.29,Vector3.UP*0.02,Vector3.LEFT*0.005,FERRO)

# Máscara de raposa em origami, em duas cores de néon.
func _raposa(p: Vector3) -> void:
	_caixa(p,Vector3(0.24,2.95,2.84),ESCURO,"metal")
	var f := p+Vector3.RIGHT*0.13
	for s: int in [-1,1]:
		var bico := f-Vector3.UP*0.96
		var topo := f+Vector3.UP*0.52
		var orelha := f+Vector3(0,1.19,s*1.19)
		var face := f+Vector3(0,-0.18,s*1.07)
		var cor: Color = NEONS[_variante%4]
		if s < 0:
			_face(bico,face,orelha,topo,cor,"neon")
		else:
			_face(bico,topo,orelha,face,cor.darkened(0.18),"neon")
		var olho := f+Vector3(0.015,-0.06,s*0.52)
		var u := Vector3(0,-0.09*s,-0.27)
		var v := Vector3.UP*0.09
		_face(olho-u-v,olho+u-v,olho+u+v,olho-u+v,ESCURO,"metal")
		var m := f+Vector3(0.02,-0.42,s*0.43)
		_face(m-u-v,m+u-v,m+u+v,m-u+v,CREME,"neon")

func _balcao(x: float, z: float, cor: Color) -> void:
	for s: int in [-1,1]:
		_caixa(Vector3(s*1.06,1.29,z+0.035),Vector3(0.14,2.58,0.18),C.madeira_clara,"madeira")
		_caixa(Vector3(s*1.65,3.16,0),Vector3(0.33,0.09,3.3),CREME,"luz")
		_caixa(Vector3(s*(x-0.21),0.42,0),Vector3(0.05,0.18,z*2-0.42),cor)
		_caixa(Vector3(s*(x-0.21),2.91,0),Vector3(0.05,0.28,z*2-0.42),cor)
	_caixa(Vector3(0,0.45,-z+0.21),Vector3(x*2-0.42,0.15,0.06),cor)
	_caixa(Vector3(0,2.85,-z+0.21),Vector3(x*2-0.42,0.32,0.06),cor)
	var p := Vector3(-x+1.55,0.52,-z+2.35)
	_caixa(p,Vector3(1.05,1.04,3.0),cor,"fosco",true)
	_caixa(p+Vector3.UP*0.55,Vector3(1.17,0.1,3.12),C.madeira_clara,"madeira")
	_caixa(p+Vector3(0,0.79,0.94),Vector3(0.36,0.38,0.53),ESCURO,"metal")
	for j in 3:
		_caixa(Vector3(-x+0.42,0.58+0.62*j,-z+2.35),Vector3(0.43,0.11,3.2),C.madeira,"madeira")
		for i in 4:
			_caixa(Vector3(-x+0.43,0.8+0.62*j,-z+1.2+i*0.58),Vector3(0.3,0.34,0.44),CARGAS[(i+j)%5])

func _galpao(tipo: String) -> void:
	var fabril := tipo == "galpao_usina"
	var tecnico := tipo == "galpao_tecnico"
	var x := 12.0 if fabril else (6.0 if tecnico else 10.0)
	var z := 8.0 if fabril else (4.0 if tecnico else 7.0)
	var h := 7.4 if fabril else (3.7 if tecnico else 5.9)
	var subida := 0.72 if tecnico else 1.55
	var vao := 2.4 if tecnico else 6.4
	var livre := 2.6 if tecnico else 4.4
	var parede := Color("b74c3b") if fabril else (CREME if tecnico else Color("76a1bc"))
	var destaque := VERMELHO if fabril or tecnico else AMARELO
	_entrada = Vector3(0,0,z+1.2)
	for s: int in [-1,1]:
		var ang := atan2(subida,x)
		_caixa(Vector3(s*x*0.5,h+subida*0.5,0),Vector3(Vector2(x,subida).length()+0.86,0.23,z*2+1),ACO,"telha",true,Basis(Vector3.BACK,-s*ang))
		var p := Vector3(0,h,s*(z-0.1))
		for lado: int in [-1,1]:
			var a := p+Vector3.BACK*0.1*lado
			var b := a+Vector3.RIGHT*x*lado
			_face(a,b,a+Vector3.UP*subida,a+Vector3.UP*subida,parede)
			_face(a-Vector3.RIGHT*x*lado,a,a+Vector3.UP*subida,a+Vector3.UP*subida,parede)
		_caixa(Vector3(0,h-0.2,s*z),Vector3(2*x+0.52,0.36,0.4),destaque,"metal")
		if not _longe:
			_parede(Vector3(s*(x-0.1),0,0),2*z-0.4,h,1.35*z,h-2.3,h-0.63,parede,true)
			for j in range(-2,3):
				var pos := Vector3(s*x,h*0.5,j*(z-0.25)*0.5)
				_caixa(pos,Vector3(0.38,h,0.24),ACO,"metal")
				_viga(Vector3(0,h+subida-0.2,pos.z),pos+Vector3.UP*(h*0.5-0.2),0.17,FERRO)
				if j == 0 or j == 2:
					_caixa(Vector3(0,h-0.33,pos.z),Vector3(x*2,0.15,0.15),FERRO,"metal")
			_caixa(Vector3(s*(vao*0.5+0.13),livre*0.5,z),Vector3(0.26,livre,0.47),ACO,"metal")
			for j in 4:
				_caixa(Vector3(s*(vao*0.5+0.13),0.24+j*0.43,z+0.25),Vector3(0.27,0.19,0.04),AMARELO,"metal",false,Basis(Vector3.BACK,0.32))
			_caixa(Vector3(s*x,0.37,0),Vector3(0.22,0.74,2*z),FERRO)
	if _longe:
		_caixa(Vector3(0,h*0.5,0),Vector3(2*x,h,2*z),parede)
		_caixa(Vector3(0,livre*0.5,z),Vector3(vao,livre,0.08),ESCURO)
		for s: int in [-1,1]:
			_caixa(Vector3(s*x,h-1.45,0),Vector3(0.12,1.64,1.35*z),AZUL)
		return
	# Nervuras da cobertura, cumeeira e portas de serviço emolduradas.
	_caixa(Vector3(0,h+subida+0.12,0),Vector3(0.44,0.15,z*2+1.1),FERRO,"metal")
	for s: int in [-1,1]:
		for i in range(-4,5):
			_viga(Vector3(0,h+subida+0.12,i*z*0.245),Vector3(s*(x+0.34),h+0.12-subida*0.34/x,i*z*0.245),0.083,FERRO)
		_caixa(Vector3(s*(x-0.12),h*0.5,z),Vector3(0.42,h,0.43),ACO,"metal")
		_caixa(Vector3(s*(x+vao*0.5)*0.5,0.34,z),Vector3(x-vao*0.5,0.68,0.2),ACO,"metal")
		if fabril or tecnico:
			var cx := s*(x+vao*0.5)*0.5
			var cy := h-1.52
			_caixa(Vector3(cx,cy,z+0.09),Vector3(x-vao*0.5-1.35,1.18,0.26),ESCURO,"metal")
			for j in 5:
				_caixa(Vector3(cx,cy-0.41+j*0.205,z+0.26),Vector3(x-vao*0.5-1.6,0.09,0.16),FERRO,"metal")
	_caixa(Vector3(0,-0.1,0),Vector3(x*2,0.2,z*2),C.rocha,"fosco",true)
	_parede(Vector3(0,0,z-0.1),x*2,h,vao,0,livre,parede)
	_parede(Vector3(0,0,-z+0.1),x*2,h,x*1.1,h-2.3,h-0.68,parede)
	_caixa(Vector3(0,livre+0.44,z+0.16),Vector3(vao+0.7,0.72,0.62),FERRO,"metal")
	for j in 4:
		_caixa(Vector3(0,livre+0.12+j*0.16,z+0.49),Vector3(vao,0.055,0.06),ACO,"metal")
	for s: int in [-1,1]:
		var cx := s*(x+vao*0.5)*0.5
		_caixa(Vector3(cx,livre+0.38,z+0.16),Vector3(1.25,0.22,0.22),CREME,"luz")
		if not fabril and not tecnico:
			_caixa(Vector3(cx,1.85,z+0.03),Vector3(4.8,3.7,0.13),ACO,"metal")
			for i in 13:
				_caixa(Vector3(cx,0.2+i*0.269,z+0.15),Vector3(4.46,0.23,0.14),FERRO,"metal")
			_caixa(Vector3(cx,3.81,z+0.2),Vector3(4.95,0.41,0.4),AMARELO,"metal")
		elif fabril:
			for i in 9:
				for j in 4:
					_caixa(Vector3(cx-2.87+j*1.65+(i%2)*0.65,0.4+i*0.59,z+0.015),Vector3(1.57,0.53,0.06),parede.lightened(0.035*((i+j)%3+1)))
	_loot.append(Vector3(-x*0.42,0,0))
	_loot.append(Vector3(x*0.42,0,1.3))
	if fabril:
		_caixa(Vector3(0,3.68,-5.5),Vector3(23.6,0.24,4.6),FERRO,"metal",true)
		_escada(8.5,3.4,0,3.8,6.6,2.15,FERRO)
		for i in range(-2,3):
			_caixa(Vector3(i*5.4,1.8,-3.55),Vector3(0.28,3.6,0.28),ACO,"metal",true)
		for i in 13:
			_caixa(Vector3(-11.55+i*1.57,4.3,-3.28),Vector3(0.08,1.0,0.08),ACO,"metal")
		for y: float in [4.28,4.8]:
			_caixa(Vector3(-2.14,y,-3.28),Vector3(19,0.08,0.08),AMARELO,"metal")
		_solido(Vector3(-2.14,4.32,-3.28),Vector3(19,1.04,0.08))
		_loot.append(Vector3(2,3.8,-5))
		for i in 2:
			var a := Vector3(-12.6-i*0.72,2.5+i*0.8,-6.5)
			var b := a+Vector3.BACK*12.5
			_tubo(a,b,0.32,AMARELO if i == 0 else FERRO)
			for p: Vector3 in [a,b]:
				_tubo(p,p+Vector3.RIGHT*2,0.33,ACO)
				_tubo(p-Vector3.BACK*0.11,p+Vector3.BACK*0.11,0.41,VERMELHO)
	elif tecnico:
		for i in 5:
			var p := Vector3(-4.7+2.28*i,1.16,-2.9)
			_caixa(p,Vector3(1.65,2.32,1.1),FERRO,"metal",true)
			for j in 6:
				_caixa(p+Vector3(0,0.87-j*0.34,0.57),Vector3(1.4,0.23,0.1),ESCURO,"metal")
				_caixa(p+Vector3(0.51,0.87-j*0.34,0.63),Vector3(0.17,0.065,0.04),NEONS[(i+j)%4],"neon")
		_ar(Vector3(-6.25,1.5,3.05))
	else:
		for i in 6:
			var p := Vector3(-7.6+3.0*i,0.86,-4.8)
			_caixa(p,Vector3(2.4,1.72,2.15),C.madeira_clara,"madeira",true)
			for s: int in [-1,1]:
				_caixa(p+Vector3.RIGHT*s*0.76,Vector3(0.11,1.76,2.2),ACO,"metal")

func _marinheiro(p: Vector3, altura: float) -> void:
	for s: int in [-1,1]:
		var a := p+Vector3.RIGHT*s*0.44
		_viga(a,a+Vector3.UP*(altura+0.85),0.075,AMARELO,true)
	for i in floori(altura/0.39):
		_caixa(p+Vector3.UP*(i+0.5)*0.39,Vector3(0.88,0.055,0.09),FERRO,"metal")

func _chamine() -> void:
	var n := 8 if _longe else 20
	_caixa(Vector3(0,1.5,0),Vector3(11,3,11),C.pedra_escura,"fosco",true)
	_cilindro(3,2,5.2,ACO,n,true)
	for i in 7:
		var a := Vector3.UP*(5+i*7)
		var raio := 4.8-0.32*i
		_tubo(a,a+Vector3.UP*7,raio,CREME if i%2 == 0 else VERMELHO,n,raio-0.32,"fosco",false)
		if not _longe:
			var forma := CylinderShape3D.new()
			forma.height = 7
			forma.radius = raio-0.16
			_colisoes.append([Transform3D(Basis.IDENTITY,a+Vector3.UP*3.5),forma])
	_cilindro(54,1,3,VERMELHO,n,true)
	_cilindro(27,0.45,5.2,ACO,n,true)
	if _longe:
		return
	_cilindro(55,0.03,2.39,ESCURO,20)
	_marinheiro(Vector3(0,0,5.64),27.45)
	_marinheiro(Vector3(0,27.45,4.17),27.55)
	for i in 16:
		var a := Vector3(sin(TAU*i/16),0,cos(TAU*i/16))*5.06+Vector3.UP*27.45
		var b := a.rotated(Vector3.UP,TAU/16)
		_viga(a,a+Vector3.UP*1.2,0.1,VERMELHO)
		_viga(a+Vector3.UP*1.2,b+Vector3.UP*1.2,0.09,VERMELHO)
		_guarda(a,b,0.1,1.25)
		if i%2 == 0:
			_viga(a,a*Vector3(0.74,1,0.74)-Vector3.UP*1.85,0.16,ACO)
	for j in 8:
		var y := 6.0+j*6.4
		var z := 5.64 if y < 27 else 4.17
		_viga(Vector3(0,y,z),Vector3(0,y,4.65-(y-5)*0.046),0.1,FERRO)

func _tanque() -> void:
	var n := 10 if _longe else 32
	_cilindro(0,0.5,4.64,ACO,n,true)
	_cilindro(0.5,7.5,4.48,CREME,n,true)
	_cilindro(5.25,0.86,4.51,VERMELHO,n)
	_cilindro(7.78,0.23,4.55,FERRO,n)
	_entrada = Vector3(-1.45,0,5.44)
	if _longe:
		for i in 12:
			var giro := Basis(Vector3.UP,TAU*(i+0.5)/12)
			_caixa(giro*Vector3(0,(i+0.5)*8/12,5.45),Vector3(3,0.24,1.8),ACO,"metal",false,giro*Basis(Vector3.BACK,0.23))
		return
	for y: float in [0.63,2.51,5.18,6.09]:
		_cilindro(y,0.081,4.545,FERRO,32)
	_cilindro(8,0.26,0.85,ACO,16,true)
	_cilindro(8.26,0.12,0.68,AMARELO,16)
	# Um giro completo, com rampas tangentes e patamar radial no topo.
	var passos := 48
	for i in passos:
		var ang := TAU*i/passos
		var dir := Vector3(sin(ang),0,cos(ang))
		var prox := dir.rotated(Vector3.UP,TAU/passos)
		var a := dir*5.46+Vector3.UP*(8.0*i/passos)
		var b := prox*5.46+Vector3.UP*(8.0*(i+1)/passos)
		var giro := Basis(Vector3.UP,ang+PI/passos)
		var rampa := giro*Basis(Vector3.BACK,atan2(b.y-a.y,Vector2(b.x-a.x,b.z-a.z).length()))
		_solido((a+b)*0.5-rampa.y*0.07,Vector3(a.distance_to(b)+0.09,0.14,1.87),rampa)
		_caixa((a+b)*0.5,Vector3(0.85,0.15,1.87),FERRO,"metal",false,giro)
		var p := a+dir*0.88
		var q := b+prox*0.88
		_viga(p+Vector3.UP,q+Vector3.UP,0.068,AMARELO)
		_guarda(p,q)
		if i%2 == 0:
			_viga(p,p+Vector3.UP,0.065,ACO)
		if i%4 == 0 and i > 0:
			_viga(p,dir*4.3+Vector3.UP*(p.y-0.95),0.14,ACO)
	_caixa(Vector3(0.83,7.91,5.02),Vector3(1.9,0.18,2.77),FERRO,"metal",true)
	for i in range(2,23):
		var p := Vector3(sin(TAU*i/24),0,cos(TAU*i/24))*4.39+Vector3.UP*8
		_viga(p,p+Vector3.UP,0.065,ACO)
		var q := p.rotated(Vector3.UP,TAU/24)
		_viga(p+Vector3.UP,q+Vector3.UP,0.075,AMARELO)
		_guarda(p,q)

func _tubos() -> void:
	for s: int in [-1,1]:
		var p := Vector3(0,2.75,s*0.52)
		_tubo(p-Vector3.RIGHT*6,p+Vector3.RIGHT*6,0.44,AMARELO if s == 1 else FERRO,6 if _longe else 12)
		_solido(p,Vector3(12,0.86,0.88))
		if not _longe:
			for i in range(-2,3):
				var a := p+Vector3.RIGHT*i*2.6
				_tubo(a-Vector3.RIGHT*0.08,a+Vector3.RIGHT*0.08,0.53,ACO)
	for i: int in [-4,0,4]:
		_caixa(Vector3(i,2.2,0),Vector3(0.58,0.24,2.5),ACO,"metal",true)
		for s: int in [-1,1]:
			_caixa(Vector3(i,1.04,s*0.89),Vector3(0.39,2.08,0.38),VERMELHO,"metal",true)
			_caixa(Vector3(i,0.19,s*0.89),Vector3(0.75,0.38,0.78),C.pedra,"fosco",true)

func _guindaste() -> void:
	for s: int in [-1,1]:
		_caixa(Vector3(6.2*s,0.15,0),Vector3(0.6,0.3,18),ACO,"metal",true)
		_caixa(Vector3(6.2*s,1,0),Vector3(1.5,1.3,12.8),VERMELHO,"metal",true)
		for j: int in [-1,1]:
			var a := Vector3(s*6.2,1.45,j*5.6)
			var b := Vector3(s*4.3,19,j*2.1)
			_viga(a,b,1.22,VERMELHO,true)
			if not _longe:
				_viga(a.lerp(b,0.27),b*Vector3(1,1,-1),0.44,C.vermelho_escuro)
				for k: int in [-1,1]:
					var p := a+Vector3(0,-0.86,k*0.59)
					_tubo(p-Vector3.RIGHT*0.83,p+Vector3.RIGHT*0.83,0.59,ESCURO)
		_caixa(Vector3(s*4.3,19,0),Vector3(1.55,1.5,7),VERMELHO,"metal")
		_caixa(Vector3(0,20,s*1.88),Vector3(34,1.33,0.87),VERMELHO,"metal")
		var ponta := Vector3(-3.5,29,s*1.88)
		_viga(Vector3(-6,20,s*1.88),ponta,0.62,VERMELHO)
		_viga(Vector3(-1,20,s*1.88),ponta,0.62,VERMELHO)
		for j: int in [-1,1]:
			_viga(ponta,Vector3(j*16.6,20.5,s*1.88),0.14,ACO)
		_viga(Vector3(11,20,s*1.2),Vector3(11,8,s*1.2),0.08,ESCURO)
		if not _longe:
			for i in 16:
				_viga(Vector3(i*2-16,20.5,s*1.88),Vector3(i*2-15,21.65,s*1.88),0.18,VERMELHO)
				_viga(Vector3(i*2-15,21.65,s*1.88),Vector3(i*2-14,20.5,s*1.88),0.18,VERMELHO)
			_caixa(Vector3(0,21.65,s*1.88),Vector3(33,0.22,0.28),VERMELHO,"metal")
	_caixa(Vector3(11,20,0),Vector3(2.9,1.1,5.0),AMARELO,"metal")
	_caixa(Vector3(11,8,0),Vector3(1.42,0.59,3.4),AMARELO,"metal")
	_caixa(Vector3(-3.5,29,0),Vector3(1.3,0.84,4.5),VERMELHO,"metal")
	_caixa(Vector3(-13,19,0),Vector3(5,3,4.4),ACO,"metal")
	_caixa(Vector3(4.4,17.9,3.5),Vector3(3.2,3.1,3.4),AMARELO,"metal")
	_caixa(Vector3(4.4,18.35,3.51),Vector3(3.3,1.5,3.5),AZUL,"metal")
	if not _longe:
		for i in range(-1,2):
			_caixa(Vector3(4.4+1.49*i,18.35,5.29),Vector3(0.12,1.6,0.1),ACO,"metal")
		_caixa(Vector3(4.4,19.54,3.5),Vector3(3.6,0.22,3.8),VERMELHO,"metal")

func _conteiner() -> void:
	var cor: Color = CARGAS[_variante]
	var aberto := _variante%2 == 1
	_entrada = Vector3(0,0,6.9)
	_caixa(Vector3(0,-0.025,0),Vector3(2.5,0.05,12),ACO,"metal",true)
	_caixa(Vector3(0,2.54,0),Vector3(2.5,0.12,12),cor,"metal",true)
	_caixa(Vector3(0,1.24,-5.94),Vector3(2.3,2.48,0.12),cor,"metal",true)
	for s: int in [-1,1]:
		_caixa(Vector3(1.17*s,1.24,0),Vector3(0.11,2.48,11.94),cor,"metal",true)
		var p := Vector3(1.316*s,1.24,5.39) if aberto else Vector3(0.59*s,1.24,5.855)
		var giro := Basis(Vector3.UP,PI*0.5 if aberto else 0.0)
		_caixa(p,Vector3(1.17,2.46,0.12),cor.darkened(0.08),"metal",true,giro)
		if _longe:
			continue
		for j: int in [-1,1]:
			_caixa(p+giro.x*j*0.29+giro.z*(s if aberto else 1)*0.09,Vector3(0.065,2.33,0.08),CREME,"metal",false,giro)
			_caixa(Vector3(s*1.18,1.3,j*5.926),Vector3(0.14,2.6,0.16),cor.darkened(0.32),"metal")
		for i in 27:
			_caixa(Vector3(s*1.217,1.26,-5.56+i*0.42),Vector3(0.068,2.28,0.24),cor.lightened(0.12),"metal")
		for y: float in [0.07,2.5]:
			_caixa(Vector3(s*1.2,y,0),Vector3(0.13,0.14,12),cor.darkened(0.22),"metal")
	if not _longe:
		for j in 14:
			_caixa(Vector3(0,2.6,-5.43+j*0.83),Vector3(2.36,0.042,0.27),cor.lightened(0.1),"metal")
		for s: int in [-1,1]:
			for i in 8:
				_caixa(Vector3(s*1.104,1.24,-5.24+i*1.49),Vector3(0.04,2.44,0.12),cor.darkened(0.19),"metal")
			_caixa(Vector3(s*1.09,2.36,0),Vector3(0.1,0.12,11.9),ACO,"metal")
	if aberto and not _longe:
		_loot.append(Vector3(0,0,-3))
		_loot.append(Vector3(0,0,2.5))

func _barco() -> void:
	# Convés nivelado com o píer. A proa aponta para +X.
	var secoes := [Vector2(-7,1.62),Vector2(-5.6,2.15),Vector2(3.8,2.15),Vector2(5.7,1.48),Vector2(7,0.06)]
	for i in 4:
		var a: Vector2 = secoes[i]
		var b: Vector2 = secoes[i+1]
		var p := Vector3(a.x,0,a.y)
		var q := Vector3(b.x,0,b.y)
		var espelho := Vector3(1,1,-1)
		_face(p,q,q*espelho,p*espelho,C.madeira_clara,"madeira")
		_solido(Vector3((a.x+b.x)*0.5,-0.7,0),Vector3(b.x-a.x,1.4,a.y+b.y))
		for s: int in [-1,1]:
			var u := p if s == 1 else q*espelho
			var v := q if s == 1 else p*espelho
			var k := Vector3(0.91,1,0.65)
			_face(u-Vector3.UP*0.42,v-Vector3.UP*0.42,v,u,CREME)
			_face(u*k-Vector3.UP*1.65,v*k-Vector3.UP*1.65,v-Vector3.UP*0.42,u-Vector3.UP*0.42,AZUL)
			_viga(u,v,0.14,VERMELHO)
			if not _longe and i != 1:
				_viga(u+Vector3.UP,v+Vector3.UP,0.08,CREME)
				_viga(u,u+Vector3.UP,0.07,CREME)
				_guarda(u,v)
	_face(Vector3(-7,0,1.62),Vector3(-7,0,-1.62),Vector3(-6.37,-1.65,-1.053),Vector3(-6.37,-1.65,1.053),AZUL)
	_caixa(Vector3(-2,1.2,0),Vector3(3.7,2.4,2.25),CREME,"fosco",true)
	_caixa(Vector3(-2,1.82,0),Vector3(3.8,0.97,2.3),AZUL,"metal")
	_caixa(Vector3(-2,2.53,0),Vector3(4.21,0.26,2.72),VERMELHO,"telha")
	_viga(Vector3(-1,2.57,0),Vector3(-1,6.3,0),0.16,ACO)
	_viga(Vector3(-1,5,-1.8),Vector3(-1,5,1.8),0.12,ACO)
	_tubo(Vector3(-3.3,2.52,0),Vector3(-3.3,3.72,0),0.34,ACO,8)
	if _longe:
		return
	for s: int in [-1,1]:
		for i in 4:
			_caixa(Vector3(-3.79+i*1.19,1.8,s*1.16),Vector3(0.085,1.11,0.08),CREME)
		_viga(Vector3(-1,5,s*1.8),Vector3(4.7,0.24,s*1.7),0.036,ACO)
		for j in 3:
			var p := Vector3(-4.9+j*3.33,-0.44,s*2.19)
			_tubo(p,p+Vector3.BACK*s*0.17,0.48,ESCURO)
			_tubo(p,p+Vector3.BACK*s*0.18,0.25,AZUL)
	for i in 2:
		_caixa(Vector3(3+i*1.44,0.41,-0.64),Vector3(1.34,0.82,1.6),C.conteiner_laranja,"madeira",true)
	_caixa(Vector3(-1,6.3,0),Vector3(0.24,0.22,0.24),AMARELO,"luz")
	_entrada = Vector3(1.5,0,2.55)

func _pier() -> void:
	_caixa(Vector3(0,-0.47,0),Vector3(10,0.64,6),C.pedra_escura,"fosco",true)
	_solido(Vector3(0,-0.075,0),Vector3(10,0.15,6))
	var n := 1 if _longe else 32
	for i in n:
		_caixa(Vector3((i+0.5)*10/n-5,-0.075,0),Vector3(10.0/n-0.012,0.15,6),C.madeira_clara.darkened(0.045*(i%3)),"madeira")
	for s: int in [-1,1]:
		for i in range(-1,2):
			var p := Vector3(i*4.35,0,s*2.52)
			_tubo(p-Vector3.UP*4.6,p-Vector3.UP*0.77,0.37,C.madeira,6 if _longe else 10)
			_solido(p-Vector3.UP*2.69,Vector3(0.65,3.82,0.65))
			if not _longe:
				_tubo(p,p+Vector3.UP*0.47,0.18,ACO)
				_tubo(p+Vector3.UP*0.47,p+Vector3.UP*0.57,0.26,AMARELO)
				_caixa(p+Vector3.UP*0.045,Vector3(0.58,0.09,0.58),ACO,"metal")
				_solido(p+Vector3.UP*0.285,Vector3(0.52,0.57,0.52))
				# Trechos curtos entre cabeços, deixando livres os acessos de embarque.
				if i != 0:
					var a := Vector3(i*0.51,0,s*2.52)
					var b := Vector3(i*2.75,0,s*2.52)
					_viga(a,a+Vector3.UP,0.1,ACO)
					_viga(b,b+Vector3.UP,0.1,ACO)
					_viga(a+Vector3.UP,b+Vector3.UP,0.1,AMARELO)
					_guarda(a,b,0.1)

func _prato() -> void:
	_caixa(Vector3(0,0.6,0),Vector3(7.5,1.2,7.5),C.pedra,"fosco",true)
	_cilindro(1.2,0.6,3.4,ACO,10,true)
	_cilindro(1.8,4.65,1.66,FERRO,10,true)
	var centro := Vector3(0,8.15,1.15)
	var giro := Basis(Vector3.RIGHT,0.88)
	var n := 10 if _longe else 24
	var aneis := 2 if _longe else 5
	# Mancal e eixo ficam atrás do refletor, inclusive na borda inferior inclinada.
	var eixo := centro-giro.y*0.32
	_tubo(Vector3(0,6.1,0),eixo,0.78,ACO,8,0.54)
	_tubo(eixo-Vector3.RIGHT*1.1,eixo+Vector3.RIGHT*1.1,0.46,VERMELHO,8)
	var foco := centro+giro.y*5.9
	for i in n:
		var u := giro*Vector3(cos(TAU*i/n),0,sin(TAU*i/n))
		var v := giro*Vector3(cos(TAU*(i+1)/n),0,sin(TAU*(i+1)/n))
		for j in aneis:
			var r := 6.0*j/aneis
			var t := 6.0*(j+1)/aneis
			var a := centro+giro.y*r*r*0.058
			var b := centro+giro.y*t*t*0.058
			var tom := Color("d3deef") if i%2 == 0 else Color("bbcce2")
			if j == 0:
				_face(a,b+v*t,b+u*t,b+u*t,tom,"metal")
				_face(a,b+u*t,b+v*t,b+v*t,FERRO,"metal")
			else:
				_face(a+u*r,a+v*r,b+v*t,b+u*t,tom,"metal")
				_face(a+v*r,a+u*r,b+u*t,b+v*t,FERRO,"metal")
		var borda := centro+giro.y*2.088+u*6
		if not _longe:
			_viga(borda,centro+giro.y*2.088+v*6,0.13,VERMELHO)
			if i%2 == 0:
				var anterior := centro-giro.y*0.31
				for k in range(1,aneis+1):
					var raio := 6.0*k/aneis
					var proxima := centro+u*raio+giro.y*(raio*raio*0.058-0.13)
					_viga(anterior,proxima,0.12,ACO)
					anterior = proxima
		if i % (5 if _longe else 6) == 0:
			_viga(borda,foco,0.11,ACO)
	_tubo(foco-giro.y*0.58,foco+giro.y*0.37,0.49,VERMELHO,8)
	if not _longe:
		_marinheiro(Vector3(0,0,3.94),1.2)
		_marinheiro(Vector3(0,1.2,2.05),4.1)
		_cilindro(4.98,0.19,2.5,ACO,16,true)

func _torre(pico: bool) -> void:
	var h := 35.0 if pico else 30.0
	var modulos := 4 if _longe else 8
	var pes := 3.5 if pico else 2.85
	for j in 4:
		var giro := Basis(Vector3.UP,j*PI*0.5)
		var pe := giro*Vector3(pes,0,pes)
		var ponta := giro*Vector3(0.57,h-5,0.57)
		_caixa(pe+Vector3.UP*0.42,Vector3(1.5,0.84,1.5),C.pedra,"fosco",true)
		_viga(pe,ponta,0.32,VERMELHO,true)
		for i in modulos:
			var a := pe.lerp(ponta,float(i)/modulos)
			var b := pe.lerp(ponta,float(i+1)/modulos)
			var c := a.rotated(Vector3.UP,PI*0.5)
			var d := b.rotated(Vector3.UP,PI*0.5)
			var cor := CREME if i%3 == 1 else ACO
			_viga(a if i%2 == 0 else c,d if i%2 == 0 else b,0.14,cor)
			if not _longe:
				_viga(c if i%2 == 0 else a,b if i%2 == 0 else d,0.12,cor)
				_viga(a,c,0.18,VERMELHO)
		if not _longe:
			var p := giro*Vector3(0,h-6.35,1.52)
			_caixa(p,Vector3(0.54,2.83,0.39),CREME,"metal",false,giro)
			_viga(p,p-giro.z*1.1,0.12,ACO)
			var q := giro*Vector3(0,h*0.56,2.34)
			_tubo(q,q+giro.z*0.48,0.92,CREME,12,0.72)
	for f: float in ([0.31,0.67,1.0] if pico else [0.67,1.0]):
		var w := lerpf(pes,0.57,f)+0.94
		var y := (h-5)*f
		_caixa(Vector3(0,y,0),Vector3(2*w,0.28,2*w),ACO,"metal",true)
		if not _longe:
			for i in 4:
				var giro := Basis(Vector3.UP,i*PI*0.5)
				_caixa(giro*Vector3(0,y+1.14,w),Vector3(2*w,0.09,0.09),VERMELHO,"metal",false,giro)
				_solido(giro*Vector3(0,y+0.665,w),Vector3(2*w+0.09,1.05,0.09),giro)
				for k in range(-1,2):
					_caixa(giro*Vector3(k*w,y+0.64,w),Vector3(0.09,1,0.09),FERRO,"metal")
	_viga(Vector3.UP*(h-5),Vector3.UP*(h-0.44),0.29,VERMELHO)
	_tubo(Vector3.UP*(h-0.57),Vector3.UP*h,0.32,Color("ff2121"),8,-1,"luz")

func _cerca() -> void:
	for s: int in [-1,1]:
		_caixa(Vector3(s*1.94,1.28,0),Vector3(0.12,2.56,0.14),ACO,"metal")
		_caixa(Vector3(0,1.13+s*1.04,0),Vector3(4,0.083,0.09),FERRO,"metal")
	_solido(Vector3(0,1.26,0),Vector3(4,2.52,0.13))
	for i in 2:
		_caixa(Vector3(0,2.32+i*0.17,0),Vector3(4,0.033,0.036),ACO,"metal")
	var passo := 0.6 if _longe else 0.25
	for i in range(1,ceili(6.0/passo)):
		var x := i*passo-4.0
		for s: int in [-1,1]:
			var a := maxf(-2.0,x)
			var b := minf(2.0,x+2.0)
			_viga(Vector3(a*s,0.13+a-x,0),Vector3(b*s,0.13+b-x,0),0.022,FERRO)
