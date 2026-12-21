@tool
class_name KitConstrucao
extends ModulosConstrucao
## Módulos arquitetônicos. A origem de uma parede é o centro da sua base.
const PEITORIL := 0.95
const VERGA := 2.64
const LANCE := 6.0
const LARGURA := 2.1
var reboco := OSSO
var madeira := CEDRO
var friso := JADE

func moldura(p: Vector3, b: Basis, l: float, base: float, topo: float) -> void:
	var altura := topo-base
	for s: float in LADOS:
		var lateral := p+b.x*s*(l*0.5+0.071)
		caixa(lateral+U*(base+altura*0.5),Vector3(0.15,altura,0.33),madeira,b)
		caixa(lateral+b.z*0.18+U*(base+altura*0.5),Vector3(0.045,altura,0.045),MEL,b)
	caixa(p+U*(topo+0.08),Vector3(l+0.52,0.16,0.42),madeira,b)
	caixa(p+U*(topo+0.17)+b.z*0.09,Vector3(l+0.62,0.055,0.39),friso,b)
	if base > 0:
		caixa(p+U*(base-0.075),Vector3(l+0.48,0.15,0.44),madeira,b)
		caixa(p+U*(base-0.03)+b.z*0.23,Vector3(l+0.45,0.055,0.055),MEL,b)
	else:
		for s: float in LADOS:
			caixa(p+b.x*s*(l*0.5+0.09)+U*0.21,Vector3(0.25,0.42,0.41),NOITE,b)

## Cada letra descreve um trecho de largura igual. P = porta, J = janela, M = maciço.
func parede(p: Vector3, b: Basis, l: float, desenho: String, interna := false) -> void:
	var passo := l/desenho.length()
	var esp := 0.15 if interna else ESP
	var cor := PAPEL if interna else reboco
	var inicio := -l*0.5
	var fim := l*0.5
	var h := H-ESP
	var anterior := lote
	lote = DENTRO if interna else CASCA
	var grupo := lote
	for i in desenho.length():
		var tipo := desenho[i]
		if tipo == "M":
			continue
		var porta := tipo == "P"
		var largura := minf(2.35 if porta else 2.55,passo-0.68)
		assert(largura >= (1.3 if porta else 1.2))
		var x := -l*0.5+passo*(i+0.5)
		var base := 0.0 if porta else PEITORIL
		var meio := p+b.x*x
		var ate := x-largura*0.5
		caixa(p+b.x*((inicio+ate)*0.5)+U*(h*0.5),Vector3(ate-inicio,h,esp),cor,b,true)
		inicio = x+largura*0.5
		if not porta:
			caixa(meio+U*base*0.5,Vector3(largura,base,esp),cor,b,true)
		caixa(meio+U*((VERGA+h)*0.5),Vector3(largura,h-VERGA,esp),cor,b,true)
		vaos.append({"pe": meio+U*base, "normal": b.z, "largura": largura, "altura": VERGA-base, "porta": porta})
		lote = DENTRO if interna else FINO
		moldura(meio,b,largura,base,VERGA)
		lote = grupo
	caixa(p+b.x*((inicio+fim)*0.5)+U*(h*0.5),Vector3(fim-inicio,h,esp),cor,b,true)
	lote = DENTRO if interna else FINO
	caixa(p+U*(h-0.17),Vector3(l+0.18,0.34,esp+0.18),madeira,b)
	for i in desenho.length():
		var meio := p+b.x*(passo*(i+0.5)-l*0.5)
		if desenho[i] != "P":
			caixa(meio+U*0.21,Vector3(passo,0.42,esp+0.07),friso,b)
			caixa(meio+U*0.44,Vector3(passo,0.045,esp+0.09),madeira,b)
		if i > 0 and not interna:
			var pilastra := meio-b.x*passo*0.5+b.z*0.14
			caixa(pilastra+U*h*0.5,Vector3(0.23,h,0.26),madeira,b)
			caixa(pilastra+U*(h-0.48),Vector3(0.39,0.17,0.38),friso,b)
	lote = anterior

