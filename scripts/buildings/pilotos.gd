@tool
extends KitConstrucao
## Plantas independentes. Todo o mobiliário e os símbolos são desenhados no próprio kit.
const VERTICAL := Basis(Vector3.RIGHT, PI/2)
const AZUL := Color("2267b0")
const PISCINA := Color("29bfc1")
const VINHO := Color("76243b")
const PISO := Color("d49c66")

func gerar(tipo: String) -> Dictionary:
	match tipo:
		"biblioteca": _biblioteca()
		"escola": _escola()
		"castelo": _castelo()
	return finalizar()

func _tapete(p: Vector3, w: float, d: float, cor: Color) -> void:
	chanfro(p+U*0.012,Vector3(w,0.02,d),0.24,cor)
	for s: float in LADOS:
		caixa(p+X*s*(w*0.5-0.16)+U*0.025,Vector3(0.065,0.01,d-0.42),OURO)
		caixa(p+Z*s*(d*0.5-0.17)+U*0.025,Vector3(w-0.32,0.01,0.07),OURO)

func _painel(p: Vector3, r: float, cor: Color, relogio := false) -> void:
	disco(p,r,0.33,NOITE,VERTICAL,32)
	disco(p+Z*0.17,r*0.9,0.08,OURO,VERTICAL,32)
	disco(p+Z*0.23,r*0.82,0.09,cor,VERTICAL,32)
	var c := p+Z*0.32
	if relogio:
		for i in 12:
			var b := Basis(Z,i*PI/6)
			caixa(c+b.y*r*0.68,Vector3(0.068,0.16,0.06),TINTA,b)
		viga(c,c+Vector3(-0.44,0.27,0)*r,0.08,0.085,NOITE)
		viga(c,c+Vector3(0.38,0.47,0)*r,0.08,0.075,NOITE)
		disco(c+Z*0.05,r*0.1,0.08,LACA,VERTICAL)
	else:
		# Livro aberto com duas páginas em relevo e marcador central.
		for s: float in LADOS:
			for i in 2:
				var a := c+U*r*(-0.37+i*0.1)+Z*i*0.06
				var b := a+X*s*r*0.59+U*r*0.17
				face(a,b,b+U*r*0.48,a+U*r*0.48,Z,OURO if i==0 else PAPEL)
			viga(c+X*s*0.22*r+U*0.39*r,c+X*s*0.32*r+U*0.58*r,0.07,0.065,GELO)
		caixa(c+Z*0.1-U*r*0.05,Vector3(0.055,r*0.64,0.04),NOITE)

func _vaso() -> void:
	chanfro(U*0.3,Vector3(1.26,0.6,1.26),0.24,TINTA)
	chanfro(U*0.56,Vector3(1.34,0.14,1.34),0.27,MEL)
	chanfro(U*0.64,Vector3(1.15,0.07,1.15),0.23,NOITE)
	for i in 11:
		var b := Basis(U,i*2.4)*Basis(X,0.24+i*0.085)
		var p := U*0.6
		var meio := p+b.y*0.54
		var topo := p+b.y*(1.17-0.035*i)+b.z*0.18
		var cor: Color = [Color("339873"),Color("8bc958"),Color("1c6763")][i%3]
		for s: float in LADOS:
			face(p,meio+b.x*s*0.21,topo,meio+b.z*0.095,b.z*s,cor)
			face(p,meio+b.x*s*0.21,topo,meio+b.z*0.095,-b.z*s,cor)

func _planta(p: Vector3) -> void:
	repetir("Jardineiras" if lote != DENTRO else "Vasos",p,ID,_vaso)
	colisor(p+U*0.31,Vector3(1.22,0.62,1.22))

