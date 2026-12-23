@tool
extends "res://scripts/buildings/mobilia_urbana.gd"
## Largura, pavimentos ocupados, pavimentos totais e paleta de cada planta.
const PLANTAS := {
	"hospital":[24,3,3,"f6fff4","177388","29bfc1"],
	"hotel":[22,3,3,"ffdfa4","562c52","b93c59"],
	"delegacia":[20,2,2,"d6edff","1a315d","286bbe"],
	"bombeiros":[24,2,2,"ffdfac","502d39","df3931"],
	"prefeitura":[24,2,2,"fff0cf","813334","287c73"],
	"residencial":[18,2,2,"ffb584","7c4148","de5851"],
	"residencial_grande":[22,3,3,"b6efdc","2e4376","238893"],
	"arranha_ceu":[22,4,9,"80cddd","1f355b","28669e"],
	# casa piloto de Sunset Hills (expansão): sobrado de 2 andares, tons de pôr do sol
	"casa_sunset":[16,2,2,"ffe2bd","8a3f2c","f07c3e"],
	# expansão (bairros e POIs grandes). 7º campo = planta-base: o interior, a fachada e as
	# rotas seguem a da base; muda a largura, a altura e a paleta.
	"torre_neo":[22,4,8,"bdefff","1b2140","8a4dff","arranha_ceu"],
	"casa_tropical":[16,2,2,"fff2a6","2f6b3a","ff6f5e","casa_sunset"],
	"chale_gelo":[16,2,2,"eef6ff","5a4438","4f8fd6","casa_sunset"],
	"casa_adobe":[16,1,1,"eab07a","7a4a2a","2f8f86","casa_sunset"],
	"galpao_ferro":[24,2,3,"c3c7cc","3a3f47","e58a1f","bombeiros"],
	"loja_crow":[24,2,2,"fff4ea","2a2340","e83f6f","prefeitura"],
	"terminal_aero":[24,2,2,"eef4fa","24364f","2e86de","prefeitura"],
	"lab_omega":[24,3,3,"d9dee8","1c1530","9b4dff","hospital"],
	"vestiario_arena":[24,2,2,"f6f6f6","26203a","f5c400","delegacia"],
}
const DISTANTE := "Panorama"
const TROCA := 210.0
static var _tintas := {}
var uso: String
var largura: float
var eixo: float
var altura: float

func gerar(tipo: String) -> Dictionary:
	var planta: Array = PLANTAS[tipo]
	uso = planta[6] if planta.size() > 6 else tipo
	largura = planta[0]
	eixo = largura/2-3.1
	altura = planta[2]*H
	reboco = Color(planta[3])
	madeira = Color(planta[4])
	friso = Color(planta[5])
	for i in range(planta[1]):
		var y := i*H
		laje(y,largura,14,eixo,i>0,Color("c69a79") if _moradia() or uso=="hotel" else ACO)
		_exterior(i,y)
		lance(y,eixo,i==0)
		andares.append(Vector3(0,y,4.5))
		_interior(i,y)
	if planta[2] > planta[1]:
		_pisos_tecnicos(planta[1],planta[2])
	laje(altura,largura,14,eixo,true,Color("bbbeca"))
	plano(altura,largura,14)
	andares.append(Vector3(0,altura,4.5))
	_cobertura()
	_portico()
	if uso.begins_with("casa"):
		_embasamento()
	_detalhar_fachada()
	_panorama()
	var dados := finalizar()
	for chave in dados.malhas:
		if chave == BRILHO:
			continue
		var par: Array = dados.malhas[chave]
		var m: ArrayMesh = par[0].mesh if par[0] is MultiMesh else par[0]
		if not _tintas.has(par[1]):
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://scripts/buildings/urbano.gdshader")
			mat.set_shader_parameter("preenchimento",0.67 if par[1] else 0.33)
			_tintas[par[1]] = mat
		m.surface_set_material(0,_tintas[par[1]])
	dados.meia_planta = Vector2(largura/2,7)
	return dados