func fachada(y: float, w: float, d: float, frente: String, fundo: String, lados: String) -> void:
	for i in 4:
		var b := Basis(U,i*PI/2)
		var l := w if i%2 == 0 else d
		var p := U*y+b.z*(d if i%2 == 0 else w)*0.5
		parede(p,b,l,[frente,lados,fundo,lados][i])
		coluna(p+b.x*l*0.5,H,0.48,madeira,false)

func piso(p: Vector3, w: float, d: float, cor := MEL) -> void:
	caixa(p-U*ESP*0.5,Vector3(w,ESP,d),cor,ID,true)

## A face inferior da laje serve de teto. O recorte acompanha o lance inteiro.
func laje(y: float, w: float, d: float, x: float, aberta: bool, cor: Color) -> void:
	lote = CASCA
	if aberta:
		var furo := LARGURA+0.3
		for s: float in LADOS:
			var borda := x+s*furo*0.5
			var l := w*0.5-s*borda
			piso(Vector3(borda+s*l*0.5,y,0),l,d,cor)
			piso(Vector3(x,y,s*(d+LANCE)*0.25),furo,(d-LANCE)*0.5,cor)
	else:
		piso(U*y,w,d,cor)
	lote = FINO
	for s: float in LADOS:
		caixa(Vector3(0,y-0.109,s*d*0.5),Vector3(w+0.44,0.22,0.44),friso)
		caixa(Vector3(s*w*0.5,y-0.109,0),Vector3(0.44,0.22,d),friso)

func teto(p: Vector3, w: float, d: float) -> void:
	lote = DENTRO
	caixa(p-U*0.055,Vector3(w-0.12,0.11,d-0.12),OSSO)
	for s: float in LADOS:
		caixa(p+Z*s*(d*0.5-0.08)-U*0.13,Vector3(w,0.215,0.16),madeira)
		caixa(p+X*s*(w*0.5-0.08)-U*0.13,Vector3(0.16,0.215,d-0.32),madeira)
	caixa(p-U*0.16,Vector3(w*0.56,0.12,0.68),NOITE)
	caixa(p-U*0.235,Vector3(w*0.51,0.05,0.55),Color("ffffce"))

func corrimao(a: Vector3, fim: Vector3, cor: Color, bloquear := true, h := 1.0) -> void:
	viga(a+U*h,fim+U*h,0.16,0.13,cor)
	viga(a+U*(h-0.1),fim+U*(h-0.1),0.10,0.06,OURO)
	viga(a+U*0.23,fim+U*0.23,0.1,0.1,cor)
	var n := ceili(a.distance_to(fim)/0.83)
	for i in n+1:
		var p := a.lerp(fim,float(i)/n)
		caixa(p+U*h*0.5,Vector3(0.1,h,0.1),cor)
	if bloquear:
		var v := fim-a
		var plano := Vector3(v.x,0,v.z)
		var b := Basis(U,-atan2(plano.z,plano.x))
		# Um paralelepípedo vertical também nas laterais inclinadas.
		if absf(v.y)<0.01:
			colisor((a+fim)*0.5+U*h*0.5,Vector3(plano.length(),h,0.13),b)
		else:
			var eixo := v.normalized()
			var normal := eixo.cross(U).normalized()
			colisor((a+fim)*0.5+U*0.5,Vector3(v.length(),0.85,0.12),Basis(eixo,normal.cross(eixo),normal))

