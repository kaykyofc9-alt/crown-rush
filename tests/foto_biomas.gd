extends Node
## Fotos dos biomas numa partida real (câmera livre; o jogador vai junto para o
## streaming carregar a área). Uso: godot --path . res://tests/foto_biomas.tscn -- <pasta> [nome...]
const L := preload("res://scripts/yamato/yamato_layout.gd")
## nome: [ponto da câmera px, ponto olhado px, altura da câmera acima do chão]
const FOTOS := {
	"neve_lago": [Vector2(500, 215), Vector2(522, 190), 9.0],
	"deserto": [Vector2(745, 835), Vector2(712, 885), 14.0],
	"vulcao": [Vector2(930, 610), Vector2(985, 555), 30.0],
	"mistico": [Vector2(955, 360), Vector2(1000, 315), 10.0],
	"floresta": [Vector2(225, 430), Vector2(170, 400), 8.0],
	"brejo": [Vector2(395, 820), Vector2(358, 862), 10.0],
	"flores": [Vector2(340, 640), Vector2(290, 605), 8.0],
	"transicao_deserto": [Vector2(650, 760), Vector2(740, 850), 25.0],
	"arvore_perto": [Vector2(160, 470), Vector2(166, 466), 4.0],
	"arvore_perto2": [Vector2(560, 560), Vector2(566, 556), 4.0],
	"centro_cima": [Vector2(560, 640), Vector2(560, 470), 260.0],
	"centro_chao": [Vector2(470, 470), Vector2(600, 440), 3.0],
	"gelo_cima": [Vector2(505, 215), Vector2(520, 192), 45.0],
	"cratera": [Vector2(972, 548), Vector2(985, 555), 50.0],
	"sakura_colossal": [Vector2(425, 385), Vector2(455, 350), 22.0],
	"rocha_colossal": [Vector2(708, 815), Vector2(690, 840), 6.0],
	"vila_geada": [Vector2(470, 250), Vector2(470, 215), 45.0],
	"vila_oasis": [Vector2(760, 815), Vector2(760, 850), 45.0],
	"vila_palafitas": [Vector2(300, 785), Vector2(300, 820), 40.0],
	"vila_lumen": [Vector2(965, 380), Vector2(965, 345), 45.0],
	"vila_bosque": [Vector2(205, 430), Vector2(170, 430), 40.0],
	"vila_girassol": [Vector2(470, 535), Vector2(470, 500), 40.0],
}
var m: MatchController

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta: String = args[0]
	var nomes := args.slice(1) if args.size() > 1 else PackedStringArray(FOTOS.keys())
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.espera_restante = 999.0
	var cam := Camera3D.new()
	cam.far = 3000.0
	add_child(cam)
	for nome in nomes:
		var f: Array = FOTOS[nome]
		var a := L.px(f[0])
		var b := L.px(f[1])
		var ya := m.island.height_at(a.x, a.y)
		var yb := m.island.height_at(b.x, b.y)
		var p := m.player
		p.state = Actor.State.GROUND
		p.global_position = Vector3(a.x, ya + 1.0, a.y)
		p.velocity = Vector3.ZERO
		cam.global_position = Vector3(a.x, ya + float(f[2]), a.y)
		cam.look_at(Vector3(b.x, yb + 2.0, b.y))
		cam.make_current()
		for k in 25:
			m.island.update_streaming(cam.global_position)
			await get_tree().create_timer(0.12).timeout
		if m.hud:
			m.hud.visible = false
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [pasta, nome])
		print("FOTO %s fps=%d draw=%d" % [nome, Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()
