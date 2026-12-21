@tool
extends "res://scripts/buildings/pilotos.gd"
## Equipamentos dos edifícios urbanos. As peças repetidas usam o mesmo
## MultiMesh por planta, com caixas de colisão independentes do LOD.
const TURQUESA := Color("45cfc4")
const VIDRO := Color("69bcea")
const ACO := Color("adbfd2")
const MARFIM := Color("fff9e9")
const LARANJA := Color("fa7741")

func _monitor(p: Vector3, b: Basis, clinico := false) -> void:
	caixa(p+U*0.18,Vector3(0.1,0.36,0.12),NOITE,b)
	caixa(p+U*0.035,Vector3(0.54,0.07,0.34),PEDRA,b)
	var centro := p+U*0.48
	chanfro(centro,Vector3(1.05,0.14,0.72),0.075,OSSO if clinico else NOITE,b*VERTICAL)
	var tela := centro+b.z*0.08
	caixa(tela,Vector3(0.91,0.58,0.03),TINTA,b)
	if clinico:
		var ultimo := tela-b.x*0.4+b.z*0.03
		for v: Vector2 in [Vector2(-0.2,0),Vector2(-0.11,0.14),Vector2(0,-0.19),Vector2(0.1,0.23),Vector2(0.18,0),Vector2(0.41,0)]:
			var fim := tela+b.x*v.x+U*v.y+b.z*0.03
			viga(ultimo,fim,0.029,0.029,GELO)
			ultimo = fim
	else:
		for j in 4:
			caixa(tela+b*Vector3(-0.1,0.17-j*0.11,0.021),Vector3(0.6-j%2*0.25,0.04,0.016),VIDRO if j else GELO,b)

func _recepcao(p: Vector3) -> void:
	chanfro(p+U*0.51,Vector3(4.6,1.02,1.28),0.31,friso,ID,true)
	chanfro(p+U*1.04,Vector3(4.8,0.14,1.39),0.33,MEL)
	for s: float in LADOS:
		chanfro(p+U*(0.54+s*0.36),Vector3(4.67,0.06,1.32),0.32,OURO)
		_monitor(p+X*s*1.28+U*1.11,Basis(U,PI+s*0.31))
		repetir("Cadeiras",p+X*s*1.28-Z*1.23,Basis(U,PI),_cadeira)
		for j in 4:
			caixa(p+Vector3(s*(0.79+0.32*j),0.54,0.65),Vector3(0.13,0.58,0.035),madeira)
	disco(p+Vector3(0,0.55,0.66),0.41,0.06,NOITE,VERTICAL)
	disco(p+Vector3(0,0.55,0.71),0.32,0.06,OURO,VERTICAL)
	disco(p+U*1.15,0.18,0.08,NOITE)
	disco(p+U*1.24,0.14,0.12,OURO)
	disco(p+U*1.34,0.046,0.08,NOITE)

func _leito(clinico: bool) -> void:
	var w := 1.44 if clinico else 2.29
	var tecido := TURQUESA if clinico else friso
	var estrutura := ACO if clinico else madeira
	chanfro(U*0.32,Vector3(w,0.39,2.65),0.15,estrutura)
	chanfro(U*0.61,Vector3(w,0.26,2.56),0.16,MARFIM)
	chanfro(U*0.74+Z*0.42,Vector3(w+0.03,0.19,1.75),0.1,tecido)
	chanfro(U*0.84-Z*0.37,Vector3(w+0.04,0.06,0.23),0.05,GELO if clinico else OURO)
	chanfro(U*0.71-Z*1.31,Vector3(w+0.11,0.98,0.16),0.06,estrutura)
	for s: float in LADOS:
		chanfro(Vector3(s*w*0.23,0.84,-0.89),Vector3(w*0.42,0.22,0.61),0.12,OSSO)
		for t: float in LADOS:
			disco(Vector3(s*(w/2-0.14),0.13,t*1.1),0.13,0.12,NOITE,Basis(Z,PI/2),8)
		if clinico:
			var q := X*s*w/2+U*0.92
			caixa(q,Vector3(0.05,0.06,1.48),PEDRA)
			for t: float in LADOS:
				caixa(q+Z*t*0.7-U*0.25,Vector3(0.05,0.5,0.05),PEDRA)
	if clinico:
		_monitor(Vector3(0,1.13,-1.33),ID,true)
		var haste := Vector3(0.87,0,-1.15)
		disco(haste+U*1.16,0.032,2.32,PEDRA,ID,6)
		caixa(haste+U*2.32,Vector3(0.45,0.045,0.05),PEDRA)
		chanfro(haste+Vector3(-0.16,2.08,0),Vector3(0.26,0.42,0.14),0.065,MARFIM)
		caixa(haste+Vector3(-0.16,2.02,0.075),Vector3(0.21,0.2,0.02),VIDRO)