func escada(a: Vector3, fim: Vector3, largura := LARGURA, cor := MEL) -> void:
	var v := fim-a
	var n := ceili(v.y/0.24)
	var passo := v/n
	var dir := Vector3(v.x,0,v.z).normalized()
	var b := Basis(U.cross(dir),U,dir)
	# A caixa acompanha a inclinação. A face superior coincide com os patamares.
	var rampa := Basis(b.x,v.normalized().cross(b.x),v.normalized())
	colisor((a+fim)*0.5-rampa.y*0.09,Vector3(largura,0.18,v.length()+0.08),rampa)
	for i in n:
		var p := a+passo*(i+0.5)
		caixa(p-U*0.08,Vector3(largura,passo.y+0.16,passo.dot(dir)),cor,b)
		caixa(p+U*(passo.y*0.5-0.03)-dir*passo.dot(dir)*0.47,Vector3(largura,0.062,0.065),madeira,b)
	for s: float in LADOS:
		var delta := b.x*s*(largura*0.5+0.01)
		corrimao(a+delta,fim+delta,madeira)
	escadas.append({"a":a,"fim":fim,"n":n,"largura":largura})

func lance(y: float, x: float, primeiro := true) -> void:
	lote = DENTRO
	if primeiro:
		# O fechamento triangular evita um espaço baixo sob o primeiro lance.
		var canto := Vector3(x,y,-LANCE*0.5)
		var frente := canto+Z*(LANCE-0.33)
		var alto := canto+U*(H-0.2)
		var pontos := PackedVector3Array()
		for s: float in LADOS:
			var dx := X*s*LARGURA*0.5
			face(canto+dx,frente+dx,alto+dx,alto+dx,X*s,madeira)
			pontos.append_array([canto+dx,frente+dx,alto+dx])
		var forma := ConvexPolygonShape3D.new()
		forma.points = pontos
		formas.append([Transform3D.IDENTITY,forma])
		caixa((canto+alto)*0.5,Vector3(LARGURA,H-0.2,0.07),madeira)
		for j in 7:
			caixa(canto+Vector3(0.28*(j-3),1.65,-0.05),Vector3(0.1,3.3,0.06),MEL)
	escada(Vector3(x,y,LANCE*0.5),Vector3(x,y+H,-LANCE*0.5))
	for s: float in LADOS:
		var p := Vector3(x+s*(LARGURA*0.5+0.15),y+H,0)
		corrimao(p-Z*LANCE*0.5,p+Z*LANCE*0.5,madeira)
	lote = FINO

func varanda(p: Vector3, b: Basis, w: float, d: float) -> void:
	chanfro(p+b.z*d*0.5-U*0.115,Vector3(w,0.23,d),0.22,madeira,b,true)
	corrimao(p+b.z*d-b.x*w*0.5,p+b.z*d+b.x*w*0.5,friso)
	for s: float in LADOS:
		var a := p+b.x*s*w*0.5
		corrimao(a,a+b.z*d,friso)
		viga(a-b.x*s*0.3-U*0.95,a-b.x*s*0.3+b.z*d*0.78-U*0.15,0.18,0.22,madeira)

func plano(y: float, w: float, d: float) -> void:
	for i in 4:
		var b := Basis(U,i*PI/2)
		var l := w if i%2 == 0 else d
		var p := U*y+b.z*(d if i%2 == 0 else w)*0.5
		lote = CASCA
		caixa(p+U*0.31,Vector3(l,0.62,0.32),friso,b,true)
		lote = FINO
		caixa(p+U*0.64,Vector3(l+0.4,0.11,0.46),madeira,b)
		caixa(p+U*0.55+b.z*0.17,Vector3(l,0.06,0.04),GELO,b)

func duas_aguas(p: Vector3, b: Basis, w: float, d: float, h: float, cor: Color) -> void:
	lote = CASCA
	for s: float in LADOS:
		var beira := p+b.x*s*w*0.5
		viga(beira,p+U*h,d,0.22,cor,true)
		var q := p+b.z*s*(d*0.5-0.25)
		face(q-b.x*w*0.44,q+b.x*w*0.44,q+U*h,q+U*h,b.z*s,reboco)
		for lado: float in LADOS:
			var ponta := p+b.z*lado*d*0.5
			viga(ponta+b.x*s*w*0.5,ponta+U*h,0.16,0.29,madeira)
	lote = FINO
	caixa(p+U*h,Vector3(0.32,0.24,d+0.38),friso,b)