## Casa em lote com caimento: embasamento de pedra até 1,5 m abaixo do piso (o terreno
## nunca aparece por baixo da laje) e três degraus sólidos na porta da frente.
func _embasamento() -> void:
	lote = CASCA
	caixa(Vector3(0, -0.86, 0), Vector3(largura + 0.36, 1.5, 14.36), Color("8d7f73"))
	for k in 3:
		var topo := -0.34 * (k + 1)
		var z := 7.2 + 0.45 * k + 0.225
		caixa(Vector3(0, (topo - 1.6) * 0.5, z), Vector3(3.2, 1.6 + topo, 0.45), Color("b9aa98"), ID, true)
	lote = FINO

## Acima de 210 m basta uma casca fechada. Vidros, faixas e emblema em
## quads mantêm as cores e o ritmo das janelas, mesmo durante a queda.
func _panorama() -> void:
	lote = DISTANTE
	caixa(U*altura/2,Vector3(largura,altura,14),reboco)
	for j in 4:
		var b := Basis(U,j*PI/2)
		var w := largura if j%2==0 else 14.0
		var p := b.z*(7.14 if j%2==0 else largura/2+0.14)
		var n := 5 if j%2==0 else 3
		for i in roundi(altura/H):
			var a := p+U*(i*H+3)-b.x*w/2
			var c := a+b.x*w
			face(a,c,c+U*0.58,a+U*0.58,b.z,friso)
			for k in n:
				var centro := p+b.x*w*((k+0.5)/n-0.5)+U*(i*H+0.86)
				var lado := b.x*w*0.33/n
				var topo := U*1.86
				face(centro-lado,centro+lado,centro+lado+topo,centro-lado+topo,b.z,
					VIDRO if uso=="arranha_ceu" and (k+i)%3 else TINTA)
	var h := minf(altura,14.4)
	caixa(Vector3(0,h/2+1.6,7.52),Vector3(3.57,h-2.2,1.0),friso)
	for s: float in LADOS:
		caixa(Vector3(s*2.34,1.5,9.36),Vector3(0.42,3,0.42),madeira)
	caixa(Vector3(0,3.1,8.51),Vector3(6.6,0.4,3.34),OURO)
	disco(Vector3(0,h-0.52,8.18),1.46,0.21,OSSO if uso=="hospital" else OURO,VERTICAL,8)
	var p := Vector3(-largura/4,altura,0)
	match uso:
		"bombeiros":
			var q := p+Vector3(-1.2,0,2.46)
			caixa(q+U*4.4,Vector3(4.1,8.8,4.1),friso)
			caixa(q+U*8.94,Vector3(5.6,0.45,5.6),madeira)
		"hospital":
			_cruz(Vector3(0,h-0.52,8.36),0.93)
			disco(p+U*0.08,4.65,0.12,JADE,ID,12)
			for s: float in LADOS:
				caixa(p+X*1.25*s+U*0.21,Vector3(0.72,0.06,4.8),OSSO)
			caixa(p+U*0.21,Vector3(1.8,0.06,0.66),OSSO)
		"arranha_ceu","delegacia":
			caixa(p+U*0.9,Vector3(4,1.8,4),madeira)
			var a := 9.0 if uso=="arranha_ceu" else 6.4
			caixa(p+U*a/2,Vector3(0.54,a,0.54),LACA)
		_:
			var w := 10.5 if uso=="prefeitura" else 7.5
			caixa(p+U*3,Vector3(w,0.45,9.5),friso)
			for s: float in LADOS:
				caixa(p+X*s*3+U*1.5,Vector3(0.28,3,7),madeira)

func _moradia() -> bool:
	return uso.begins_with("residencial") or uso.begins_with("casa")

