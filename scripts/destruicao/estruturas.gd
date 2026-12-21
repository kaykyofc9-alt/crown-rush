class_name Estruturas
## Monta estruturas feitas de peças da grade (DestructiblePiece). O pai deve ficar na origem
## do mundo (sem transformação), porque as posições são globais.


## Cria uma peça na célula `base + local` (local girado `giro` × 90° em volta de Y).
static func peca(pai: Node, origem: Vector3, base: Vector3i, local: Vector3i, giro: int, forma: DestructiblePiece.Forma,
		mat: DestructiblePiece.MaterialType, ancorada: bool, parapeito := 0) -> DestructiblePiece:
	var l := _girar(local, giro)
	var p := DestructiblePiece.new()
	p.forma = forma
	p.material_type = mat
	p.is_grounded = ancorada
	p.parapeito = parapeito
	p.grid_coordinates = base + l
	p.position = origem + Vector3(l.x * DestructiblePiece.CELULA.x, l.y * DestructiblePiece.CELULA.y, l.z * DestructiblePiece.CELULA.z)
	p.rotation.y = giro * PI * 0.5
	pai.add_child(p)
	return p

static func _girar(v: Vector3i, giro: int) -> Vector3i:
	var r := v
	for i in posmod(giro, 4):
		r = Vector3i(r.z, r.y, -r.x)   # +90° em volta de Y (mesmo sentido de rotation.y)
	return r

## Torre de vigia 3×3: 8 pilares (2 andares), piso com parapeito no alto (4 m) e duas
## rampas de acesso. 19 peças. Derrubar os 4 pilares de baixo E as rampas faz tudo cair.
static func torre_vigia(pai: Node, origem: Vector3, giro := 0, mat := DestructiblePiece.MaterialType.MADEIRA) -> Array[DestructiblePiece]:
	var base := DestructiblePiece.coords_de(origem)
	var r: Array[DestructiblePiece] = []
	for x in [-1, 1]:
		for z in [-1, 1]:
			r.append(peca(pai, origem, base, Vector3i(x, 0, z), giro, DestructiblePiece.Forma.PILAR, mat, true))
			r.append(peca(pai, origem, base, Vector3i(x, 1, z), giro, DestructiblePiece.Forma.PILAR, mat, false))
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			var borda := 0
			if z == -1 and x != 0:
				borda |= 1        # norte (lado da rampa fica aberto no meio)
			if z == 1:
				borda |= 2
			if x == 1:
				borda |= 4
			if x == -1:
				borda |= 8
			r.append(peca(pai, origem, base, Vector3i(x, 2, z), giro, DestructiblePiece.Forma.PISO, mat, false, borda))
	r.append(peca(pai, origem, base, Vector3i(0, 0, -3), giro, DestructiblePiece.Forma.RAMPA, mat, true))
	r.append(peca(pai, origem, base, Vector3i(0, 1, -2), giro, DestructiblePiece.Forma.RAMPA, mat, false))
	return r

## Estrutura de treino/teste: coluna de 5 blocos, ponte de 2 blocos até uma 2ª coluna de 4,
## e uma parede de madeira 3×2 ao lado. Derrubar a base de uma coluna não derruba nada (a ponte
## segura pela outra); derrubar as duas bases faz tudo desmoronar em cadeia.
static func torre_teste(pai: Node, origem: Vector3, mat := DestructiblePiece.MaterialType.PEDRA, com_parede := true) -> Array[DestructiblePiece]:
	var base := DestructiblePiece.coords_de(origem)
	var r: Array[DestructiblePiece] = []
	for y in 5:
		r.append(peca(pai, origem, base, Vector3i(0, y, 0), 0, DestructiblePiece.Forma.BLOCO, mat, y == 0))
	for y in 4:
		r.append(peca(pai, origem, base, Vector3i(3, y, 0), 0, DestructiblePiece.Forma.BLOCO, mat, y == 0))
	r.append(peca(pai, origem, base, Vector3i(1, 4, 0), 0, DestructiblePiece.Forma.BLOCO, mat, false))
	r.append(peca(pai, origem, base, Vector3i(2, 4, 0), 0, DestructiblePiece.Forma.BLOCO, mat, false))
	r.append(peca(pai, origem, base, Vector3i(3, 4, 0), 0, DestructiblePiece.Forma.BLOCO, mat, false))
	for x in (3 if com_parede else 0):
		for y in 2:
			r.append(peca(pai, origem, base, Vector3i(-3 + x, y, 3), 0, DestructiblePiece.Forma.PAREDE, DestructiblePiece.MaterialType.MADEIRA, y == 0))
	return r
