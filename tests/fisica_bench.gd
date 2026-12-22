extends Node3D
## Mede o custo da física: 50 cápsulas andando sobre o Yamatō.
var corpos: Array[CharacterBody3D] = []
var map: YamatoMap
var t := 0.0
var soma := 0.0
var n := 0
var modo := ""

func _ready() -> void:
	modo = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	map = YamatoMap.new()
	add_child(map)
	map.build(load("res://config/match_yamato.tres"), 1, 1)
	if modo == "sem_predios":
		map._content.construcoes.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var perto: Array = []
	if modo == "kyoto":
		# 50 cápsulas dentro/ao redor das quadras de Kyoto, com o detalhe e a colisão visual carregados
		var c0: Vector3 = map.village_info.filter(func(v): return v.id == "kyoto")[0].pos
		map.preload_around(c0)
		map._content.update_streaming(c0, false)
		for k in 10:
			map.update_streaming(c0)
			await get_tree().process_frame
		map.preload_around(c0)
		for p0 in map.loot_points:
			if Vector2(p0.x - c0.x, p0.z - c0.z).length() < 120.0:
				perto.append(p0)
	for i in 50:
		var c := CharacterBody3D.new()
		c.collision_layer = 2
		c.collision_mask = 1
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		c.add_child(cs)
		add_child(c)
		var p: Vector3 = map.loot_points[rng.randi() % map.loot_points.size()] if modo != "campo" else map.random_land_point(rng, 1500.0)
		if not perto.is_empty():
			p = perto[rng.randi() % perto.size()]
		c.global_position = p + Vector3.UP * 0.5
		c.velocity = Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 5.0
		corpos.append(c)

func _physics_process(delta: float) -> void:
	if corpos.size() < 50:
		return
	var t0 := Time.get_ticks_usec()
	for c in corpos:
		c.velocity.y -= 30.0 * delta
		c.move_and_slide()
	var us := Time.get_ticks_usec() - t0
	t += delta
	if t > 2.0:
		soma += us
		n += 1
	if t > 12.0:
		print("%s move_and_slide x50: %.2f ms/tick  fis_total=%.1f ms" % [modo, soma / n / 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		get_tree().quit()