# Caixilhos metálicos com aba sobre o vão. A alvenaria e a física são as do kit.
func moldura(p: Vector3, b: Basis, l: float, base: float, topo: float) -> void:
	for s: float in LADOS:
		caixa(p+b.x*s*(l/2+0.07)+U*((base+topo)/2),Vector3(0.14,topo-base,0.36),madeira,b)
	var beira := 0.81 if base>0 else 0.45
	caixa(p+U*(topo+0.09)+b.z*(beira/2-0.17),Vector3(l+0.48,0.18,beira),madeira,b)
	caixa(p+U*(topo+0.14)+b.z*(beira-0.16),Vector3(l+0.5,0.07,0.045),OURO,b)
	if base>0:
		caixa(p+U*(base-0.08),Vector3(l+0.41,0.16,0.5),friso,b)

func _exterior(i: int, y: float) -> void:
	var central := "P" if i==0 else "M"
	var frente := "JJ"+central+"JJ"
	var fundo := "JJ"+("P" if i==0 else "J")+"JJ"
	var sacada := i>0 and (_moradia() or uso=="hotel")
	if sacada:
		frente = "JPMJJ"
		varanda(Vector3(-largura/5,y,7),ID,largura*0.285,1.54)
	if uso=="bombeiros" and i==0:
		# Vão de 5,6 metros no lugar das duas primeiras janelas.
		parede(Vector3(-11,0,7),ID,2,"M")
		parede(Vector3(-3.7,0,7),ID,1.4,"M")
		parede(Vector3(0,0,7),ID,6,"P")
		parede(Vector3(7.5,0,7),ID,9,"JJ")
		lote = CASCA
		caixa(Vector3(-7.2,3.23,7),Vector3(5.6,0.3,ESP),friso,ID,true)
		vaos.append({"pe":Vector3(-7.2,0,7),"normal":Z,"largura":5.6,"altura":3.08,"porta":true})
		for s: float in LADOS:
			for j in 8:
				caixa(Vector3(-7.2+s*2.99,0.2+j*0.4,7.2),Vector3(0.38,0.4,0.38),NOITE if j%2 else OURO)
	else:
		parede(Vector3(0,y,7),ID,largura,frente)
	parede(Vector3(0,y,-7),Basis(U,PI),largura,fundo)
	for s: float in LADOS:
		parede(Vector3(s*largura/2,y,0),Basis(U,s*PI/2),14,"JMJ")
		lote = CASCA
		for t: float in LADOS:
			var canto := Vector3(s*largura/2,y+1.68,t*7)
			caixa(canto,Vector3(0.56,H,0.56),madeira)
			caixa(canto+Z*t*0.3,Vector3(0.17,H,0.09),OURO if uso!="arranha_ceu" else GELO)
		caixa(Vector3(0,y+H-0.27,s*7),Vector3(largura+0.7,0.52,0.68),friso)
		caixa(Vector3(s*largura/2,y+H-0.27,0),Vector3(0.66,0.52,14),friso)
	lote = FINO

