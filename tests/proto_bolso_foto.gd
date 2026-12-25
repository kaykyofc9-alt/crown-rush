extends Node3D
const P := [[Vector3(0.178, -0.085, 0.032), Vector3(-0.20, -0.95, -0.10)], [Vector3(0.180, -0.075, 0.05), Vector3(-0.22, -0.93, -0.22)], [Vector3(0.170, -0.07, 0.065), Vector3(-0.15, -0.93, -0.32)], [Vector3(0.188, -0.06, 0.045), Vector3(-0.35, -0.90, -0.15)], [Vector3(0.165, -0.085, 0.075), Vector3(-0.10, -0.92, -0.40)]]
var lado := "--lado" in OS.get_cmdline_user_args()
func _ready() -> void:
	var we := WorldEnvironment.new(); we.environment = Environment.new(); we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.45, 0.45, 0.5); we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE; we.environment.ambient_light_energy = 0.7; add_child(we)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-35, 30, 0); add_child(l)
	var c := Camera3D.new(); c.fov = 24; add_child(c); c.position = Vector3(0, 0.98, 3.6)
	var v: Array[CharacterVisual] = []
	for i in 5:
		var b := CharacterVisual.new(); b.lobby = true; add_child(b); b.rebuild(Color.WHITE, Color.WHITE, "benny"); b.set_weapon(null)
		b.position.x = (i - 2) * 0.62; b.rotation.y = 0.0 if not lado else 0.8; v.append(b); ProtoBolso.abrir_dedos(b.rig)
	var vel := 0.0 if "--parado" in OS.get_cmdline_user_args() else 0.95
	for f in 150:
		for i in 5:
			v[i].rig.vel_local = Vector3(0, 0, vel)
			v[i].update_pose(1.0 / 60.0, vel, true, Actor.State.GROUND, Actor.Stance.STAND, 0.0, false, false, true)
			ProtoBolso.aplicar(v[i].rig, 1.0, P[i][0], P[i][1])
		await get_tree().process_frame
		if f in [100, 118]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_cmdline_user_args()[-1] + "_%d.jpg" % f, 0.92)
	get_tree().quit()
