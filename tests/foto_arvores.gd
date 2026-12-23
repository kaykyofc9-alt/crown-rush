extends Node3D
## Fotos de perto de cada espécie de árvore/pedra no próprio Yamatō (sol, sombra, vento).
## Uso: godot --path . res://tests/foto_arvores.tscn -- <pasta> [especie]
var mapa: YamatoMap

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	var so := args[1] if args.size() > 1 else ""
	mapa = YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 2)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	cam.fov = 55
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 2)
	var veg: YamatoVegetacao = mapa._content.vegetacao
	var feitas := {}
	for c in veg._cel:
		for item in veg._cel[c]:
			var e: String = item[0]
			if feitas.has(e) or (so != "" and e != so) or e in ["flores", "arbusto", "arbusto_seco"]:
				continue
			var xf: Transform3D = item[3]
			var p := xf.origin
			feitas[e] = true
			var esc := xf.basis.get_scale().x
			var alto := 3.2 * esc if not e.begins_with("rocha") else 1.5 * esc
			var dist := 12.0 * esc
			if e.ends_with("colossal"):
				dist = 30.0
				alto = 10.0
			mapa.preload_around(p)
			for k in 10:
				mapa.update_streaming(p)
				veg.update_streaming(p, false)
				await get_tree().process_frame
			for v in 3:
				var ang := 0.6 + v * 2.2
				var dd := dist if v < 2 else 3.5 * esc
				var hh := alto if v < 2 else 1.2 * esc
				cam.global_position = p + Vector3(cos(ang) * dd, hh, sin(ang) * dd)
				cam.look_at(p + Vector3(0, (alto * 1.1 if v < 2 else 1.0 * esc), 0))
				for k in 8:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [pasta, e, v])
			print("FOTO ", e)
	get_tree().quit()