func _detalhar_fachada() -> void:
	lote = CASCA
	# Soleira contínua e passeio com acabamento de pedra.
	chanfro(Vector3(0,-0.083,8.73),Vector3(largura+0.92,0.16,3.93),0.53,Color("d6b195") if _moradia() else ACO,ID,true)
	lote = FINO
	for j in 13:
		caixa(Vector3((j-6)*largura/13,0.003,8.83),Vector3(0.025,0.01,3.54),PEDRA)
	if uso=="hotel":
		_tapete(Vector3(0,0,8.84),3.47,3.66,VINHO)
		for s: float in LADOS:
			for j in 3:
				lanterna(Vector3(s*(3.49+j*1.68),altura-0.94,7.94))
			caixa(Vector3(s*5.41,altura-0.13,7.63),Vector3(6.88,0.24,1.52),madeira)
	elif uso=="hospital":
		for i in 3:
			for s: float in LADOS:
				var p := Vector3(s*7.22,i*H+2.93,7.61)
				chanfro(p,Vector3(9.63,0.2,1.57),0.44,MARFIM)
				chanfro(p-U*0.14,Vector3(9.51,0.13,1.46),0.37,JADE)
	elif _moradia():
		# Toldos listrados e jardineiras nas janelas voltadas à avenida.
		for i in roundi(altura/H):
			for k: float in [-2,1,2]:
				var p := Vector3(k*largura/5,i*H,7.56)
				for j in 9:
					var q := p+Vector3((j-4)*0.36,2.93,0)
					caixa(q,Vector3(0.36,0.13,1.21),friso if j%2 else OSSO,Basis(X,0.29))
				chanfro(p+U*0.51,Vector3(2.37,0.38,0.59),0.14,CEDRO)
				for j in 6:
					var q := p+X*(j-2.5)*0.36
					disco(q+U*0.73,0.23,0.22,JADE,ID,6)
					disco(q+U*0.86,0.142,0.116,ROSA if j%2 else OURO,ID,6)
	elif uso=="arranha_ceu":
		lote = CASCA
		for s: float in LADOS:
			for t: float in LADOS:
				var p := Vector3(s*largura/2,0,t*7)
				chanfro(p+U*(altura/2+0.7),Vector3(1.12,altura+1.4,1.12),0.26,madeira)
				caixa(p+Z*t*0.57+U*(altura/2+0.5),Vector3(0.28,altura+1,0.06),GELO)
				caixa(p+X*s*0.57+U*(altura/2+0.5),Vector3(0.06,altura+1,0.28),GELO)
	elif uso=="prefeitura":
		for s: float in LADOS:
			for j in 3:
				var p := Vector3(s*(6.42+j*1.83),0,7.64)
				coluna(p,altura,0.43,CEDRO,false)
				chanfro(p+U*(altura-0.5),Vector3(0.72,0.26,0.72),0.13,OURO)
			duas_aguas(Vector3(7.25*s,altura+0.24,7.14),Basis(U,PI/2),2.53,10.75,0.75,JADE)