## A curvatura combina a flecha das águas e a elevação nos quatro espigões.
func _beiral(p: Vector3, b: Basis, l: float, d: float, miolo: Vector2, h: float, u: float, t: float) -> Vector3:
	var x := lerpf(l,miolo.x,t)*u
	var z := lerpf(d,miolo.y,t)
	var y := h*(0.27*t+0.73*t*t)+0.52*pow(absf(u),5)*pow(1.0-t,2)
	return p+b*Vector3(x,y,z)

func japones(p: Vector3, w: float, d: float, h: float, centro: Vector2, cor: Color) -> void:
	for i in 4:
		var b := Basis(U,i*PI/2)
		var l := (w if i%2 == 0 else d)*0.5
		var fundo := (d if i%2 == 0 else w)*0.5
		var miolo := (centro if i%2 == 0 else Vector2(centro.y,centro.x))*0.5
		for j in 10:
			var u := j/5.0-1
			var a := _beiral(p,b,l,fundo,miolo,h,u,0)
			var c := _beiral(p,b,l,fundo,miolo,h,u+0.2,0)
			lote = FINO
			viga(a-U*0.21,c-U*0.21,0.23,0.26,madeira)
			viga(a-U*0.065,c-U*0.065,0.29,0.07,OURO)
			for k in 3:
				var f := _beiral(p,b,l,fundo,miolo,h,u,(k+1)/3.0)
				var g := _beiral(p,b,l,fundo,miolo,h,u+0.2,(k+1)/3.0)
				lote = CASCA
				var n := (c-a).cross(f-a).normalized()
				face(a,c,g,f,n,cor.lightened(k*0.035))
				lote = FINO
				face(a-U*0.14,c-U*0.14,g-U*0.14,f-U*0.14,-n,NOITE)
				if k == 0:
					face(a,c,c-U*0.14,a-U*0.14,b.z,TINTA)
				# Nervuras de telha com duas faces abertas na parte oculta.
				var lateral := b.x*0.07
				face(a-lateral,a+U*0.085,f+U*0.085,f-lateral,n-b.x*0.48,TINTA)
				face(a+lateral,a+U*0.085,f+U*0.085,f+lateral,n+b.x*0.48,PEDRA)
				if j == 0:
					viga(a+U*0.1,f+U*0.1,0.22,0.17,NOITE)
				a = f
				c = g
		# Uma placa inclinada por água, com largura interpolada entre beiral e cumeeira.
		var pontos := PackedVector3Array()
		for s: float in LADOS:
			for t: float in [0.0,1.0]:
				var q := p+b*Vector3(lerpf(l,miolo.x,t)*s,h*t-0.06,lerpf(fundo,miolo.y,t))
				pontos.append(q)
				pontos.append(q-U*0.16)
		var forma := ConvexPolygonShape3D.new()
		forma.points = pontos
		formas.append([Transform3D.IDENTITY,forma])
		var ponta := _beiral(p,b,l,fundo,miolo,h,-1,0)
		disco(ponta+U*0.12,0.19,0.52,OURO,ID,8)
		disco(ponta+U*0.41,0.11,0.14,NOITE,ID,8)
	# Apenas a cumeeira é fechada. Nos andares inferiores o centro é o salão.
	if centro.y < 1.0:
		lote = CASCA
		chanfro(p+U*h,Vector3(centro.x+0.3,0.24,centro.y+0.3),0.14,cor)
		lote = FINO

func portao(p: Vector3, w: float) -> void:
	lote = CASCA
	for s: float in LADOS:
		coluna(p+X*s*(w*0.5+0.28),3.45,0.56,madeira)
	caixa(p+U*2.97,Vector3(w+2,0.34,0.58),madeira,ID,true)
	caixa(p+U*3.27,Vector3(w+2.38,0.13,0.75),OURO)
	vaos.append({"pe":p,"normal":Z,"largura":w,"altura":2.8,"porta":true})
	japones(p+U*3.56,w+3.15,2.65,0.88,Vector2(w+1.0,0.35),NOITE)