func _quarto(p: Vector3, clinico: bool) -> void:
	var b := Basis(U,PI/2)
	_tapete(p+X*1.65,4.93,5.4,Color("86c8ce") if clinico else madeira)
	for s: float in (LADOS if clinico else [0.0]):
		var cama := p+Z*s*1.42
		repetir("Leitos",cama,b,_leito.bind(clinico))
		colisor(cama+U*0.41,Vector3(2.66,0.82,1.42 if clinico else 2.28))
	if clinico:
		return
	for s: float in LADOS:
		var q := p+Vector3(0.12,0,s*2.41)
		chanfro(q+U*0.36,Vector3(0.86,0.72,0.86),0.08,MEL,ID,true)
		disco(q+U,0.065,0.56,NOITE)
		disco(q+U*1.32,0.32,0.41,OURO,ID,8)
		disco(q+U*1.18,0.33,0.06,OSSO,ID,8)
	# A cabeceira fica recuada da janela. O mural vai na divisória central.
	var lado := signf(p.z)
	_mural(Vector3(p.x+1.13,p.y+1.88,lado*0.2),Basis(U,PI if lado<0 else 0),false)

func _refeitorio() -> void:
	disco(U*0.08,0.55,0.15,NOITE)
	disco(U*0.42,0.11,0.78,OURO)
	disco(U*0.82,1.0,0.14,CEDRO,ID,16)
	disco(U*0.9,0.95,0.04,OSSO,ID,16)
	for j in 4:
		var b := Basis(U,j*PI/2)
		disco(U*0.94+b.z*0.63,0.24,0.045,JADE)
		disco(U*0.97+b.z*0.63,0.19,0.04,PAPEL)
		disco(U*1.02+b.z*0.63+b.x*0.31,0.072,0.2,VIDRO,ID,8)
	disco(U*1.08,0.13,0.32,friso)
	for j in 5:
		disco(U*1.29+Basis(U,j*TAU/5).z*0.13,0.12,0.16,ROSA,ID,6)

func _mesa_jantar(p: Vector3) -> void:
	repetir("Jantar",p,ID,_refeitorio)
	colisor(p+U*0.47,Vector3(2,0.94,2))
	for i in 4:
		var b := Basis(U,i*PI/2)
		repetir("Cadeiras",p+b.z*1.34,b,_cadeira)
		colisor(p+b.z*1.34+U*0.41,Vector3(0.55,0.82,0.55))

func _sofa(p: Vector3, b: Basis) -> void:
	chanfro(p+U*0.33,Vector3(3.6,0.61,1.15),0.2,madeira,b,true)
	for i in 3:
		var q := p+b.x*(i-1)
		chanfro(q+U*0.62,Vector3(0.98,0.23,1.05),0.12,friso)
		chanfro(q+U*0.92-b.z*0.45,Vector3(0.98,0.69,0.28),0.13,friso.lightened(0.14),b)
	for s: float in LADOS:
		chanfro(p+b.x*s*1.64+U*0.66,Vector3(0.34,0.56,1.12),0.14,madeira,b)

func _arquivo(p: Vector3) -> void:
	for i in 5:
		repetir("Armarios",p+X*((i-2)*0.73),ID,_armario)
	colisor(p+U*1.04,Vector3(3.65,2.08,0.68))

func _viatura_bombeiros(p: Vector3) -> void:
	# Peça estática da garagem com rodas, mangueiras e escada de teto.
	chanfro(p+U*0.59,Vector3(2.56,0.46,6.42),0.19,NOITE,ID,true)
	chanfro(p+U*1.38-Z*1.1,Vector3(2.49,1.55,4.03),0.11,LACA,ID,true)
	var cabine := p+Z*2.04
	chanfro(cabine+U*1.32,Vector3(2.63,1.43,2.27),0.21,LACA,ID,true)
	chanfro(cabine+U*2.08,Vector3(2.52,0.95,2.15),0.24,TINTA,ID,true)
	chanfro(cabine+U*2.57,Vector3(2.71,0.17,2.3),0.22,MARFIM)
	var frente := cabine+Z*1.15
	for s: float in LADOS:
		caixa(frente+X*s*0.53+U*2.08-Z*0.068,Vector3(0.96,0.72,0.065),VIDRO)
		caixa(frente+X*s*0.99+U*1.13,Vector3(0.41,0.32,0.12),OSSO)
		disco(frente+X*s*0.99+U*1.12+Z*0.066,0.12,0.06,OURO,VERTICAL)
		disco(cabine+X*s*0.77+U*2.8,0.24,0.32,ROSA)
		caixa(cabine+X*s*1.27+U*2.09,Vector3(0.05,0.7,1.52),VIDRO)
		caixa(p+X*s*1.27+U*1.5,Vector3(0.11,0.21,6.02),OURO)
		var b := Basis(Z,PI/2)
		for z: float in [-2.2,-1.05,2.0]:
			var roda := p+Vector3(s*1.24,0.55,z)
			disco(roda,0.55,0.36,NOITE,b)
			disco(roda+X*s*0.19,0.32,0.07,ACO,b)
			disco(roda+X*s*0.24,0.16,0.06,LACA,b)
		for j in 4:
			disco(p+Vector3(1.29*s,1.53,-1.39),0.58-j*0.14,0.16+j*0.04,OURO if j%2 else NOITE,b)
		caixa(p+Vector3(0.48*s,2.36,-1.07),Vector3(0.09,0.28,4.0),ACO)
	for i in 10:
		caixa(p+Vector3(0,2.41,-2.9+i*0.4),Vector3(0.94,0.09,0.12),OSSO)
	for i in 4:
		caixa(frente+U*(0.94+0.14*i),Vector3(1.28,0.093,0.1),NOITE)
	chanfro(frente+U*0.66,Vector3(2.79,0.26,0.45),0.15,ACO)