func _interior(i: int, y: float) -> void:
	lote = DENTRO
	var x := -largura/4-1.1
	var w := largura/2-2.2
	var quartos := i>0 or _moradia()
	if _moradia() or uso=="hotel" or uso=="prefeitura":
		_assoalho(Vector3(x,y,0),w,13.7,PISO)
	else:
		# Assentamento de cerâmica em quads sem faces inferiores.
		for j in 10:
			for k in 14:
				var a := Vector3(x-w/2+j*w/10,y+0.004,k-7)
				var b := a+X*(w/10-0.023)
				face(a,b,b+Z*0.974,a+Z*0.974,U,Color("dae4e8") if (j+k)%2 else Color("eff2ed"))
	_tapete(U*y,3.24,13.7,friso)
	for s: float in LADOS:
		teto(Vector3(x,y+H-ESP,s*3.5),w-0.2,6.76)
		teto(Vector3(0,y+H-ESP,s*3.5),4.04,6.76)
		var q := Vector3(2.83,y,s*1.7)
		if s>0:
			_planta(q)
		elif eixo>6.9:
			_arquivo(q+X*0.64-Z*0.21)
		else:
			_planta(q)
	# Trânsito pelo centro e pelos patamares dianteiro e traseiro.
	ponto(Vector3(1.58,y,1.65),true)
	if quartos:
		parede(Vector3(x,y,0),ID,w,"M",true)
		for s: float in LADOS:
			var q := Vector3(x,y,s*3.5)
			parede(Vector3(-2.2,y,s*3.5),Basis(U,PI/2),7,"MPM",true)
			# Faixa de sinalização em cada porta do corredor.
			caixa(Vector3(-2.01,y+2.99,s*3.5),Vector3(0.09,0.34,1.35),friso)
			for k in i+1:
				caixa(Vector3(-1.95,y+3.0,s*3.5-0.38+k*0.22),Vector3(0.05,0.18,0.1),OURO)
			if uso in ["hospital","hotel"] or (_moradia() and s<0) or (uso=="bombeiros" and s<0):
				if uso=="hospital":
					var painel := Vector3(x,1.91+y,0.13*s)
					var b := Basis(U,0 if s>0 else PI)
					caixa(painel,Vector3(4.17,1.44,0.12),friso,b)
					_cruz(painel+b.z*0.18-X*1.29,0.52)
					for j in 4:
						caixa(painel+X*0.47+b.z*0.08+U*(0.39-j*0.26),Vector3(1.66+0.39*(j%2),0.1,0.05),MARFIM,b)
				_quarto(Vector3(-largura/2+2.68,y,s*3.5),uso=="hospital")
			elif _moradia():
				_sofa(q-Z*1.94,ID)
				_tapete(q,4.7,2.41,madeira)
				_mural(q-Z*3.29+U*1.9,ID,false)
				chanfro(q+U*0.36,Vector3(2.2,0.56,0.84),0.14,MEL,ID,true)
			else:
				_escritorio(q,s)
		ponto(Vector3(-3.64,y,-3.5))
		ponto(Vector3(-3.20 if largura >= 18 else -2.85,y,1.47),true)   # planta estreita: longe do sofá
	elif uso=="bombeiros":
		_viatura_bombeiros(Vector3(-7.2,0,1.64))
		for s: float in LADOS:
			caixa(Vector3(-7.2+s*2.04,0.012,1.3),Vector3(0.13,0.022,11),OURO)
		_arquivo(Vector3(-7.2,0,-5.38))
		ponto(Vector3(-3.4,0,-3.5))
	else:
		_recepcao(Vector3(x,0,0.11))
		if uso=="prefeitura" or uso=="delegacia":
			_mural(Vector3(-largura/2+0.19,1.83,-0.27),Basis(U,PI/2),true)
		if uso=="prefeitura":
			for s: float in LADOS:
				repetir("Bandeiras",Vector3(x+2.37*s,1.68,0.23),ID,_estandarte)
			caixa(Vector3(x,2.97,-0.15),Vector3(0.12,0.82,0.12),madeira)
			_painel(Vector3(x,2.24,-0.15),0.73,OSSO,true)
		if uso=="hospital":
			_cruz(Vector3(x,0.54,0.91),0.29)
		_tapete(Vector3(x,0,2.25),w-1.15,2.29,friso)
		ponto(Vector3(-1.44 if uso=="hotel" else -3.45,0,-3.5))
		if uso=="hotel":
			for s: float in LADOS:
				_mesa_jantar(Vector3(x+s*2.03,0,-4.05))
		elif uso=="delegacia":
			_cela(x,w)
		else:
			_sofa(Vector3(x,0,-4.94),ID)
			_planta(Vector3(x-2.94,0,-4.91))
		if uso=="hospital":
			for j in 4:
				repetir("Cadeiras",Vector3(x-2.7+j*0.88,0,4.8),ID,_cadeira)
			colisor(Vector3(x-1.38,0.47,4.8),Vector3(3.24,0.94,0.58))
		else:
			_planta(Vector3(x-2.51,0,4.53))
		ponto(Vector3(x,0,-1.84),true)
	ponto(Vector3(2.6,y,-4.5))

func _escritorio(q: Vector3, s: float) -> void:
	for j in 2:
		var p := q+Vector3(-1.54,0,(j-0.5)*2.34)
		carteira(p)
		_monitor(p+U*0.83+X*0.21,ID)
	if uso=="prefeitura":
		estante(q-Z*s*3.06-X*0.91,Basis(U,0 if s>0 else PI))
	elif uso=="bombeiros" or uso=="delegacia":
		_arquivo(q+Z*1.93-X*0.5)
	else:
		_mural(q+Z*s*3.29+U*1.78,Basis(U,PI if s>0 else 0),true)

