extends Node3D
## Teste automático da destruição modular. Imprime OK/FALHA e DESTRUICAO_FIM falhas=N.
## Uso: godot --headless --path . res://tests/teste_destruicao.tscn
var falhas := 0

func _ok(cond: bool, msg: String) -> void:
	print(("OK    " if cond else "FALHA ") + msg)
	if not cond:
		falhas += 1

func _ready() -> void:
	BuildingGridManager.limpar()
	var chao := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(200, 1, 200)
	cs.shape = b
	chao.add_child(cs)
	chao.position.y = -0.5
	add_child(chao)
	var pecas := Estruturas.torre_teste(self, Vector3.ZERO)
	await get_tree().process_frame
	_ok(BuildingGridManager.total_pecas() == 18, "torre de teste registrou 18 peças (%d)" % BuildingGridManager.total_pecas())
	var base_a := BuildingGridManager.get_piece(Vector3i(0, 0, 0))
	# dano normal e ponto fraco
	var d1 := base_a.take_damage(10.0, false)
	var d2 := base_a.take_damage(10.0, true)
	_ok(is_equal_approx(d1, 10.0) and is_equal_approx(d2, 20.0), "ponto fraco dobra o dano (%.0f / %.0f)" % [d1, d2])
	# base da coluna A: a ponte segura tudo pela coluna B
	base_a.take_damage(99999.0)
	await get_tree().create_timer(0.6).timeout
	_ok(BuildingGridManager.total_pecas() == 17, "sem a base A nada cai (ponte segura) (%d)" % BuildingGridManager.total_pecas())
	# base da coluna B: 10 peças soltas caem em cadeia
	var t0 := Time.get_ticks_usec()
	BuildingGridManager.get_piece(Vector3i(3, 0, 0)).destroy()
	var us := Time.get_ticks_usec() - t0
	_ok(BuildingGridManager.total_em_cadeia == 10, "sem as duas bases: 10 peças condenadas (%d)" % BuildingGridManager.total_em_cadeia)
	await get_tree().create_timer(0.2).timeout
	var no_meio := BuildingGridManager.total_pecas()
	_ok(no_meio > 6 and no_meio < 16, "queda em sequência, não tudo de uma vez (restam %d após 0,2 s)" % no_meio)
	await get_tree().create_timer(0.8).timeout
	_ok(BuildingGridManager.total_pecas() == 6, "só a parede ficou de pé (%d)" % BuildingGridManager.total_pecas())
	# parede: tirar um bloco de baixo não derruba o de cima (apoio na diagonal)
	BuildingGridManager.get_piece(Vector3i(-3, 0, 3)).destroy()
	await get_tree().create_timer(0.3).timeout
	_ok(BuildingGridManager.get_piece(Vector3i(-3, 1, 3)) != null, "parede de cima se apoia na vizinha")
	# torre de vigia: pilares de baixo + rampas
	BuildingGridManager.limpar()
	for c in get_children():
		if c is DestructiblePiece:
			c.queue_free()
	await get_tree().process_frame
	BuildingGridManager.total_em_cadeia = 0
	var torre := Estruturas.torre_vigia(self, Vector3(40, 0, 0), 1)
	await get_tree().process_frame
	_ok(torre.size() == 19 and BuildingGridManager.total_pecas() == 19, "torre de vigia com 19 peças (%d)" % BuildingGridManager.total_pecas())
	var base := DestructiblePiece.coords_de(Vector3(40, 0, 0))
	var terreas: Array[DestructiblePiece] = []
	for p in torre:
		if p.is_grounded:
			terreas.append(p)
	for i in terreas.size() - 1:
		terreas[i].destroy()
	await get_tree().create_timer(0.3).timeout
	_ok(BuildingGridManager.total_em_cadeia == 0, "com 1 apoio de pé a torre não cai")
	terreas[-1].destroy()
	await get_tree().create_timer(1.2).timeout
	_ok(BuildingGridManager.total_pecas() == 0, "último apoio: a torre inteira desmorona (%d restam)" % BuildingGridManager.total_pecas())
	# desempenho: laje de 30×30 (900 peças) presa num pilar
	BuildingGridManager.total_em_cadeia = 0
	var pilar := Estruturas.peca(self, Vector3(0, 0, 100), DestructiblePiece.coords_de(Vector3(0, 0, 100)), Vector3i.ZERO, 0, DestructiblePiece.Forma.PILAR, DestructiblePiece.MaterialType.METAL, true)
	var b2 := DestructiblePiece.coords_de(Vector3(0, 0, 100))
	for x in 30:
		for z in 30:
			Estruturas.peca(self, Vector3(0, 0, 100), b2, Vector3i(x, 1, z), 0, DestructiblePiece.Forma.PISO, DestructiblePiece.MaterialType.MADEIRA, false)
	await get_tree().process_frame
	t0 = Time.get_ticks_usec()
	pilar.destroy()
	us = Time.get_ticks_usec() - t0
	_ok(BuildingGridManager.total_em_cadeia == 900, "laje 30×30 solta: 900 condenadas (%d)" % BuildingGridManager.total_em_cadeia)
	_ok(us < 50000, "verificação de 900 peças em %.1f ms (< 50 ms)" % (us / 1000.0))
	# 2,6 s para a laje; até +1,5 s se os bots da partida também estão derrubando
	# peças (a fila de queda é uma só para o mapa)
	await get_tree().create_timer(2.6).timeout
	var extra := 0.0
	while BuildingGridManager.total_pecas() - get_tree().get_nodes_in_group("construida").size() > 0 and extra < 1.5:
		await get_tree().create_timer(0.1).timeout
		extra += 0.1
	var restam := BuildingGridManager.total_pecas() - get_tree().get_nodes_in_group("construida").size()
	_ok(restam == 0, "laje inteira caiu em ~2 s, em lotes (%d restam, +%.1f s)" % [restam, extra])
	print("DESTRUICAO_FIM falhas=%d" % falhas)
	get_tree().quit()
