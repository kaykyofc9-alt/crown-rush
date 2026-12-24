extends RefCounted
## Vale Sakura. Geometria local estática, em metros, com a entrada em +Z.
const MatSakura = preload("res://scripts/yamato/kit/materiais_kit.gd")
const C := MatSakura.C
const R := Vector3.RIGHT
const U := Vector3.UP
const F := Vector3.BACK
const SINAIS := [-1.0, 1.0]

static func tipos() -> Array[String]:
	return ["castelo_sakura", "portao_castelo", "templo_lago", "pagode", "torii",
		"ponte_arqueada", "ponte_madeira", "casa_tradicional", "casa_rural",
		"celeiro", "lanterna_pedra", "lanterna_papel", "cerca_bambu", "santuario"]

static func variacoes(tipo: String) -> int:
	match tipo:
		"torii", "ponte_madeira": return 2
		"ponte_arqueada", "casa_tradicional": return 3
	return 1 if tipo in tipos() else 0

static func construir(tipo: String, variacao: int, semente: int) -> Dictionary:
	var n := variacoes(tipo)
	if n == 0:
		return {}
	var obra := new()
	obra._rng.seed = semente
	var v := posmod(variacao, n)
	match tipo:
		"castelo_sakura": obra._castelo()
		"portao_castelo": obra._portao()
		"templo_lago": obra._templo()
		"pagode": obra._pagode()
		"torii": obra._torii(v == 0)
		"ponte_arqueada", "ponte_madeira": obra._ponte(tipo == "ponte_arqueada", v)
		"casa_tradicional", "casa_rural": obra._casa(v, tipo == "casa_rural")
		"celeiro": obra._celeiro()
		"lanterna_pedra": obra._toro()
		"lanterna_papel": obra._poste()
		"cerca_bambu": obra._cerca()
		"santuario": obra._santuario()
	var malha := obra._finalizar(0)
	var limites := malha.get_aabb()
	var meio := limites.position + limites.size * 0.5
	var tam := Vector2(limites.size.x + absf(meio.x) * 2, limites.size.z + absf(meio.z) * 2)
	return {"malha":malha, "longe":obra._finalizar(1), "colisoes":obra._colisoes,
		"vidros":[], # Vãos abertos, folhas de papel e venezianas de madeira.
		"loot":obra._loot, "W":tam.x, "D":tam.y, "H":limites.end.y,
		"planta":Rect2(-tam * 0.5, tam), "entrada":obra._entrada, "variacoes":n,
		"agua_ponte":tipo.begins_with("ponte_")}

var _rng := RandomNumberGenerator.new()
var _grupos := [{}, {}]
var _colisoes := []
var _loot: Array[Vector3] = []
var _entrada := Vector3.ZERO

func _finalizar(lod: int) -> ArrayMesh:
	var m := ArrayMesh.new()
	for nome: String in _grupos[lod]:
		var st: SurfaceTool = _grupos[lod][nome]
		st.index()
		st.commit(m)
		m.surface_set_name(m.get_surface_count() - 1, nome)
	return MatSakura.aplicar(m)

# Faces horárias. O normal explícito também orienta as duas faces dos beirais.
func _face(p: Vector3, q: Vector3, r: Vector3, s: Vector3, normal: Vector3, cor: Color, mat: String, lod := 0) -> void:
	var grupo: Dictionary = _grupos[lod]
	if not grupo.has(mat):
		var nova := SurfaceTool.new()
		nova.begin(Mesh.PRIMITIVE_TRIANGLES)
		grupo[mat] = nova
	var st: SurfaceTool = grupo[mat]
	st.set_color(cor)
	st.set_normal(normal.normalized())
	if (q-p).cross(r-p).dot(normal) > 0:
		st.add_vertex(r)
		st.add_vertex(q)
		st.add_vertex(p)
	else:
		st.add_vertex(p)
		st.add_vertex(q)
		st.add_vertex(r)
	if s != r:
		if (r-p).cross(s-p).dot(normal) > 0:
			st.add_vertex(s)
			st.add_vertex(r)
			st.add_vertex(p)
		else:
			st.add_vertex(p)
			st.add_vertex(r)
			st.add_vertex(s)

func _col(p: Vector3, tam: Vector3, b := Basis.IDENTITY) -> void:
	var caixa := BoxShape3D.new()
	caixa.size = tam
	_colisoes.append([Transform3D(b, p), caixa])

func _cx(p: Vector3, tam: Vector3, cor: Color, mat := "fosco", solido := false, b := Basis.IDENTITY, lod := 0) -> void:
	if solido:
		_col(p, tam, b)
	for i in 3:
		var j := (i+1)%3
		var k := (i+2)%3
		var a := b[j] * tam[j] * 0.5
		var d := b[k] * tam[k] * 0.5
		for lado: float in SINAIS:
			var n := b[i] * lado
			var c := p + n * tam[i] * 0.5
			_face(c-a-d, c+a-d, c+a+d, c-a+d, n, cor, mat, lod)

func _longe(p: Vector3, tam: Vector3, cor: Color, b := Basis.IDENTITY) -> void:
	_cx(p, tam, cor, "fosco", false, b, 1)

# Viga entre dois pontos. O eixo longitudinal é Z, a face superior acompanha a inclinação.
func _eixos(v: Vector3) -> Basis:
	var z := v.normalized()
	var x := U.cross(z).normalized() if absf(z.y) < 0.999 else R
	return Basis(x, z.cross(x).normalized(), z)

func _viga(a: Vector3, b: Vector3, w: float, h: float, cor: Color, mat := "madeira", solido := false, lod := 0) -> void:
	_cx((a+b)*0.5, Vector3(w,h,a.distance_to(b)), cor, mat, solido, _eixos(b-a), lod)

func _cil(p: Vector3, r: float, h: float, cor: Color, mat := "fosco", n := 10, topo := -1.0) -> void:
	var t := r if topo < 0 else topo
	var baixo := p-U*h*0.5
	var alto := p+U*h*0.5
	for i in n:
		var a := R.rotated(U, TAU*i/n)
		var b := R.rotated(U, TAU*(i+1)/n)
		_face(baixo+a*r, baixo+b*r, alto+b*t, alto+a*t, (a+b).normalized()+U*(r-t)/h, cor, mat)
		_face(alto, alto+a*t, alto+b*t, alto+b*t, U, cor, mat)
		_face(baixo, baixo+b*r, baixo+a*r, baixo+a*r, -U, cor, mat)