func _cela(x: float, w: float) -> void:
	var p := Vector3(x-0.87,0,-3.14)
	colisor(p+U*1.65,Vector3(w-1.74,3.3,0.12))
	for j in 17:
		caixa(p+X*(j/16.0-0.5)*(w-1.74)+U*1.65,Vector3(0.087,3.3,0.095),TINTA)
	for h: float in [0.1,1.23,3.17]:
		caixa(p+U*h,Vector3(w-1.74,0.14,0.17),NOITE)
	_banco(Vector3(x,0,-5.12),Basis(U,PI))

## A parte fechada da torre é um único volume. Só o núcleo recebe pisos e
## lances. As faixas de vidro são quads, sem colisor ou mobiliário por janela.
func _pisos_tecnicos(inicio: int, fim: int) -> void:
	var base := inicio*H
	var h := altura-base-ESP # A laje do telhado já ocupa os últimos 22 cm.
	var corte := eixo-4.25
	laje(base,largura,14,eixo,true,ACO)
	lote = CASCA
	caixa(Vector3((corte-largura/2)/2,base+h/2,0),Vector3(largura/2+corte,h,14),madeira,ID,true)
	for s: float in LADOS:
		caixa(Vector3((corte+largura/2)/2,base+h/2,s*7),Vector3(largura/2-corte,h,ESP),madeira,ID,true)
	caixa(Vector3(largura/2,base+h/2,0),Vector3(ESP,h,14),madeira,ID,true)
	for i in range(inicio,fim):
		var y := i*H
		if i>inicio:
			lote = CASCA
			piso(Vector3((corte+eixo-1.2)/2,y,0),eixo-1.2-corte,14,ACO)
			piso(Vector3((largura/2+eixo+1.2)/2,y,0),largura/2-eixo-1.2,14,ACO)
			for s: float in LADOS:
				piso(Vector3(eixo,y,s*5),2.4,4,ACO)
		lance(y,eixo,false)
		andares.append(Vector3(eixo-2.36,y,4.5))
		lote = DENTRO
		teto(Vector3(eixo-2.67,y+H-ESP,0),2.75,12)
		for j in 4:
			var b := Basis(U,j*PI/2)
			var w := largura if j%2==0 else 14.0
			var p := U*y+b.z*(7.15 if j%2==0 else largura/2+0.15)
			lote = CASCA
			caixa(p+U*(H-0.3),Vector3(w+0.64,0.49,0.64),friso,b)
			for k in 7:
				var a := p+b.x*(w*(k/7.0-0.5)+0.12)+U*0.27
				var c := a+b.x*(w/7-0.24)
				face(a,c,c+U*2.58,a+U*2.58,b.z,[VIDRO,TURQUESA,AZUL][(j+i+k/2)%3])
				a += b.z*0.02
				face(a,a+U*2.58,a+U*2.58+b.x*0.55,a+U*2.58+b.x*0.55,b.z,Color("abecff"))