func _biblioteca() -> void:
	madeira = NOITE
	friso = JADE
	reboco = Color("f9dca6")
	for i in 2:
		var y := H*i
		laje(y,20,14,6.5,i>0,Color("ab704c"))
		fachada(y,20,14,"JJPJJ" if i==0 else "JJMJJ","JMPMM" if i==0 else "JMJMM","JJJJ")
		lance(y,6.5,i==0)
		andares.append(Vector3(2,y,4))
		lote = DENTRO
		_assoalho(Vector3(-2.37,y,0),15.12,13.8,PISO)
		_tapete(Vector3(0,y,0),3.3,13.84,JADE)
		for z: float in [-4.6,0.0,4.6]:
			teto(Vector3(-2,y+H-ESP,z),13.6,4.5)
		for x: float in [-7.8,-4.65,2.85]:
			estante(Vector3(x,y,-6.32))
		for z: float in [-3.85,-0.72]:
			estante(Vector3(-6.45,y,z))
			estante(Vector3(-6.45,y,z-0.58),Basis(U,PI))
		for z: float in [-1.8,1.7]:
			for s: float in LADOS:
				carteira(Vector3(3.25,y,z+0.38*s),Basis(U,0 if s>0 else PI))
		for x: float in [-7.4,-4.1]:
			carteira(Vector3(x,y,3.8))
			lanterna(Vector3(x,y+2.62,3.8))
		if i == 0:
			chanfro(Vector3(-2.55,0.52,1.72),Vector3(3.12,1.04,1.02),0.22,JADE,ID,true)
			chanfro(Vector3(-2.55,1.065,1.72),Vector3(3.28,0.14,1.15),0.21,MEL)
			caixa(Vector3(-2.55,0.77,2.24),Vector3(2.52,0.06,0.05),GELO)
			caixa(Vector3(-2.1,1.34,1.72),Vector3(0.12,0.4,0.09),NOITE)
			chanfro(Vector3(-2.1,1.56,1.72),Vector3(0.81,0.12,0.5),0.06,TINTA,VERTICAL)
		_planta(Vector3(8.68,y,4.98))
		_planta(Vector3(-8.56,y,5.57))
		ponto(Vector3(-3.05,y,-2.5))
		ponto(Vector3(3,y,4.88))
		ponto(Vector3(-6,y,-1.99),true)
		lote = FINO
		# Molduras de cobre em balanço, com lâminas verticais nas quinas.
		for s: float in LADOS:
			var p := Vector3(s*6,y+2.91,7.26)
			chanfro(p,Vector3(7.88,0.2,1.05),0.27,CEDRO)
			chanfro(p+U*0.11,Vector3(7.89,0.075,1.09),0.29,OURO)
			for j in 3:
				var q := Vector3(s*(9.54-j*0.26),y+H*0.5,7.31)
				chanfro(q,Vector3(0.16,H,0.67),0.054,MEL,Basis(U,s*0.27))
	laje(H*2,20,14,6.5,true,PISO)
	plano(H*2,20,14)
	andares.append(Vector3(2,H*2,4))
	ponto(Vector3(-5,H*2,0))
	# Pérgola e banco do terraço.
	for s: float in LADOS:
		for t: float in LADOS:
			coluna(Vector3(-5+s*3,H*2,t*2.15),2.9,0.24,NOITE)
		caixa(Vector3(-5,H*2+2.83,s*2.15),Vector3(6.9,0.24,0.22),JADE)
	for j in 12:
		caixa(Vector3(-8.3+j*0.6,H*2+3,0),Vector3(0.26,0.15,5.18),MEL)
	_banco(Vector3(-5,H*2,1.52),ID)
	_banco(Vector3(-5,H*2,-1.52),Basis(U,PI))
	for s: float in LADOS:
		_planta(Vector3(-8.1,H*2,s*4.65))
	lote = CASCA
	chanfro(Vector3(0,5.56,7.28),Vector3(4.25,5.22,1.08),0.46,JADE)
	chanfro(Vector3(0,3.12,8.27),Vector3(6.64,0.46,3.27),0.62,NOITE,ID,true)
	lote = FINO
	chanfro(Vector3(0,3.39,8.27),Vector3(6.78,0.14,3.34),0.64,OURO)
	for s: float in LADOS:
		coluna(Vector3(s*2.62,0,9.12),3.04,0.36,CEDRO)
		_planta(Vector3(s*4.25,0,8.48))
		for j in 3:
			caixa(Vector3(s*(1.47+j*0.19),5.65,7.83),Vector3(0.084,4.85,0.17),MEL)
	for j in 8:
		caixa(Vector3(-2.17+j*0.62,2.88,8.32),Vector3(0.24,0.1,2.55),MEL)
	_painel_livro()

func _painel_livro() -> void:
	_painel(Vector3(0,5.82,7.94),1.48,JADE)
	lote = BRILHO
	chanfro(Vector3(0,3.04,8.29),Vector3(6.7,0.07,3.32),0.63,GELO)
	for s: float in LADOS:
		caixa(Vector3(s*6,6.87,7.28),Vector3(7.74,0.085,0.13),GELO)