# Águas côncavas entre o contorno externo e a cumeeira (ou a base do próximo piso).
func _ponta(p: Vector3, lateral: bool, sinal: float, u: float, t: float, ext: Vector2, miolo: Vector2, h: float) -> Vector3:
	var raio := ext.lerp(miolo, t)
	var curva := minf(ext.y*0.17, h*0.46) * pow(absf(u), 3.5) * (1.0-t)
	var y := h*(0.32*t+0.68*t*t) + curva
	return p + (Vector3(raio.x*sinal,y,raio.y*u) if lateral else Vector3(raio.x*u,y,raio.y*sinal))

func _telhado(p: Vector3, w: float, d: float, h: float, cor: Color, miolo := Vector2.ZERO, luxo := false, simples := false) -> void:
	var ext := Vector2(w,d)*0.5
	var topo := miolo
	var fechado := topo == Vector2.ZERO
	if fechado:
		topo = Vector2(w*0.21,0.09)
	var borda: Color = C.dourado if luxo else C.madeira_escura
	var grossura := clampf(w*0.014,0.08,0.24)
	for lod in 2:
		var fatias := 3 if lod else (4 if simples else 6)
		var aneis := 1 if lod else (2 if simples else 3)
		for lateral in [false,true]:
			for sinal: float in SINAIS:
				var fora := (R if lateral else F)*sinal
				for i in fatias:
					var u := 2.0*i/fatias-1.0
					var v := 2.0*(i+1)/fatias-1.0
					for j in aneis:
						var t := float(j)/aneis
						var prox := float(j+1)/aneis
						var a := _ponta(p,lateral,sinal,u,t,ext,topo,h)
						var b := _ponta(p,lateral,sinal,v,t,ext,topo,h)
						var c := _ponta(p,lateral,sinal,v,prox,ext,topo,h)
						var e := _ponta(p,lateral,sinal,u,prox,ext,topo,h)
						var n := (b-a).cross(e-a).normalized()
						if n.y < 0:
							n = -n
						_face(a,b,c,e,n,cor if j%2 == 0 else cor.lightened(0.045),"telha",lod)
						if lod:
							continue
						# Frisos acompanham a curvatura, sem dezenas de cilindros por água.
						if not simples:
							var riscas := 3 if w > 11.0 else 2
							for k in riscas:
								var f := (k+0.5)/riscas
								var inicio := a.lerp(b,f)+U*0.017
								var fim := e.lerp(c,f)+U*0.017
								var dx := (b-a).normalized()*0.034
								_face(inicio-dx,inicio+dx,fim+dx,fim-dx,n,cor.darkened(0.27),"telha")
						var baixo := U*grossura
						_face(a-baixo,b-baixo,c-baixo,e-baixo,-n,C.madeira_escura,"madeira")
						if j == 0:
							_face(a,b,b-baixo,a-baixo,fora,borda,"dourado" if luxo else "madeira")
							if not simples:
								_viga(a,b,grossura*1.45,grossura*0.6,cor.lightened(0.14),"telha")
						if not lateral and (i == 0 or i == fatias-1):
							_viga(a if i == 0 else b,e if i == 0 else c,grossura*1.2,grossura,cor.lightened(0.19),"telha")
	if fechado:
		_cx(p+U*h,Vector3(topo.x*2+0.45,grossura*1.7,0.38),cor.lightened(0.1),"telha")
		for s: float in SINAIS:
			var fim := p+U*h+R*s*(topo.x+0.12)
			_viga(fim,fim+(R*s+U)*grossura*1.7,0.36,grossura*1.6,borda,"dourado" if luxo else "madeira")

# Chidori de empena branca ou karahafu com dupla curva; cumeeira mergulha na água.
func _frontao(p: Vector3, w: float, h: float, fundo: float, b: Basis, curvo: bool, cor: Color) -> void:
	var n := 10 if curvo else 4
	var anterior := Vector3.ZERO
	for i in n+1:
		var t := 2.0*i/n-1.0
		var y := pow(1.0-absf(t),1.4)
		if curvo:
			y = 0.14 + 0.86*pow(cos(t*PI*0.5),3) - 0.12*sin(absf(t)*PI)
		var a := p+b.x*t*w*0.5+U*(y*h+0.17)
		if i > 0:
			var q := anterior-U*(anterior.y-p.y)
			var r := a-U*(a.y-p.y)
			_face(q,r,a,anterior,b.z,C.branco_castelo,"fosco")
			var recuo := b.z*fundo
			_face(anterior,a,a-recuo,anterior-recuo,U,cor,"telha")
			_viga(anterior,a,0.29,0.22,cor,"telha")
			_viga(anterior+b.z*0.16,a+b.z*0.16,0.05,0.07,C.dourado,"dourado")
		anterior = a
	_viga(p-b.x*w*0.5,p+b.x*w*0.5,0.24,0.18,C.vermelho_escuro)
	_cx(p+U*h*0.42+b.z*0.06,Vector3(h*0.33,h*0.33,0.12),C.dourado,"dourado",false,b*Basis(F,PI/4))

# A face superior da caixa coincide com a linha que une os dois patamares.
func _rampa(a: Vector3, b: Vector3, w: float, esp: float) -> void:
	var base := _eixos(b-a)
	_col((a+b)*0.5-base.y*esp*0.5,Vector3(w,esp,a.distance_to(b)),base)

# Uma caixa fina por trecho, do piso até o topo do corrimão. A altura
# vertical é projetada nos eixos da rampa para cobrir também as pontas.
func _guarda(a: Vector3, b: Vector3, esp: float, h: float) -> void:
	var e := _eixos(b-a)
	_col((a+b+U*h)*0.5,Vector3(esp,h*e.y.y,a.distance_to(b)+h*absf(e.z.y)),e)

func _balaustrada(a: Vector3, b: Vector3, cor: Color, pedra := false) -> void:
	_viga(a+U*1.02,b+U*1.02,0.14,0.12,cor)
	if not pedra:
		_viga(a+U*0.51,b+U*0.51,0.085,0.085,cor)
	var n := ceili(a.distance_to(b)/2.1)
	for i in n+1:
		var p := a.lerp(b,float(i)/n)
		_cx(p+U*0.55,Vector3(0.14,1.1,0.14),cor,"madeira")
	_guarda(a,b,0.15,1.1)