func _portico() -> void:
	var c := Vector3(0,0,7)
	lote = CASCA
	var w := 6.6 if uso!="prefeitura" else 11.2
	chanfro(c+Vector3(0,3.06,1.51),Vector3(w,0.34,3.34),0.49,madeira,ID,true)
	chanfro(c+Vector3(0,3.27,1.51),Vector3(w+0.18,0.12,3.47),0.53,OURO)
	var topo := altura+0.88 if uso!="arranha_ceu" else 13.9
	chanfro(c+Vector3(0,(topo+3.32)/2,0.35),Vector3(3.57,topo-3.32,1.26),0.38,friso)
	for s: float in LADOS:
		coluna(c+Vector3(s*2.34,0,2.36),3.04,0.42,madeira)
		caixa(c+Vector3(s*1.53,(topo+3.35)/2,0.94),Vector3(0.12,topo-3.35,0.17),OURO)
		if uso=="prefeitura":
			coluna(c+Vector3(s*4.85,0,2.36),3.04,0.61,CEDRO)
		lote = FINO
		if uso!="bombeiros" or s>0:
			_planta(c+Vector3(s*(w/2+0.9),0,1.4))
		for j in 3:
			var p := Vector3(s*(largura/2-0.3-0.26*j),0,7.42)
			caixa(p+U*altura/2,Vector3(0.16,altura,0.53),friso if j%2 else madeira,Basis(U,s*0.33))
		lote = CASCA
	var emblema := c+Vector3(0,topo-1.21,1.03)
	_insignia(emblema)
	lote = FINO
	for j in 5:
		var h := topo-6.28
		if h>0:
			caixa(c+Vector3((j-2)*0.42,3.47+h/2,1.03),Vector3(0.13,h,0.12),madeira)
	if uso=="hotel":
		for j in 17:
			var q := Vector3((j-8)*0.36,2.99,10.18)
			disco(q,0.099,0.11,OSSO,VERTICAL,8)
		for s: float in LADOS:
			lanterna(Vector3(s*1.82,2.39,9.3))
	if uso=="prefeitura":
		japones(Vector3(0,3.44,8.59),12.7,4.03,0.88,Vector2(8,0.32),JADE)
	if uso=="delegacia":
		for s: float in LADOS:
			for j in 7:
				caixa(Vector3(s*(3.22+j*0.83),3.21,7.39),Vector3(0.81,0.38,0.08),MARFIM if j%2 else AZUL)
	if uso=="hospital":
		lote = CASCA
		for s: float in LADOS:
			var p := Vector3(s*7.2,altura+0.53,7.04)
			chanfro(p,Vector3(3.9,0.62,1.83),0.23,madeira,VERTICAL)
			_cruz(p+Z*0.35,0.66)
	lote = BRILHO
	chanfro(Vector3(0,3.09,8.51),Vector3(w+0.08,0.075,3.4),0.48,GELO if uso!="hotel" else ROSA)

func _cruz(p: Vector3, r: float) -> void:
	for i in 2:
		caixa(p+Z*0.015*i,Vector3(r*0.66,r*2,0.12),LACA,Basis(Z,i*PI/2))

func _insignia(p: Vector3) -> void:
	if uso=="prefeitura":
		_painel(p,1.56,OSSO,true)
		return
	disco(p,1.53,0.4,madeira,VERTICAL,20)
	disco(p+Z*0.22,1.4,0.11,OURO,VERTICAL,20)
	disco(p+Z*0.31,1.26,0.11,MARFIM if uso=="hospital" else NOITE,VERTICAL,20)
	var q := p+Z*0.43
	match uso:
		"hospital": _cruz(q,0.94)
		"bombeiros":
			for i in 3:
				var a := q+Z*i*0.07-U*(0.24+0.13*i)
				var r := 0.78-i*0.22
				var cor: Color = [LACA,LARANJA,OURO][i]
				disco(a,r,0.08,cor,VERTICAL)
				var ponta := a+Z*0.051+U*r*1.76+X*(i-1)*0.19
				face(a-X*r+Z*0.051,a+X*r+Z*0.051,ponta,ponta,Z,cor)
		"delegacia":
			for j in 6:
				var b := Basis(Z,TAU*j/6)
				face(q-b.x*0.51,q+b.x*0.51,q+b.y*1.11,q+b.y*1.11,Z,OURO)
				disco(q+b.y*1.03,0.09,0.09,OURO,VERTICAL,6)
			disco(q+Z*0.05,0.43,0.1,AZUL,VERTICAL)
		"arranha_ceu":
			for j in 3:
				caixa(q+X*(j-1)*0.52-U*absf(j-1)*0.29,Vector3(0.32,1.85-absf(j-1)*0.61,0.1),GELO)
		_:
			for j in 5:
				var b := Basis(Z,j*TAU/5)
				disco(q+b.y*0.62,0.41,0.13,ROSA if uso=="hotel" else TURQUESA,VERTICAL,8)
			disco(q+Z*0.11,0.36,0.13,OURO,VERTICAL)