func _armario() -> void:
	chanfro(U*1.04,Vector3(0.69,2.08,0.61),0.055,NOITE)
	caixa(Vector3(0,1.05,0.315),Vector3(0.64,1.99,0.065),AZUL)
	for i in 3:
		caixa(Vector3(0,1.73+i*0.08,0.35),Vector3(0.36,0.037,0.04),NOITE)
	caixa(Vector3(-0.19,1.15,0.39),Vector3(0.075,0.27,0.09),OURO)
	caixa(Vector3(0,1.56,0.36),Vector3(0.26,0.11,0.02),PAPEL)

func _escola() -> void:
	reboco = Color("ffe8bc")
	madeira = Color("77413a")
	friso = AZUL
	for i in 2:
		var y := i*H
		laje(y,24,14,9,i>0,Color("bd855e"))
		fachada(y,24,14,"JJJPJJJ" if i==0 else "JJJMJJJ","PJMMMMMJ" if i==0 else "JJMMMMMJ","JMMP" if i==0 else "JMMJ")
		if i==0:
			lance(y,9)
		andares.append(Vector3(1,y,4.5))
		for x: float in [-7.5,1.5]:
			parede(Vector3(x,y,2),ID,9,"PMM",true)
			parede(Vector3(x+4.5,y,-2.5),Basis(U,PI/2),9,"M",true)
			lote = DENTRO
			_assoalho(Vector3(x,y,-2.5),8.86,8.83,Color("e7b87d"))
			_mural(Vector3(x+4.36,y+1.93,-2.3),Basis(U,-PI/2),true)
			for lado: float in LADOS:
				teto(Vector3(x,y+H-ESP,-2.5+lado*2.13),8.81,4.2)
			var quadro := Vector3(x,y+1.68,-6.76)
			caixa(quadro,Vector3(5.36,1.82,0.12),CEDRO)
			caixa(quadro+Z*0.085,Vector3(5.13,1.59,0.07),Color("236359"))
			caixa(quadro-U*0.88,Vector3(5.6,0.1,0.42),MEL)
			# Giz, esquema de uma órbita e contas no quadro.
			for j in 5:
				caixa(quadro+Vector3(-1.44,0.48-j*0.21,0.126),Vector3(1.3+(j%3)*0.24,0.029,0.018),OSSO)
			for j in 12:
				var b := Basis(Z,TAU*j/12)
				caixa(quadro+Vector3(1.2,0,0.13)+b.y*0.55,Vector3(0.29,0.032,0.018),OSSO,b)
			disco(quadro+Vector3(1.2,0,0.13),0.18,0.025,OURO,VERTICAL)
			for fila in 3:
				for j in 3:
					carteira(Vector3(x-2.25+j*2.25,y,-4.4+fila*2.08))
			ponto(Vector3(x+3.55,y,-2.4))
			ponto(Vector3(x-1.15,y,0.4),true)
		lote = DENTRO
		_tapete(Vector3(0,y,4.54),23.6,2.2,AZUL)
		for j in 6:
			repetir("Armarios",Vector3(-7.85+j*0.71,y,2.49),ID,_armario)
		colisor(Vector3(-6.08,y+1.04,2.49),Vector3(4.25,2.08,0.67))
		for x: float in [-8,-3,2,7]:
			teto(Vector3(x,y+H-ESP,4.6),4.8,3.28)
		lote = FINO
		ponto(Vector3(-2,y,5.5))
		for s: float in LADOS:
			chanfro(Vector3(s*7.11,y+2.94,7.31),Vector3(10.52,0.16,1.06),0.31,AZUL)
			for j in 3:
				var x := s*(3.43+j*3.43)
				caixa(Vector3(x,y+1.58,7.27),Vector3(0.38,3.16,0.42),LACA)
				caixa(Vector3(x,y+1.58,7.5),Vector3(0.095,3.16,0.065),OURO)
	laje(2*H,24,14,0,false,OSSO)
	duas_aguas(U*7.35,Basis(U,PI/2),15.9,25.7,1.87,AZUL)
	lote = CASCA
	chanfro(Vector3(0,6.55,7.39),Vector3(3.64,7.18,1.65),0.35,LACA)
	chanfro(Vector3(0,3.07,8.06),Vector3(6.26,0.32,2.67),0.33,AZUL,ID,true)
	lote = FINO
	_painel(Vector3(0,8.09,8.27),1.32,PAPEL,true)
	duas_aguas(Vector3(0,10.15,7.24),ID,4.6,3.1,0.92,AZUL)
	for s: float in LADOS:
		coluna(Vector3(s*2.38,0,8.8),3.05,0.39,LACA)
		caixa(Vector3(s*1.38,5.13,8.23),Vector3(0.09,3.72,0.08),OURO)
		for j in 4:
			caixa(Vector3(s*(0.23+0.27*j),5.04,8.26),Vector3(0.14,2.38,0.16),MEL)
		_planta(Vector3(s*3.7,0,8.3))
	# Fileiras de telhas, cumeeira e emblemas nos oitões.
	for s: float in LADOS:
		for i in range(1,9):
			var q := Vector3(0,9.34-i*1.87/9,s*i*7.95/9)
			caixa(q,Vector3(25.68,0.066,0.094),Color("3f85bd"))
		var b := Basis(U,s*PI/2)
		var eixo := X*s*12.72+U*8.03
		disco(eixo,0.61,0.19,AZUL,b*VERTICAL,16)
		disco(eixo+b.z*0.12,0.42,0.09,OURO,b*VERTICAL,16)
		for j in 3:
			caixa(Vector3(s*(4.1+j*2.1),8.61,3.1),Vector3(1.72,0.13,2.1),TINTA,Basis(X,0.23))
			caixa(Vector3(s*(4.1+j*2.1),8.69,3.1),Vector3(1.59,0.04,1.95),Color("5ab3c9"),Basis(X,0.23))
	# Praça de recreio, quadra pintada e dois bancos com floreiras.
	lote = CASCA
	chanfro(Vector3(0,-0.09,12.8),Vector3(24,0.18,11.6),0.86,Color("d9b79c"),ID,true)
	lote = FINO
	_tapete(Vector3(-5,0,13.4),10.5,7.52,PISCINA)
	for j in 24:
		var b := Basis(U,TAU*j/24)
		caixa(Vector3(-5,0.034,13.4)+b.z*1.41,Vector3(0.38,0.014,0.07),PAPEL,b)
	caixa(Vector3(-5,0.032,13.4),Vector3(0.07,0.015,7.2),PAPEL)
	lote = CASCA
	_cerejeira(Vector3(9.43,0,13.3))
	lote = FINO
	for z: float in [11,16]:
		_banco(Vector3(5.7,0,z),Basis(U,PI) if z<12 else ID)
		_planta(Vector3(9.65,0,z))
		ponto(Vector3(6,0,z-0.95),true)