func _escada(a: Vector3, b: Vector3, w: float, pedra := false) -> void:
	var n := ceili((b.y-a.y)/0.19)
	var passo := (b-a)/n
	var cor: Color = C.pedra if pedra else C.madeira_clara
	var mat := "fosco" if pedra else "madeira"
	# Recuo igual à projeção da altura da guarda ao longo da rampa.
	# Assim nem a quina inferior da caixa invade a curva de acesso.
	var eixo := (b-a).normalized()
	var recuo := eixo*(1.1*absf(eixo.y)+0.02)
	_rampa(a,b,w,0.22)
	for i in n:
		var p := a+passo*(i+0.5)
		var altura := passo.y*(i+1) if pedra else passo.y+0.07
		_cx(p+U*(passo.y-altura)*0.5,Vector3(w,altura,absf(passo.z)+0.01),cor.darkened(0.04*(i%2)),mat)
	for s: float in SINAIS:
		var v := R*s*(w*0.5-0.07)
		_viga(a+v-U*0.12,b+v-U*0.12,0.15,0.28,C.pedra_escura if pedra else C.madeira_escura,mat)
		if pedra:
			_viga(a+v+U*0.23,b+v+U*0.23,0.32,0.48,C.pedra,"fosco",true)
			_viga(a+v+U*0.48,b+v+U*0.48,0.38,0.08,C.branco_castelo,"fosco",true)
		_balaustrada(a+v+recuo,b+v-recuo,C.vermelho_jp if pedra else C.madeira_escura,pedra)
	if pedra:
		_viga(a,b,w,0.24,cor,"fosco",false,1)

# Fachada em coordenadas da parede. Nenhuma caixa cobre um vão.
func _parede(p: Vector3, b: Basis, w: float, h: float, porta: float, janelas: int, cor: Color, viga: Color, shoji := false) -> void:
	var peitoril := 0.94 if h < 4 else 1.18
	var verga := minf(h-0.36, 2.45 if h < 4 else 3.25)
	var faixa := (w-porta)*0.5
	if porta > 0:
		_cx(p+U*(h+verga)*0.5,Vector3(porta,h-verga,0.22),cor,"fosco",true,b)
		for s: float in SINAIS:
			_cx(p+U*verga*0.5+b.x*s*(porta*0.5+0.11),Vector3(0.22,verga,0.34),viga,"madeira",false,b)
		_cx(p+U*(verga+0.1),Vector3(porta+0.7,0.2,0.38),viga,"madeira",false,b)
	for s: float in SINAIS:
		var centro := p+b.x*s*(porta+faixa)*0.5
		_cx(centro+U*peitoril*0.5,Vector3(faixa,peitoril,0.22),cor,"fosco",true,b)
		_cx(centro+U*(h+verga)*0.5,Vector3(faixa,h-verga,0.22),cor,"fosco",true,b)
		_cx(centro+U*(peitoril-0.06),Vector3(faixa,0.12,0.32),viga,"madeira",false,b)
		var passo := faixa/janelas
		var janela := minf(passo*0.65,2.1)
		for i in janelas+1:
			var meio := centro+U*(verga+peitoril)*0.5+b.x*(i*passo-faixa*0.5)
			var esp := passo-janela
			if i == 0 or i == janelas:
				esp *= 0.5
				meio += b.x*esp*(0.5 if i == 0 else -0.5)
			_cx(meio,Vector3(esp,verga-peitoril,0.22),cor,"fosco",true,b)
			if i < janelas:
				var eixo := centro+b.x*((i+0.5)*passo-faixa*0.5)
				for lado: float in SINAIS:
					_cx(eixo+b.x*lado*(janela*0.5+0.045)+U*(peitoril+verga)*0.5,Vector3(0.09,verga-peitoril,0.3),viga,"madeira",false,b)
		if shoji and porta > 0:
			# Folhas abertas, recolhidas sobre os dois painéis laterais.
			var largura := minf(faixa*0.85,porta*0.55)
			var folha := p+b.x*s*(porta+largura)*0.5+b.z*0.21
			_cx(folha+U*verga*0.5,Vector3(largura,verga,0.045),C.areia,"papel",true,b)
			for i in 4:
				_cx(folha+U*verga*0.5+b.x*largura*(i/3.0-0.5),Vector3(0.045,verga,0.09),viga,"madeira",false,b)
			for i in 6:
				_cx(folha+U*(0.03+(verga-0.06)*i/5),Vector3(largura,0.055,0.09),viga,"madeira",false,b)
		_cx(centro+U*0.22,Vector3(faixa,0.44,0.26),viga.darkened(0.16),"madeira",false,b)
	_cx(p+U*(verga+0.07),Vector3(w,0.14,0.3),viga,"madeira",false,b)
	_cx(p+U*(h-0.16),Vector3(w+0.4,0.29,0.39),viga,"madeira",false,b)

func _sala(p: Vector3, w: float, d: float, h: float, porta: float, cor: Color, madeira: Color, shoji := false, janelas := 1) -> void:
	for i in 4:
		var b := Basis(U,PI*0.5*i)
		var largura := w if i%2 == 0 else d
		var face := p+b.z*(d if i%2 == 0 else w)*0.5
		_parede(face,b,largura,h,porta if i == 0 else 0.0,janelas,cor,madeira,shoji)
		var canto := face+b.x*largura*0.5
		_cx(canto+U*h*0.5,Vector3(0.38,h,0.38),madeira,"madeira")
		_cx(canto+U*(h-0.4),Vector3(0.59,0.24,0.59),madeira.lightened(0.14),"madeira")
	_longe(p+U*h*0.5,Vector3(w,h,d),cor)
	_longe(p+U*(h-0.25),Vector3(w+0.4,0.51,d+0.4),madeira)

func _laje(p: Vector3, w: float, d: float, x: float, abertura: float, comprimento: float) -> void:
	for s: float in SINAIS:
		var largura := (w-abertura)*0.5-x*s
		_cx(p+R*s*(w-largura)*0.5-U*0.12,Vector3(largura,0.24,d),C.madeira_clara,"madeira",true)
		_cx(p+R*x+F*s*(d+comprimento)*0.25-U*0.12,Vector3(abertura,0.24,(d-comprimento)*0.5),C.madeira_clara,"madeira",true)

func _piso(p: Vector3, w: float, d: float, cor: Color) -> void:
	_cx(p-U*0.12,Vector3(w,0.24,d),cor,"madeira",true)
	var n := ceili(d/0.48)
	for i in range(1,n):
		var centro := p+F*d*(float(i)/n-0.5)+U*0.003
		_face(centro-R*w*0.5,centro+R*w*0.5,centro+R*w*0.5+F*0.018,centro-R*w*0.5+F*0.018,U,cor.darkened(0.27),"madeira")

func _divisoria(p: Vector3, d: float, h: float, cor: Color) -> void:
	for s: float in SINAIS:
		var centro := p+F*s*(d+1.8)*0.25
		_cx(centro+U*h*0.5,Vector3(0.16,h,(d-1.8)*0.5),cor,"fosco",true)
		_cx(p+F*s*0.98+U*h*0.5,Vector3(0.27,h,0.15),C.madeira_escura,"madeira")
	_cx(p+U*(h+2.35)*0.5,Vector3(0.16,h-2.35,1.8),C.madeira_escura,"madeira",true)