func _cadeira() -> void:
	chanfro(U*0.48,Vector3(0.56,0.1,0.54),0.095,MEL)
	chanfro(U*0.85+Z*0.23,Vector3(0.57,0.34,0.09),0.035,madeira)
	for s: float in LADOS:
		caixa(X*s*0.2+U*0.45+Z*0.2,Vector3(0.055,0.9,0.055),TINTA)
		caixa(X*s*0.2+U*0.23-Z*0.18,Vector3(0.055,0.46,0.055),TINTA)

func _mesa() -> void:
	# Contato pintado sob as pernas. O contorno segue o conjunto inteiro.
	var c := Color("b17652")
	var a := Vector3(-0.62,0.006,-0.34)
	face(a,a+X*1.24,a+Vector3(1.24,0,1.26),a+Z*1.26,U,c)
	chanfro(U*0.78,Vector3(1.25,0.1,0.74),0.085,MEL)
	caixa(U*0.64,Vector3(1.13,0.18,0.62),madeira)
	for s: float in LADOS:
		caixa(X*s*0.48+U*0.31,Vector3(0.07,0.62,0.53),TINTA)
	caixa(Vector3(-0.21,0.86,0),Vector3(0.41,0.06,0.31),JADE,Basis(U,0.23))
	caixa(Vector3(-0.21,0.899,0),Vector3(0.38,0.02,0.28),OSSO,Basis(U,0.23))

func carteira(p: Vector3, b := ID) -> void:
	repetir("Mesas",p,b,_mesa)
	repetir("Cadeiras",p+b.z*0.66,b,_cadeira)
	colisor(p+U*0.44+b.z*0.19,Vector3(1.2,0.88,1.12),b)

func _estante() -> void:
	caixa(Vector3(0,1.12,-0.22),Vector3(2.52,2.24,0.08),NOITE)
	for s: float in LADOS:
		caixa(Vector3(s*1.24,1.12,0),Vector3(0.1,2.24,0.55),madeira)
	for i in 5:
		caixa(U*(0.08+0.52*i),Vector3(2.6,0.11,0.57),MEL)
		if i == 4:
			break
		for j in 13:
			var h := 0.29+0.04*((j*7+i)%4)
			var cor: Color = [LACA,OSSO,JADE,OURO,TINTA,ROSA][(i*7+j*5+j/3)%6]
			var p := Vector3(-1.08+j*0.18,0.135+0.52*i,0.02)
			# Lombadas, etiquetas e páginas superiores. As costas ficam ocultas.
			var a := p+Z*0.185-X*0.083
			var fim := a+X*0.166
			face(a,fim,fim+U*h,a+U*h,Z,cor)
			face(a+U*h,fim+U*h,fim+U*h-Z*0.37,a+U*h-Z*0.37,U,OSSO)
			var faixa := a+U*h*0.69+Z*0.004+X*0.016
			face(faixa,faixa+X*0.13,faixa+X*0.13+U*0.04,faixa+U*0.04,Z,OSSO)

func estante(p: Vector3, b := ID) -> void:
	repetir("Estantes",p,b,_estante)
	colisor(p+U*1.12,Vector3(2.6,2.24,0.55),b)

func _lanterna() -> void:
	disco(U*0.49,0.033,0.52,NOITE,ID,6)
	disco(Vector3.ZERO,0.26,0.56,Color("ff8c42"))
	for s: float in LADOS:
		disco(U*s*0.32,0.19,0.1,NOITE,ID,8)
		disco(U*s*0.17,0.266,0.03,OURO,ID,8)
	disco(Vector3.ZERO,0.268,0.18,Color("fff5a2"))

func lanterna(p: Vector3) -> void:
	repetir("LuminariasInternas" if lote == DENTRO else "Lanternas",p,ID,_lanterna)
