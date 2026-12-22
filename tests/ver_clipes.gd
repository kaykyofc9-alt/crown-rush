extends Node3D
## Mostra clipes Mixamo convertidos PUROS no esqueleto (sem a lógica do rig), vistos de lado.
## Uso: godot --path . res://tests/ver_clipes.tscn -- <saida.png> <ghost|feminina> clipe:t clipe:t ...

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	var quem: String = a[1]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 60, 0)
	add_child(sol)
	var itens := a.slice(2)
	var rigs := []
	for i in itens.size():
		var par: PackedStringArray = (itens[i] as String).split(":")
		var r := GhostRig.new()
		r.personagem = quem
		add_child(r)
		r.montar(false, Color(0.42, 0.18, 0.62), true)
		r.position = Vector3(i * 1.3, 0, 0)
		r.rotation.y = -PI * 0.5          # de lado para a câmera (anda para +X da tela)
		var c := load("res://assets/ghost/mixamo/%s.res" % par[0]) as ClipeMixamo
		var qs := []
		qs.resize(22)
		var hq := c.amostrar(float(par[1]) * c.duracao(), qs)
		var sk: Skeleton3D = r.skel
		for b in 22:
			var g := Basis(qs[b] as Quaternion)
			var pai := sk.get_bone_parent(b)
			var loc := g if pai < 0 else Basis(qs[pai] as Quaternion).inverse() * g
			sk.set_bone_pose_rotation(b, loc.get_rotation_quaternion())
		sk.set_bone_pose_position(0, hq)
		var l := Label3D.new()
		l.text = itens[i]
		l.font_size = 26
		l.position = r.position + Vector3(0, 2.1, 0)
		add_child(l)
	var cam := Camera3D.new()
	cam.position = Vector3((itens.size() - 1) * 0.65, 1.0, 3.2 + itens.size() * 0.55)
	cam.fov = 45
	add_child(cam)
	cam.make_current()
	for k in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
