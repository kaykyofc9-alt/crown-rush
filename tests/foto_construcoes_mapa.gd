extends Node3D
## Fotografias no próprio Yamato, com os setores e a vegetação carregados.
const DIR := "res://tests/output/construcoes_mapa/"
const VISTAS := {
	"biblioteca": [[Vector3(34,27,56), Vector3(0,3,0), 40], [Vector3(12,7,26), Vector3(0,4,2), 37]],
	"escola": [[Vector3(-36,32,61), Vector3(0,2,5), 40], [Vector3(-14,11,35), Vector3(0,3.2,5), 43]],
	"castelo": [[Vector3(-32,33,62), Vector3(0,4,2), 41], [Vector3(16,11,36), Vector3(0,7,2), 41]]
}

func _ready() -> void:
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR)) != OK:
		get_tree().quit(1)
		return
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var mapa := YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 1)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 1)
	for c in mapa._content.construcoes.locais:
		for i in 2:
			var vista: Array = VISTAS[c.tipo][i]
			cam.position = c.to_global(vista[0])
			cam.look_at(c.to_global(vista[1]))
			cam.fov = vista[2]
			cam.reset_physics_interpolation()
			mapa.preload_around(cam.position)
			for quadro in 55:
				mapa.update_streaming(cam.position)
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			assert(c.is_visible_in_tree() and c.get_node("Construcao/Interior").visible == (i == 1))
			var caminho := DIR+"%s_%s.png" % [c.tipo, ["longe","perto"][i]]
			if get_viewport().get_texture().get_image().save_png(caminho) != OK:
				get_tree().quit(1)
				return
			print("FOTO ", caminho)
	get_tree().quit()