func _pedras(p: Vector3, b: Basis, w: float, h: float) -> void:
	lote = CASCA
	caixa(p+U*h*0.5,Vector3(w,h,0.62),TINTA,b,true)
	lote = FINO
	var n := ceili(w/1.8)
	for i in 3:
		var passo := w/(n+0.5*(i%2))
		for j in n+i%2:
			var larg := passo*0.5 if i%2 and j == 0 else passo
			var x := w*-0.5+maxf(0,j-0.5*(i%2))*passo+larg*0.5
			var cor: Color = [PEDRA,Color("8492aa"),Color("536381"),Color("748095")][(i*7+j*3+j/2)%4]
			chanfro(p+b.x*x+b.z*0.32+U*h*(i+0.5)/3,Vector3(larg-0.035,0.15,h/3-0.033),0.09,cor,b*VERTICAL)
	caixa(p+U*(h-0.06),Vector3(w+0.1,0.12,0.84),NOITE,b)

func _estandarte() -> void:
	caixa(U*0.03,Vector3(1.3,2.64,0.075),VINHO)
	caixa(U*1.4,Vector3(1.67,0.13,0.16),OURO)
	for s: float in LADOS:
		caixa(X*s*0.55+Z*0.05,Vector3(0.04,2.56,0.035),MEL)
	for i in 5:
		var b := Basis(Z,i*TAU/5)
		disco(Z*0.07+b.y*0.27,0.164,0.045,OURO,VERTICAL,8)
	disco(Z*0.09,0.13,0.04,PAPEL,VERTICAL,8)
	for i in 4:
		caixa(Vector3(-0.45+i*0.3,-1.41,0),Vector3(0.13,0.28,0.08),OURO)