# Pequena rampa na borda do engawa. A cápsula não depende de subir degraus.
func _soleira(p: Vector3, w: float) -> void:
	var a := p+F*0.6-U*p.y
	_rampa(a,p,w,0.12)
	_cx((a+p)*0.5-_eixos(p-a).y*0.06,Vector3(w,0.12,a.distance_to(p)),C.madeira,"madeira",false,_eixos(p-a))

func _tatame(p: Vector3, nx: int, nz: int) -> void:
	for i in nx:
		for j in nz:
			var q := p+Vector3((i-(nx-1)*0.5)*1.48,0.012,(j-(nz-1)*0.5)*1.06)
			var tom: Color = C.areia.lerp(C.bambu,0.12 if (i+j)%2 else 0.25)
			var dx := R*0.72
			var dz := F*0.5125
			_face(q-dx-dz,q+dx-dz,q+dx+dz,q-dx+dz,U,tom,"fosco")
			for s: float in SINAIS:
				var centro := q+F*0.49*s+U*0.01
				_face(centro-R*0.72,centro+R*0.72,centro+R*0.72+F*0.035,centro-R*0.72+F*0.035,U,C.pinheiro,"fosco")

# Estandarte com flor de cinco pétalas desenhada na própria malha.
func _bandeira(p: Vector3, cor: Color) -> void:
	var centro := p+U*1.61
	_cx(centro,Vector3(1.04,1.92,0.04),cor)
	for s: float in SINAIS:
		_cx(centro+U*s*0.96,Vector3(1.22,0.075,0.085),C.dourado,"dourado")
	for i in 5:
		var eixo := U.rotated(F,TAU*i/5)
		var lado := eixo.cross(F)
		var q := centro+F*0.024
		_face(q,q+eixo*0.21+lado*0.13,q+eixo*0.39,q+eixo*0.21-lado*0.13,F,C.sakura_claro,"fosco")
	_cx(centro+F*0.036,Vector3(0.13,0.13,0.03),C.dourado,"dourado",false,Basis(F,PI/4))

func _casa(v: int, rural: bool) -> void:
	var sobrado := v == 1
	var w := 9.6 if sobrado else (8.8 if v == 0 else 8.0)
	var d := 7.8 if sobrado else 6.5
	var h := 3.1
	var p := U*0.16-F*0.55
	var frente := p+F*d*0.5
	var madeira: Color = C.vermelho_escuro if v == 2 else C.madeira_escura
	var tinta: Color = C.madeira_clara if rural else (C.areia if v == 0 else C.branco_castelo)
	var palha := rural or v == 2
	var telha: Color = C.palha if palha else (C.telha_azulada if sobrado else C.telha_escura)
	_entrada = frente + F*1.12
	_piso(p+F*0.7,w+0.75,d+1.7,C.madeira_clara)
	_soleira(frente+F*1.55,2.6)
	_tatame(p+R*0.33,2,2)
	_bandeira(p-F*(d*0.5-0.19),C.vermelho_escuro if v != 2 else C.telha_azulada)
	for i in 3:
		# no sobrado a viga para na borda do vão da escada (x 2,42 a 4,07): atravessando, a cabeça batia
		var fim := 2.35 if sobrado else w*0.5-0.1
		_cx(p+U*2.94+F*(i-1)*2.1+R*(fim-w*0.5+0.1)*0.5,Vector3(fim+w*0.5-0.1,0.2,0.2),madeira,"madeira")
	_sala(p,w,d,h,2.2,tinta,madeira,true)
	_divisoria(p-R*1.62,d,h,tinta)
	_loot.append_array([p+R*1.2-F*1.5,p-R*3+F*1.5,p-R*3-F*1.45])
	for s: float in SINAIS:
		var poste := frente+F*1.28+R*s*(w*0.5-0.25)
		_cx(poste+U*1.38,Vector3(0.19,2.76,0.19),madeira,"madeira",true)
		_cx(poste+U*0.14,Vector3(0.3,0.28,0.3),C.pedra_escura)
		_viga(poste+U*2.18,poste+U*2.72-R*s*0.6,0.14,0.14,madeira)
	_cx(frente+F*1.25+U*2.73,Vector3(w+0.6,0.18,0.21),madeira,"madeira")
	_cx(frente+F*0.73+U*2.91,Vector3(w+0.95,0.16,2.08),telha,"telha",false,Basis(R,0.18))
	_longe(frente+F*0.73+U*2.91,Vector3(w+0.95,0.16,2.08),telha,Basis(R,0.18))
	if sobrado:
		_escada(p+Vector3(3.25,0,2.35),p+Vector3(3.25,h,-2.35),1.65)
		p += U*h
		_laje(p,w+0.35,d+0.35,3.25,1.85,4.7)
		_sala(p,w,d,h,0,C.branco_castelo,madeira)
		_loot.append_array([p-R*2,p+R+F*1.9])
		_cx(p,Vector3(w+0.82,0.22,d+0.82),telha,"telha",false,Basis.IDENTITY,1)
		for s: float in SINAIS:
			_cx(p+R*s*(w*0.5+0.22),Vector3(0.42,0.24,d+0.6),telha,"telha")
	var teto := p+U*h
	_cx(teto-U*0.08,Vector3(w,0.14,d),madeira,"madeira",true)
	_telhado(teto,w+1.75,d+1.55,3.1 if palha else 2.15,telha)
	if palha:
		_frontao(teto+F*(d*0.5+0.7),3.7,1.6,3.3,Basis.IDENTITY,false,telha)
		for i in 5:
			_cx(teto+Vector3(i*0.72-1.44,3.24,0),Vector3(0.17,0.17,1.02),madeira,"madeira")
	if rural:
		for s: float in SINAIS:
			_feno(frente+R*s*2.98+F*0.72,1.0)

func _feno(p: Vector3, escala: float) -> void:
	_cx(p+U*0.38*escala,Vector3(1.4,0.76,0.86)*escala,C.palha,"fosco",true)
	for s: float in SINAIS:
		_cx(p+(U*0.38+R*s*0.38)*escala,Vector3(0.08,0.79,0.9)*escala,C.madeira,"madeira")