func _cobertura() -> void:
	var p := Vector3(-largura/4,altura,0)
	ponto(Vector3(2.6,altura,-4.5))
	ponto(p+X*2.56,true)
	lote = CASCA
	match uso:
		"bombeiros":
			# Torre de secagem com mirante e sirene no coroamento.
			var q := p+Vector3(-1.2,0,2.46)
			chanfro(q+U*3.47,Vector3(4.12,6.94,4.12),0.42,friso,ID,true)
			for j in 4:
				var b := Basis(U,j*PI/2)
				for k in 5:
					caixa(q+b.z*2.08+U*(1.01+k*1.06),Vector3(2.05,0.58,0.13),NOITE,b)
					caixa(q+b.z*2.16+U*(1.32+k*1.06),Vector3(2.39,0.12,0.27),OURO,b)
				coluna(q+b.z*1.8+b.x*1.8+U*7,2.01,0.22,NOITE,false)
			for h: float in [7,9]:
				chanfro(q+U*h,Vector3(5.52,0.36,5.52),0.38,madeira)
			disco(q+U*9.76,0.56,1.22,ROSA)
			disco(q+U*10.42,0.7,0.16,NOITE)
		"prefeitura":
			# Pavilhão do conselho na ala oeste, livre da escada.
			for s: float in LADOS:
				for t: float in LADOS:
					coluna(p+Vector3(s*3.46,0,t*3.15),2.98,0.35,CEDRO)
			japones(p+U*2.98,10.7,10.6,2.63,Vector2(3.7,0.36),friso)
			_banco(p+Z*2.49,ID)
		"hotel":
			for s: float in LADOS:
				for t: float in LADOS:
					coluna(p+Vector3(s*3.37,0,t*5),2.88,0.29,madeira)
				caixa(p+Z*s*5+U*2.86,Vector3(7.68,0.22,0.35),madeira)
			for j in 13:
				caixa(p+X*(j-6)*0.59+U*3.09,Vector3(0.55,0.18,10.65),OSSO if j%2 else friso)
			lote = FINO
			for s: float in LADOS:
				_mesa_jantar(p+Z*s*2.24)
				_planta(p+X*3.12+Z*s*3.44)
		"hospital":
			disco(p+U*0.032,4.65,0.061,JADE,ID,32)
			for j in 32:
				var b := Basis(U,j*TAU/32)
				caixa(p+b.z*4.17+U*0.076,Vector3(0.86,0.026,0.23),OSSO,b)
			for s: float in LADOS:
				caixa(p+X*1.25*s+U*0.077,Vector3(0.72,0.026,4.8),OSSO)
			caixa(p+U*0.077,Vector3(1.8,0.026,0.66),OSSO)
		"arranha_ceu","delegacia":
			var alto := 7.1 if uso=="arranha_ceu" else 4.5
			chanfro(p+U*0.9,Vector3(3.98,1.8,3.87),0.27,madeira,ID,true)
			for j in 4:
				var b := Basis(U,j*PI/2)
				viga(p+b.z*1.67+U*1.79,p+U*alto,0.18,0.19,OSSO)
			disco(p+U*(alto/2+1.34),0.16,alto+1.13,NOITE)
			for j in 4:
				disco(p+U*(alto-1.14+j*0.85),1.14-j*0.24,0.21,LACA if j%2 else OSSO)
			disco(p+U*(alto+1.93),0.31,0.41,ROSA)
		_:
			duas_aguas(p+U*2.88,ID,7.69,9.66,1.77,friso)
			for s: float in LADOS:
				for t: float in LADOS:
					coluna(p+Vector3(s*3.06,0,t*4.16),3.1,0.24,madeira)
			_banco(p+Z*3.05,ID)
			_planta(p-Z*3.05)