func _castelo() -> void:
	madeira = Color("9e292f")
	friso = LACA
	reboco = PAPEL
	var base := 1.8
	lote = CASCA
	piso(U*base,26,22,PEDRA)
	for i in 4:
		var b := Basis(U,i*PI/2)
		# Enterrar o rodapé da muralha mesmo com a folga entre piso e terreno.
		_pedras(b.z*(10.75 if i%2==0 else 12.75)-U*0.1,b,26 if i%2==0 else 22,base+0.1)
	for s: float in LADOS:
		_pedras(Vector3(s*7.86,base,10.55),ID,10.28,1.05)
		corrimao(Vector3(s*12.65,base,-10.55),Vector3(s*12.65,base,10.55),madeira)
		_planta(Vector3(s*8,base,9.42))
	corrimao(Vector3(-12.65,base,-10.55),Vector3(12.65,base,-10.55),madeira)
	lote = CASCA
	escada(Vector3(0,0,15),Vector3(0,base,11),4.8,PEDRA)
	portao(Vector3(0,base,10.51),4.8)
	for i in 3:
		var y := base+i*H
		var w := 22.0-4*i
		var d := 18.0 if i==0 else (14.0 if i==1 else 12.0)
		if i>0:
			laje(y,w+1.1,d+1.1,4.38,true,PISO)
		fachada(y,w,d,"JMPMJ","JMPMJ" if i==0 else "JMJMJ","JMJ")
		andares.append(Vector3(0,y,3.92))
		if i<2:
			lance(y,4.38,i==0)
			japones(U*(y+3.01),w+3.36,d+3.36,0.55,Vector2(w-3.8,13.95 if i==0 else 11.95),Color("23365b"))
		else:
			laje(y+H,w,d,0,false,OSSO)
			japones(U*(y+H),w+4,d+4,3.24,Vector2(7.5,0.58),Color("24385d"))
		if i>0:
			varanda(Vector3(0,y,d/2),ID,7.4,1.85)
		for s: float in LADOS:
			var x := s*w*0.2
			repetir("Estandartes",Vector3(x,y+1.58,d/2+0.24),ID,_estandarte)
			lanterna(Vector3(s*1.72,y+2.36,d/2+0.62))
		lote = DENTRO
		_assoalho(Vector3(-w*0.25,y,0),w/2-0.18,d-0.26,Color("b57b4d"))
		_mural(Vector3(-w*0.5+0.19,y+1.76,0),Basis(U,PI/2),false)
		_tapete(Vector3(0,y,0),3.96,d-0.45,VINHO)
		for z: float in [-3.66,0,3.66]:
			teto(Vector3(-1.65,y+H-ESP,z),7.46,3.57)
		for s: float in LADOS:
			for z: float in [-3.72,3.72]:
				coluna(Vector3(s*2.46,y,z),H-ESP,0.46,madeira)
				lanterna(Vector3(s*1.91,y+2.58,z))
		for j in 3:
			var p := Vector3(-4.6,y,-3.28+j*3.22)
			_tapete(p,2.38,2.82,Color("daaa66"))
			chanfro(p+U*0.37,Vector3(1.67,0.19,1.1),0.14,NOITE,ID,true)
			chanfro(p+U*0.48,Vector3(1.69,0.055,1.12),0.16,OURO)
			caixa(p+U*0.17,Vector3(1.35,0.34,0.73),CEDRO)
			for s: float in LADOS:
				chanfro(p+Z*s*0.99+U*0.12,Vector3(0.83,0.23,0.68),0.16,LACA)
				disco(p+U*0.625+X*s*0.36,0.11,0.22,OSSO)
		ponto(Vector3(-2.35,y,-1.96))
		ponto(Vector3(1.4,y,2.15))
		if i < 2:
			ponto(Vector3(-7.25,y,-1.96))
		ponto(Vector3(-2.55,y,2.9),true)
		lote = FINO
	var topo := base+3*H+3.24
	for s: float in LADOS:
		var q := Vector3(3.54*s,topo,0)
		viga(q,q+Vector3(0.58*s,0.53,0),0.46,0.42,OURO)
		viga(q+Vector3(0.58*s,0.53,0),q+Vector3(0.67*s,1.19,0),0.28,0.23,OURO)
		disco(q+U*0.27,0.26,0.44,OURO,VERTICAL)

## Tábuas em faixas de duas faces triangulares, sem geometria escondida no piso.
func _assoalho(p: Vector3, w: float, d: float, cor: Color) -> void:
	var n := ceili(d/0.59)
	for i in n:
		var a := p+Vector3(-w/2,0.002,d*(float(i)/n-0.5))
		var z := Z*(d/n-0.018)
		var junta := w*(0.22+0.18*(i%4))
		for j in 2:
			var b := a+X*(junta if j==0 else w-junta-0.015)
			face(a,b,b+z,a+z,U,cor.lightened(0.025*((i+3*j)%4)))
			a = b+X*0.015