func _celeiro() -> void:
	var p := U*0.1
	_entrada = p+F*6
	_piso(p,12.3,10.4,C.madeira)
	_sala(p,12,10,6.25,4.6,C.madeira_clara,C.madeira_escura,false,2)
	for s: float in SINAIS:
		var folha := p+F*5.23+R*s*3.74
		_cx(folha+U*1.7,Vector3(2.8,3.4,0.16),C.vermelho_escuro,"madeira",true)
		for lado: float in SINAIS:
			_viga(folha+R*lado*1.3+F*0.12,folha-R*lado*1.3+F*0.12+U*3.4,0.14,0.14,C.palha)
		for i in 5:
			_cx(p+Vector3(6.13*s,3.1,i*2-4),Vector3(0.16,6.2,0.17),C.madeira_escura,"madeira")
		_cx(p+Vector3(s*5,1.5,-1.3),Vector3(0.27,3,0.27),C.madeira_escura,"madeira",true)
		_feno(p+Vector3(-4.6,0,s*1.6),1.22)
	var alto := p+U*3.15
	_piso(alto-F*3.1,12,3.8,C.madeira_clara)
	_escada(p+Vector3(3.5,0,3.7),alto+Vector3(3.5,0,-1.2),1.9)
	for i in 4:
		_feno(alto+Vector3(-4.8+i*1.52,0,-4.15),1.0)
	_feno(alto+Vector3(-4,0.76,-4.15),0.94)
	_loot.append_array([p-R*2,p+R*1.4-F*3,alto-R*2-F*2.2,alto+R*1.5-F*3.7])
	_telhado(p+U*6.25,14,12,3.6,C.palha)
	_frontao(p+U*6.25+F*5.87,6,2.15,5,Basis.IDENTITY,false,C.telha_escura)

# Muralha em talude. A fiada de cima recua em todos os lados.
func _muralha(p: Vector3) -> void:
	for i in 8:
		var recuo := i*0.28
		var centro := p+U*(i*0.5+0.25)
		_col(centro,Vector3(39.8-recuo*2,0.5,26.8-recuo*2))
		for j in 4:
			var b := Basis(U,j*PI/2)
			var x := (20.0 if j%2 == 0 else 13.5)-recuo
			var z := (13.5 if j%2 == 0 else 20.0)-recuo
			var n := ceili(x*1.25)
			var frente := centro+b.z*z
			var ini := -x
			for k in n:
				var fim := x if k == n-1 else -x+2*x*(k+1)/n+_rng.randf_range(-0.28,0.28)
				var a := frente+b.x*ini-U*0.25
				var c := frente+b.x*fim-U*0.25
				var tom: Color = C.rocha.lightened(_rng.randf_range(-0.19,0.21))
				_face(a,c,c+U*0.5-b.z*0.28-b.x*fim*0.28/x,a+U*0.5-b.z*0.28-b.x*ini*0.28/x,b.z+U*0.56,tom,"fosco")
				ini = fim
			if i == 0:
				_face(frente-b.x*x-U*0.25,frente+b.x*x-U*0.25,frente+b.x*(x-2.24)+U*3.75-b.z*2.24,frente-b.x*(x-2.24)+U*3.75-b.z*2.24,b.z,C.rocha,"fosco",1)
	_cx(p+U*3.91,Vector3(35.9,0.18,22.9),C.pedra,"fosco",true)
	_longe(p+U*3.91,Vector3(35.9,0.18,22.9),C.pedra)
	# Terraço do castelo. A escadaria chega entre as duas alas da guarda frontal.
	var piso := p+U*4
	for s: float in SINAIS:
		var canto := piso+R*17.82*s
		_balaustrada(canto-F*11.32,canto+F*11.32,C.vermelho_escuro)
		_balaustrada(piso+R*3.4*s+F*11.32,canto+F*11.32,C.vermelho_escuro)
	_balaustrada(piso-R*17.82-F*11.32,piso+R*17.82-F*11.32,C.vermelho_escuro)

func _peixe(p: Vector3, lado: float) -> void:
	var ouro: Color = C.dourado
	var cauda := p+R*lado*0.52+U*1.15
	_cil(p+U*0.29,0.32,0.52,ouro,"dourado",8,0.42)
	_viga(p+U*0.43,p+U*0.77+R*lado*0.46,0.48,0.52,ouro,"dourado")
	_viga(p+U*0.7+R*lado*0.46,cauda,0.29,0.33,ouro,"dourado")
	_cx(p+U*0.26-R*lado*0.36,Vector3(0.48,0.22,0.48),ouro,"dourado")
	for s: float in SINAIS:
		_viga(cauda,cauda+U*0.54+R*s*0.36,0.21,0.24,ouro,"dourado")
		_cx(p+F*s*0.36+U*0.36-R*lado*0.14,Vector3(0.12,0.12,0.07),C.telha_escura)

func _castelo() -> void:
	var base := -F*3.5
	_muralha(base)
	_escada(F*17, U*4+F*9.6, 6.6, true)
	_cx(Vector3(0,2,8.775),Vector3(6.6,4,1.65),C.pedra,"fosco",true)
	_longe(Vector3(0,2,8.775),Vector3(6.6,4,1.65),C.pedra)
	_entrada = F*8+U*4
	var p := base+U*4
	var alturas := 6.8
	var larguras := [20.0,17.0,14.0,11.0,8.5]
	var fundos := [18.0,16.5,15.0,11.0,8.0]
	for i in 5:
		var w: float = larguras[i]
		var d: float = fundos[i]
		var h := 4.42
		var teto := p+U*h
		var telha: Color = C.telha_escura if i%2 else C.telha_azulada
		if i < 3:
			_sala(p,w,d,h,3.6 if i == 0 else 0.0,C.branco_castelo,C.vermelho_jp,false,3 if i == 0 else 2)
			_bandeira(p-F*(d*0.5-0.19),C.vermelho_escuro)
			for j in 4:
				var lado := Basis(U,PI*j/2)
				var largura := w if j%2 == 0 else d
				var face := p+lado.z*((d if j%2 == 0 else w)*0.5+0.03)
				for k in 4:
					var centro := face+lado.x*largura*(k-1.5)*0.235+U*2.18
					var dx := lado.x*largura*0.084
					_face(centro-dx-U,centro+dx-U,centro+dx+U,centro-dx+U,lado.z,C.vermelho_escuro,"fosco",1)
			for s: float in SINAIS:
				_cx(p+F*s*(d*0.5-1.15)+U*4.19,Vector3(w-0.3,0.34,0.32),C.vermelho_escuro,"madeira")
			_loot.append_array([p+R*0.75,p+R*5-F*3,p-R*5+F*3])
			if i > 0:
				_laje(p,w+0.3,d+0.3,2.8 if i == 1 else -2.8,2.45,10.4)
			if i < 2:
				var s := 1.0 if i == 0 else -1.0
				_escada(p+Vector3(2.8*s,0,5.2*s),p+Vector3(2.8*s,alturas,-5.2*s),2.28)
			else:
				_cx(teto-U*0.12,Vector3(w,0.22,d),C.madeira,"madeira",true)
			if i == 0:
				for s: float in SINAIS:
					_divisoria(p+R*s*6.1,d,h,C.branco_castelo)
					_loot.append(p+R*s*8)
			for s: float in SINAIS:
				for t: float in SINAIS:
					var coluna := p+R*s*(w*0.5-1.45)+F*t*(d*0.5-1.65)
					_cx(coluna+U*h*0.5,Vector3(0.4,h,0.4),C.vermelho_jp,"madeira",true)
					_cx(coluna+U*0.3,Vector3(0.53,0.6,0.53),C.pedra_escura)
		else:
			_torre(p,w,d,h)
		# Forro alto ao redor da escada. A parede recua sob o próximo telhado.
		if i < 4:
			var miolo := Vector2(larguras[i+1],fundos[i+1])*0.5
			_telhado(teto,w+4.5,d+4.5,alturas-h,telha,miolo,true)
			for j in 4:
				var b := Basis(U,PI*j/2)
				var x := (w if j%2 == 0 else d)
				var z := (d if j%2 == 0 else w)
				var topo := teto+b.z*(z*0.5+0.04)
				_cx(topo-U*0.53,Vector3(x+0.18,0.09,0.26),C.dourado,"dourado",false,b)
				if j%2 == i%2 or (j == 0 and i == 1):
					_frontao(topo+b.z*2.04,x*0.48,2.28,3.7,b,i==2,telha)
		else:
			_telhado(teto,w+4.4,d+4.4,4.45,telha,Vector2.ZERO,true)
			_frontao(teto+F*5.88,7.0,3.6,5.2,Basis.IDENTITY,false,telha)
			for s: float in SINAIS:
				_peixe(teto+U*4.54+R*s*2.72,s)
		p += U*alturas
	for s: float in SINAIS:
		var ala := base+Vector3(s*13.96,4,0.6)
		_sala(ala,6.15,13,3.65,2.0,C.branco_castelo,C.vermelho_jp)
		_loot.append_array([ala-F*3,ala+F*2])
		_telhado(ala+U*3.65,8.8,15.2,2.85,C.telha_azulada,Vector2.ZERO,false,true)
		var torre := ala-F*3.18+U*5.3
		_torre(torre,5.2,5.5,3.15)
		_telhado(torre+U*3.15,7.6,7.7,2.85,C.telha_escura,Vector2.ZERO,true,true)
		_lampiao(Vector3(2.45*s,6.75,6.1),0.85)
	_telhado(Vector3(0,7.72,6.75),8.4,3.4,1.55,C.telha_escura,Vector2.ZERO,true,true)
	_frontao(Vector3(0,7.75,8.42),6.2,1.7,1.85,Basis.IDENTITY,true,C.telha_escura)

