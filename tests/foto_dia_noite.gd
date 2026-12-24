extends Node
## Fotos do ciclo de dia e noite no mapa. Uso (com --ciclo=1):
## godot --path . res://tests/foto_dia_noite.tscn -- <pasta> --sem-espera --ciclo=1 [--horas=6.2,12] [--lugares=hanami,kyoto]
const L := preload("res://scripts/yamato/yamato_layout.gd")
func _arg(n: String, pad: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="):
			return a.get_slice("=", 1)
	return pad

func _ready() -> void:
	var m: MatchController = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	var p := m.player
	var b := L.BAIRRO_RECT
	var k := L.poi_position("kyoto")
	var pts := {"hanami": [b.get_center(), 0.3, 0.02], "avenida": [Vector2(b.position.x + 40.0, b.get_center().y), -PI * 0.5, 0.02],
		"kyoto": [k, 0.8, 0.03], "campo": [k + Vector2(-420, 60), 2.0, 0.05], "alto": [b.get_center() + Vector2(-150, 160), 0.6, -0.22], "mata": [k + Vector2(-300, 260), 1.0, 0.0], "ceu": [k + Vector2(-420, 60), 0.9, 0.45]}
	m.hud.visible = false
	m.zone.visible = false
	for lu in _arg("lugares", "hanami,kyoto").split(","):
		var xz: Vector2 = pts[lu][0]
		p.state = Actor.State.GROUND
		p.visible = true
		p.global_position = Vector3(xz.x, m.island.height_at(xz.x, xz.y) + (75.0 if lu == "alto" else 1.0), xz.y)
		p.set_physics_process(lu != "alto")
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		m.rig.follow_actor(p)
		m.rig.yaw = pts[lu][1]
		m.rig.pitch = pts[lu][2]
		await get_tree().create_timer(3.5).timeout
		for h in _arg("horas", "6.2,12,18,22").split(","):
			if m.ciclo:
				m.ciclo.pausar(true)
				m.ciclo.definir_hora(float(h))
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [OS.get_cmdline_user_args()[0], lu, h if m.ciclo else "original"], 0.9)
			if m.ciclo == null:
				break
	print("DIA_FIM")
	get_tree().quit()