func _banco(p: Vector3, b: Basis) -> void:
	repetir("Bancos",p,b,_ripado)
	colisor(p+U*0.28,Vector3(4.2,0.56,0.75),b)
	colisor(p+b.z*0.33+U*0.84,Vector3(4.2,0.57,0.095),b)

func _ripado() -> void:
	for s: float in LADOS:
		caixa(Vector3(1.61*s,0.24,0),Vector3(0.26,0.48,0.69),TINTA)
		caixa(Vector3(1.61*s,0.76,0.34),Vector3(0.12,0.72,0.13),TINTA)
		caixa(Vector3(0,0.89+s*0.116,0.31),Vector3(4.2,0.19,0.09),CEDRO)
	for j in 3:
		chanfro(Vector3(0,0.51,(j-1)*0.26),Vector3(4.2,0.11,0.23),0.055,MEL)

func _copa(p: Vector3, raio: float, cor: Color) -> void:
	for i in 8:
		var a := Basis(U,i*PI/4).z*raio
		var b := Basis(U,(i+1)*PI/4).z*raio
		var meio := (a+b)*0.5
		var alto := U*raio*0.44
		face(p+a,p+b,p+b*0.64+alto,p+a*0.64+alto,meio+alto,cor)
		face(p+a*0.64+alto,p+b*0.64+alto,p+alto*1.32,p+alto*1.32,U,cor.lightened(0.13))
		face(p+a,p+b,p-alto,p-alto,meio-alto*2,cor.darkened(0.13))

func _cerejeira(p: Vector3) -> void:
	disco(p+U*0.29,1.2,0.58,TINTA)
	disco(p+U*0.58,1.24,0.1,MEL)
	disco(p+U*0.65,1.1,0.05,JADE)
	colisor(p+U*0.32,Vector3(2.1,0.64,2.1))
	colisor(p+U*1.85,Vector3(0.59,3.7,0.59))
	var no := p+Vector3(-0.19,2.41,0.05)
	viga(p,no,0.54,0.58,Color("5c3944"))
	for i in 7:
		var dir := Basis(U,i*2.4).z
		var fim := no+dir*(1.55+_variacao(i))+U*(1.02+0.39*(i%3))
		viga(no,fim,0.23,0.24,Color("5c3944"))
		_copa(fim,1.36+_variacao(i),Color("ff86a1") if i%2 else Color("ef6195"))
		_copa(fim+U*0.58-dir*0.43,1.1,Color("ffc2c6"))
	_copa(no+U*2.72,1.97,Color("ff99ac"))

func _variacao(i: int) -> float:
	return 0.17*(i%3)

func _mural(p: Vector3, b: Basis, escolar: bool) -> void:
	caixa(p,Vector3(3.28,1.69,0.09),madeira,b)
	caixa(p+b.z*0.06,Vector3(3.12,1.54,0.055),Color("409590") if escolar else OSSO,b)
	if escolar:
		for j in 5:
			var q := p+b*Vector3((j-2)*0.55,0.1-0.2*(j%2),0.1)
			var rot := b*Basis(Z,0.09*(j%3-1))
			caixa(q,Vector3(0.47,0.73,0.026),PAPEL if j%2 else OURO,rot)
			caixa(q+rot.y*0.16+b.z*0.016,Vector3(0.37,0.25,0.013),[AZUL,LACA,JADE,ROSA,TINTA][j],rot)
			for i in 3:
				caixa(q-rot.y*(0.07+i*0.085)+b.z*0.016,Vector3(0.34,0.023,0.014),NOITE,rot)
	else:
		disco(p+b.z*0.095+b.x*0.59+U*0.21,0.44,0.02,LACA,b*VERTICAL,16)
		for j in 3:
			var q := p+b*Vector3(-1+j,-0.73,0.12+j*0.015)
			var a := q-b.x*0.55
			var c := q+b.x*0.55
			var pico := q+U*(0.59 if j!=1 else 1.24)
			face(a,c,pico,pico,b.z,TINTA if j!=1 else JADE)
			face(pico.lerp(a,0.26)+b.z*0.005,pico.lerp(c,0.26)+b.z*0.005,pico+b.z*0.005,pico+b.z*0.005,b.z,PAPEL)