# Andar decorativo fechado, com venezianas de madeira.
func _torre(p: Vector3, w: float, d: float, h: float) -> void:
	var tam := Vector3(w,h,d)
	_cx(p+U*h*0.5,tam,C.branco_castelo,"fosco",true)
	_longe(p+U*h*0.5,tam,C.branco_castelo)
	_longe(p+U*0.5,Vector3(w+0.3,0.6,d+0.3),C.vermelho_jp)
	for j in 4:
		var b := Basis(U,j*PI/2)
		var x := w if j%2 == 0 else d
		var centro := p+b.z*(d if j%2 == 0 else w)*0.5
		for y: float in [0.39,h-0.4]:
			_cx(centro+U*y,Vector3(x+0.44,0.32,0.34),C.vermelho_jp,"madeira",false,b)
		for i in 4:
			_cx(centro+U*h*0.5+b.x*x*(i/3.0-0.5),Vector3(0.22,h,0.3),C.vermelho_escuro,"madeira",false,b)
			if i < 3:
				var janela := centro+U*h*0.5+b.x*x*((i-1)/3.0)+b.z*0.05
				_cx(janela,Vector3(x*0.21,h*0.43,0.12),C.telha_azulada,"fosco",false,b)
				_cx(janela+b.z*0.08,Vector3(0.09,h*0.43,0.09),C.madeira,"madeira",false,b)

func _portao() -> void:
	_entrada = F*3.55
	for s: float in SINAIS:
		var p := R*s*3.85
		_cx(p+U*2.05,Vector3(3.7,4.1,4.3),C.vermelho_escuro,"madeira",true)
		_longe(p+U*2.05,Vector3(3.7,4.1,4.3),C.vermelho_escuro)
		for t: float in SINAIS:
			for i in 4:
				var q := R*s*(2.24+i*1.08)+F*t*2.18
				_cx(q+U*2,Vector3(0.36,4,0.45),C.vermelho_jp,"madeira")
				_cx(q+U*0.32,Vector3(0.46,0.64,0.52),C.pedra)
				_cx(q+U*3.68,Vector3(0.65,0.28,0.67),C.dourado,"dourado")
		_lampiao(p+U*2.78+F*2.85,0.94)
	_cx(U*4.06,Vector3(12.45,0.49,5.7),C.madeira_escura,"madeira",true)
	_torre(U*4.2,11.8,4.85,3.05)
	_telhado(U*7.25,14.8,8.2,3.18,C.telha_azulada,Vector2.ZERO,true)
	_frontao(U*7.25+F*4,5.1,1.73,3.22,Basis.IDENTITY,true,C.telha_escura)

func _templo() -> void:
	var p := U*0.84-F*0.8
	_entrada = p+F*5.55
	_piso(p,16,12.8,C.vermelho_escuro)
	_cx(p-U*0.52,Vector3(15.3,0.64,12.1),C.pedra,"fosco",true)
	_longe(p-U*0.42,Vector3(16,0.84,12.8),C.vermelho_jp)
	_escada(F*7.35,p+F*6.4,4.2,true)
	_tatame(p,4,3)
	_bandeira(p-F*3.8,C.telha_azulada)
	for s: float in SINAIS:
		for t: float in SINAIS:
			var coluna := p+R*s*3.75+F*t*2.87
			_cx(coluna+U*2.22,Vector3(0.29,4.44,0.29),C.vermelho_jp,"madeira",true)
			_cx(coluna+U*0.28,Vector3(0.39,0.56,0.39),C.madeira_escura,"madeira")
			_cx(coluna+U*0.59,Vector3(0.41,0.07,0.41),C.dourado,"dourado")
		_cx(p+F*s*2.87+U*4.23,Vector3(10.9,0.32,0.35),C.vermelho_escuro,"madeira")
	_sala(p,11,8,4.55,3.5,C.branco_castelo,C.vermelho_jp,true,2)
	for s: float in SINAIS:
		for x: float in [-7.1,-2.68,2.68,7.1]:
			var poste := p+Vector3(x,0,s*5.48)
			_cil(poste+U*2.21,0.21,4.42,C.vermelho_jp,"fosco",8)
			_col(poste+U*2.21,Vector3(0.4,4.42,0.4))
			_cil(poste+U*0.21,0.33,0.42,C.pedra,"fosco",8)
			_cil(poste+U*3.95,0.3,0.22,C.dourado,"dourado",8)
			_cx(poste+U*4.29,Vector3(1.26,0.3,0.84),C.vermelho_escuro)
		_cx(p+F*s*5.48+U*4.47,Vector3(16.3,0.26,0.54),C.vermelho_jp)
		_lampiao(p+Vector3(s*3.45,3.26,5.52),1.2)
		for y: float in [0.4,0.94]:
			_cx(p+Vector3(s*7.82,y,0),Vector3(0.14,0.14,12.6),C.vermelho_jp,"madeira")
			_cx(p+Vector3(s*5.02,y,6.24),Vector3(5.7,0.14,0.14),C.vermelho_jp,"madeira")
		_col(p+Vector3(s*7.82,0.53,0),Vector3(0.19,1.06,12.68))
		_col(p+Vector3(s*5.02,0.53,6.24),Vector3(5.78,1.06,0.19))
		for i in 7:
			_cx(p+Vector3(s*7.82,0.53,2.08*i-6.24),Vector3(0.19,1.06,0.19),C.vermelho_escuro)
		for i in 3:
			_cx(p+Vector3(s*(2.23+1.85*i),0.53,6.24),Vector3(0.19,1.06,0.19),C.vermelho_escuro)
	_cx(p+U*4.52,Vector3(11,0.19,8),C.madeira_escura,"madeira",true)
	_telhado(p+U*4.55,19,15.6,4.95,C.telha_azulada,Vector2.ZERO,true)
	_frontao(p+U*4.58+F*7.67,7.5,2.22,5.7,Basis.IDENTITY,true,C.telha_escura)
	_loot.append_array([p-R*3,p+R*3,p-F*2.65])

