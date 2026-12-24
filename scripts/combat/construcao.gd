class_name Construcao
## Regras de construção (iguais para jogador e bots): onde a peça entra na grade, se pode,
## quanto custa e criação. Peças: parede, rampa e piso (DestructiblePiece.Forma).

const FORMAS := [DestructiblePiece.Forma.PAREDE, DestructiblePiece.Forma.RAMPA, DestructiblePiece.Forma.PISO]
const NOMES := ["Parede", "Rampa", "Piso"]

## Direção cardinal (no plano) mais próxima de "d".
static func cardinal(d: Vector3) -> Vector3:
	if absf(d.x) > absf(d.z):
		return Vector3(signf(d.x), 0, 0)
	return Vector3(0, 0, signf(d.z) if d.z != 0.0 else -1.0)

## Onde a peça "forma" entraria para o personagem "a" (olhando para "dir").
## Devolve {ok, coords, xf, apoiada, motivo}.
static func alvo(a: Actor, forma: int, dir: Vector3) -> Dictionary:
	var f := cardinal(Vector3(dir.x, 0, dir.z))
	var cel := DestructiblePiece.CELULA
	var pe := a.global_position
	# piso e rampa: célula à frente; parede: na frente, na borda do passo
	var dist := cel.x * (0.95 if forma == DestructiblePiece.Forma.PAREDE else 1.0)
	var p := pe + f * dist
	# olhando bem para cima com rampa/piso: um nível acima (escada contínua)
	var nivel := floori((pe.y + 0.25) / cel.y)
	if forma != DestructiblePiece.Forma.PAREDE and dir.y > 0.45:
		nivel += 1
	var coords := Vector3i(roundi(p.x / cel.x), nivel, roundi(p.z / cel.z))
	var base := Vector3(coords.x * cel.x, coords.y * cel.y, coords.z * cel.z)
	var rot := atan2(f.x, f.z)   # +Z local olhando para longe do construtor
	var xf := Transform3D(Basis(Vector3.UP, rot), base)
	var r := {"ok": false, "coords": coords, "xf": xf, "apoiada": false, "motivo": ""}
	if BuildingGridManager.get_piece(coords) != null:
		r.motivo = "ocupado"
		return r
	# chão logo abaixo (terreno, prédio, pedra) ou peça vizinha = apoio
	var space := a.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.2, 0), base + Vector3(0, -0.9, 0), Actor.LAYER_WORLD)
	var h := space.intersect_ray(q)
	var apoiada := not h.is_empty() and not (h.collider is DestructiblePiece)
	var vizinho := false
	for d in BuildingGridManager.VIZINHOS:
		if BuildingGridManager.get_piece(coords + d) != null:
			vizinho = true
			break
	if not apoiada and not vizinho:
		r.motivo = "sem apoio"
		return r
	# não pode nascer dentro de alguém
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(cel.x * 0.9, cel.y * 0.8, 0.3 if forma == DestructiblePiece.Forma.PAREDE else cel.z * 0.9)
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = caixa
	pq.transform = Transform3D(xf.basis, base + Vector3(0, cel.y * 0.5, 0))
	pq.collision_mask = Actor.LAYER_ACTORS
	pq.exclude = [a.get_rid()] if forma != DestructiblePiece.Forma.PAREDE else []
	if not space.intersect_shape(pq, 1).is_empty():
		r.motivo = "alguém no caminho"
		return r
	r.ok = true
	r.apoiada = apoiada
	return r

## Material a usar: o escolhido se der, senão o que tiver mais.
static func material_para(inv: Inventory, preferido: int) -> int:
	if inv.materiais[preferido] >= DestruicaoDados.CUSTO_PECA:
		return preferido
	var melhor := -1
	for m in 3:
		if inv.materiais[m] >= DestruicaoDados.CUSTO_PECA and (melhor < 0 or inv.materiais[m] > inv.materiais[melhor]):
			melhor = m
	return melhor

## Constrói (gasta material). Devolve a peça ou null.
static func construir(arena: Node, a: Actor, forma: int, dir: Vector3, preferido: int) -> PecaConstruida:
	var mat := material_para(a.inventory, preferido)
	if mat < 0:
		return null
	var r := alvo(a, forma, dir)
	if not r.ok:
		return null
	a.inventory.materiais[mat] -= DestruicaoDados.CUSTO_PECA
	var pc := PecaConstruida.new()
	pc.forma = forma
	pc.material_type = mat
	pc.is_grounded = r.apoiada
	pc.dono = a
	var coords: Vector3i = r.coords
	pc.grid_coordinates = coords
	pc.transform = r.xf
	arena.add_child(pc)
	CenarioRede.contar(["k", coords, forma, mat, r.xf, r.apoiada, arena.actors.find(a)])
	Sfx.play_at("construir_" + ["madeira", "pedra", "metal"][mat], (r.xf as Transform3D).origin, -2.0 if a.is_player else -8.0)
	return pc
