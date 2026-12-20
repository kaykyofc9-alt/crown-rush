extends Node
## Capturas do Yamatō: vista aérea e chão nos pontos de interesse.
## godot --path . --resolution 1280x720 res://tests/yamato_view.tscn -- <pasta> [qualidade] [ids...]
const L := preload("res://scripts/yamato/yamato_layout.gd")
var map: YamatoMap
var cam: Camera3D

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var q := int(args[1]) if args.size() > 1 else 2
	var env := Environment.new()
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	map = YamatoMap.new()
	add_child(map)
	var t := Time.get_ticks_msec()
	map.build(MatchConfig.new(), 1, q)
	print("build: %d ms" % (Time.get_ticks_msec() - t))
	map.configure_environment(env, sun, q)
	cam = Camera3D.new()
	cam.far = 6000.0
	cam.fov = 60.0
	add_child(cam)
	var shots := []
	shots.append(["aerea", Vector3(0, 1500, 2300), Vector3(0, 0, -100)])
	shots.append(["aerea_baixa", Vector3(-300, 420, 1200), Vector3(150, 30, 0)])
	var ids: Array = args.slice(2) if args.size() > 2 else L.POIS.keys()
	for id in ids:
		var c := L.px(L.POIS[id].px) if L.POIS.has(id) else (L.px(Vector2(800, 492)) if id == "rio" else L.px(Vector2(704, 489)))
		var gy := map.height_at(c.x, c.y)
		var from := Vector3(c.x + 95, gy, c.y + 120)
		from.y = maxf(map.height_at(from.x, from.z), gy) + 26.0
		shots.append([id, from, Vector3(c.x, gy + 6.0, c.y)])
		if id == "sakura":
			shots.append(["alto", Vector3(c.x, gy + 140.0, c.y + 60), Vector3(c.x, gy, c.y - 90)])
		if id == "rio":
			shots.append(["rio_perto", Vector3(c.x + 45, gy + 45.0, c.y + 10), Vector3(c.x, gy, c.y)])
		var g := Vector3(c.x + 150, 0, c.y + 190)
		g.y = map.height_at(g.x, g.z) + 1.7
		shots.append([id + "_chao", g, Vector3(c.x + 60, map.height_at(c.x + 60, c.y + 80) + 3.0, c.y + 80)])
	for s in shots:
		cam.global_position = s[1]
		cam.look_at(s[2], Vector3.UP)
		map.update_streaming(cam.global_position)
		if cam.global_position.y - map.height_at(cam.global_position.x, cam.global_position.z) < 240.0:
			map.preload_around(cam.global_position)
		map._content.vegetacao._timer = 0.0
		map._content.construcoes._timer = 0.0
		map.preload_around(cam.global_position) if cam.global_position.y - map.height_at(cam.global_position.x, cam.global_position.z) < 240.0 else null
		for f in 4:
			map.update_streaming(cam.global_position)
			map._content.vegetacao._timer = 0.0
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, s[0]])
		print("%s draw=%d prim=%d" % [s[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