func _pagode() -> void:
	var p := U*0.16
	_entrada = p+F*3.25
	_piso(p,7,7,C.madeira)
	_soleira(p+F*3.5,2.4)
	_bandeira(p-F*2.31,C.vermelho_escuro)
	_tatame(p,2,2)
	_sala(p,5,5,3.3,1.98,C.branco_castelo,C.vermelho_jp)
	_loot.append_array([p-R*1.5,p+R*1.5])
	for i in 3:
		var w := 9.2-i*1.28
		if i > 0:
			_torre(p,w-4.2,w-4.2,3.3)
		_telhado(p+U*3.3,w,w,2.18,C.telha_azulada,Vector2.ZERO,true,true)
		p += U*4.35
	_cil(p+U*2.15,0.23,2.98,C.dourado,"dourado",8,0.04)
	_longe(p+U*2.15,Vector3(0.27,2.98,0.27),C.dourado)
	for i in 7:
		_cil(p+U*(1.34+i*0.26),0.61-0.061*i,0.13,C.dourado,"dourado")

func _torii(grande: bool) -> void:
	var k := 1.0 if grande else 0.445
	_entrada = F*1.35
	for s: float in SINAIS:
		var p := R*s*5.63*k
		_cil(p+U*4.02*k,0.52*k,8.04*k,C.vermelho_jp,"fosco",12,0.44*k)
		_cil(p+U*0.69*k,0.63*k,1.38*k,C.telha_azulada)
		_cil(p+U*1.43*k,0.61*k,0.1*k,C.dourado,"dourado")
		_cil(p+U*7.72*k,0.76*k,0.4*k,C.vermelho_escuro)
		_col(p+U*4*k,Vector3(1.26,8,1.26)*k)
		_longe(p+U*4*k,Vector3(1,8,1)*k,C.vermelho_jp)
	_cx(U*6.1*k,Vector3(14.1,0.55,0.49)*k,C.vermelho_jp)
	_longe(U*6.1*k,Vector3(14.1,0.55,0.49)*k,C.vermelho_jp)
	_cx(U*7.05*k,Vector3(1.42,1.94,0.58)*k,C.vermelho_escuro)
	_cx(U*7.05*k,Vector3(1.1,1.59,0.65)*k,C.dourado,"dourado")
	_cx(U*7.05*k,Vector3(0.92,1.4,0.7)*k,C.telha_azulada)
	_cx(U*7.05*k,Vector3(0.46,0.46,0.76)*k,C.dourado,"dourado",false,Basis(F,PI/4))
	for i in 8:
		var a := (i-4)*0.25
		var b := a+0.25
		var ini := Vector3(a*8,8.08+0.68*pow(a,4),0)*k
		var fim := Vector3(b*8,8.08+0.68*pow(b,4),0)*k
		_viga(ini,fim,1.0*k,0.51*k,C.vermelho_jp)
		_viga(ini+U*0.37*k,fim+U*0.37*k,1.34*k,0.29*k,C.telha_azulada,"telha")
		_viga(ini,fim,1.15*k,0.69*k,C.telha_azulada,"fosco",false,1)

# Transição contínua no coroamento. No vão curto, rampa quase constante
# até os dois metros centrais para aproveitar a flecha permitida pelos 20°.
func _arco(z: float, d: float, h: float) -> Vector3:
	var u := absf(z)*2/d
	var t := 0.16 if d == 12.0 else 0.55
	var y := 1.0-u*u/(2*t-t*t) if u < t else (1.0-u)/(1.0-t*0.5)
	return Vector3(0,h*y,z)

func _ponte(arco: bool, v: int) -> void:
	var d: float = [12.0,20.0,30.0][v] if arco else [8.0,14.0][v]
	var w := 4.0 if arco else 3.0
	var h: float = [2.0,2.55,3.0][v] if arco else 0.11
	var n := maxi(20,ceili(d/2.0)*2) if arco else 8
	var tinta: Color = C.vermelho_jp if arco else C.madeira
	var piso: Color = C.vermelho_escuro if arco else C.madeira_clara
	_entrada = F*(d*0.5+0.75)
	for lod in 2:
		var tramos := 8 if lod else n
		for i in tramos:
			var a := _arco(d*(float(i)/tramos-0.5),d,h)
			var b := _arco(d*(float(i+1)/tramos-0.5),d,h)
			var base := _eixos(b-a)
			var meio := (a+b)*0.5
			var comp := a.distance_to(b)
			_cx(meio-base.y*0.155,Vector3(w,0.31,comp),piso,"madeira",false,base,lod)
			var inicio := a+base.z*0.08 if i == 0 else a
			var fim := b-base.z*0.08 if i == tramos-1 else b
			if not lod:
				_rampa(a,b,w,0.3)
				for j in 4:
					var q := a.lerp(b,(j+0.5)/4.0)+base.y*0.008
					var x := R*(w*0.5-0.14)
					var z := base.z*0.011
					_face(q-x-z,q+x-z,q+x+z,q-x+z,base.y,piso.darkened(0.42),"madeira")
			for s: float in SINAIS:
				var x := R*s*(w*0.5-0.14)
				_viga(inicio+x+U,fim+x+U,0.19,0.15,tinta,"madeira",false,lod)
				if not lod:
					_viga(inicio+x+U*0.5,fim+x+U*0.5,0.11,0.11,tinta)
					_viga(inicio+x-U*0.29,fim+x-U*0.29,0.24,0.35,tinta)
					_guarda(inicio+x,fim+x,0.2,1.09)
	for i in range(0,n+1,2):
		var p := _arco(clampf(d*(float(i)/n-0.5),-d*0.5+0.14,d*0.5-0.14),d,h)
		for s: float in SINAIS:
			var q := p+R*s*(w*0.5-0.14)
			_cx(q+U*0.36,Vector3(0.24,1.58,0.24),tinta,"madeira")
			_cx(q+U*1.16,Vector3(0.28,0.12,0.28),C.telha_escura,"metal")
			var altura_poste := 1.41 if arco and i%4 == 0 else 1.22
			_col(q+U*altura_poste*0.5,Vector3(0.28,altura_poste,0.28))
			if arco and i%4 == 0:
				_cil(q+U*1.31,0.12,0.2,C.dourado,"dourado",8,0.035)
			if i%4 == 0:
				_longe(q+U*0.5,Vector3(0.24,1.15,0.24),tinta)

