extends Node3D
## Fotos do Bairro Hanami (vistas fixas de rua, praça, cruzamentos e do alto).
## Uso: godot --path . res://tests/foto_bairro.tscn -- <pasta> [indice]
var mapa: YamatoMap
const Y := 30.0
# [nome, posição da câmera, ponto olhado]
const VISTAS := [
	["01_alto_geral", Vector3(60, 120, 60), Vector3(60, 30, -95)],
	["02_avenida_oeste", Vector3(-60, 31.8, -75), Vector3(20, 31, -74)],
	["03_cruzamento_castelo", Vector3(135, 34, -80), Vector3(162, 30, -97)],
	["04_praca", Vector3(-2, 33, -88), Vector3(25, 30.5, -111)],
	["05_rua_da_lua", Vector3(-40, 31.8, -138), Vector3(30, 31, -145)],
	["06_rua_do_castelo", Vector3(178, 31.8, -150), Vector3(183, 38, -250)],
	["07_comercio_leste", Vector3(205, 32, -80), Vector3(240, 31, -105)],
	["08_mirante_lago", Vector3(126, 31.9, -40), Vector3(100, 20, 120)],
	["09_casas_rua_lago", Vector3(-20, 31.8, -45), Vector3(40, 31, -42)],
	["10_alto_castelo", Vector3(190, 75, -40), Vector3(150, 30, -160)],
	["11_semaforo_perto", Vector3(150, 31.7, -86), Vector3(158, 34, -104)],
	["12_rua_sakura", Vector3(-90, 31.8, -120), Vector3(-72, 31, -60)],
]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	var so := int(args[1]) if args.size() > 1 else -1
	mapa = YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 2)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	cam.fov = 62
	cam.far = 1500
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 2)
	for i in VISTAS.size():
		if so >= 0 and i != so:
			continue
		var v: Array = VISTAS[i]
		var p: Vector3 = v[1]
		mapa.preload_around(p)
		for k in 30:
			mapa.update_streaming(p)
			mapa._content.vegetacao.update_streaming(p, false)
			await get_tree().process_frame
			if not mapa._content.construcoes.pending() and k > 10:
				break
		cam.global_position = p
		cam.look_at(v[2])
		for k in 10:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, v[0]])
		print("FOTO ", v[0])
	get_tree().quit()