func _lampiao(p: Vector3, k: float) -> void:
	_cil(p,0.38*k,0.71*k,C.outono_laranja,"papel",12)
	for s: float in SINAIS:
		_cil(p+U*s*0.44*k,(0.38 if s<0 else 0.24)*k,0.18*k,C.outono_laranja,"papel",12,(0.24 if s<0 else 0.38)*k)
		_cil(p+U*s*0.56*k,0.24*k,0.11*k,C.telha_azulada,"metal")
		for i in 2:
			_cil(p+U*s*(0.14+i*0.17)*k,0.387*k,0.026*k,C.vermelho_escuro,"fosco",12)
	_cil(p-U*0.72*k,0.041*k,0.27*k,C.vermelho_jp,"fosco",6,0.085*k)

func _poste() -> void:
	var p := -R*0.42
	_cx(p+U*1.49,Vector3(0.18,2.98,0.18),C.vermelho_escuro,"madeira",true)
	_cx(p+U*0.26,Vector3(0.34,0.52,0.34),C.pedra_escura,"fosco",true)
	_cx(U*2.87,Vector3(1.54,0.15,0.24),C.telha_escura,"madeira")
	_viga(p+U*2.37,U*2.83,0.09,0.09,C.madeira)
	_cil(R*0.36+U*2.72,0.033,0.35,C.telha_escura)
	_lampiao(R*0.36+U*1.98,1.0)
	_longe(p+U*1.48,Vector3(0.19,2.96,0.19),C.vermelho_escuro)
	_longe(U*2.87,Vector3(1.54,0.15,0.24),C.telha_escura)
	_longe(R*0.36+U*2.1,Vector3(0.68,1.1,0.68),C.outono_laranja)

func _toro() -> void:
	_cil(U*0.14,0.49,0.28,C.pedra_escura,"fosco",8,0.32)
	_cil(U*0.57,0.21,0.72,C.pedra,"fosco",8,0.16)
	_cil(U*0.98,0.29,0.22,C.pedra,"fosco",8,0.48)
	_cx(U*1.29,Vector3(0.49,0.42,0.49),C.palha,"luz")
	for x: float in SINAIS:
		for z: float in SINAIS:
			_cx(Vector3(x*0.28,1.32,z*0.28),Vector3(0.11,0.51,0.11),C.pedra)
	_cil(U*1.68,0.67,0.33,C.pedra_escura,"fosco",8,0.14)
	_cil(U*1.95,0.15,0.25,C.pedra,"fosco",8,0.04)
	_col(U*0.95,Vector3(0.76,1.9,0.76))
	_longe(U*0.55,Vector3(0.4,1.1,0.4),C.pedra)
	_longe(U*1.29,Vector3(0.59,0.52,0.59),C.palha)
	_longe(U*1.66,Vector3(1.07,0.29,1.07),C.pedra_escura)

func _cerca() -> void:
	for i in 23:
		var x := (i-11)*0.1735
		var h := _rng.randf_range(1.42,1.61)
		var cor: Color = C.bambu.lerp(C.palha,_rng.randf_range(0.0,0.72))
		_cil(Vector3(x,h*0.5,0),0.085,h,cor,"madeira",6)
		for j in 3:
			_cil(Vector3(x,0.19+j*0.51+_rng.randf_range(-0.07,0.07),0),0.091,0.04,cor.darkened(0.21),"madeira",6)
	for s: float in SINAIS:
		for y: float in [0.39,1.16]:
			_cx(Vector3(0,y,s*0.091),Vector3(4,0.1,0.077),C.madeira,"madeira")
			for i in 5:
				_cx(Vector3(i*0.87-1.74,y,s*0.1),Vector3(0.05,0.19,0.085),C.madeira_escura,"madeira")
	_col(U*0.77,Vector3(4,1.54,0.25))
	_longe(U*0.77,Vector3(4,1.54,0.22),C.bambu)
	for y: float in [0.39,1.16]:
		_longe(U*y,Vector3(4,0.1,0.26),C.madeira)

func _santuario() -> void:
	_entrada = F*1.65
	_cx(U*0.26,Vector3(2.55,0.52,1.96),C.pedra,"fosco",true)
	_cx(U*1.26,Vector3(1.84,1.52,1.34),C.vermelho_escuro,"madeira",true)
	_cx(U*1.31+F*0.71,Vector3(1.48,1.12,0.09),C.madeira_escura,"madeira")
	for i in 9:
		_cx(Vector3(i*0.18-0.72,1.31,0.78),Vector3(0.065,1.12,0.09),C.vermelho_jp,"madeira")
	for s: float in SINAIS:
		_cx(R*s*0.97+F*0.77+U*1.27,Vector3(0.17,1.63,0.17),C.vermelho_jp,"madeira")
		_lampiao(Vector3(s*1.23,1.47,0.91),0.48)
	_cx(F*0.97+U*0.71,Vector3(1.34,0.43,0.42),C.madeira,"madeira",true)
	_cx(F*1.19+U*0.72,Vector3(0.23,0.23,0.04),C.dourado,"dourado",false,Basis(F,PI/4))
	_longe(U*1.03,Vector3(2.11,2.06,1.66),C.vermelho_jp)
	_telhado(U*2.06,3.32,2.82,1.26,C.telha_azulada,Vector2.ZERO,true)
	_frontao(U*2.08+F*1.35,2.48,0.89,1.26,Basis.IDENTITY,false,C.telha_escura)
