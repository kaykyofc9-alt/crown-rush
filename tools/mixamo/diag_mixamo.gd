extends SceneTree
## Diagnóstico: estrutura de um FBX do Mixamo e repouso do esqueleto do Ghost.
func _init() -> void:
	var caminho: String = OS.get_cmdline_user_args()[0]
	var doc := FBXDocument.new()
	var st := FBXState.new()
	var err := doc.append_from_file(caminho, st)
	print("ERR ", err)
	var cena := doc.generate_scene(st)
	_arvore(cena, "")
	var sk := cena.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	print("OSSOS ", sk.get_bone_count())
	for i in mini(sk.get_bone_count(), 70):
		print(i, " ", sk.get_bone_name(i), " pai=", sk.get_bone_parent(i), " rest=", sk.get_bone_rest(i).origin, " rot=", sk.get_bone_rest(i).basis.get_euler())
	var ap := cena.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for n in ap.get_animation_list():
		var a := ap.get_animation(n)
		print("ANIM ", n, " dur=", a.length, " tracks=", a.get_track_count())
		for t in mini(a.get_track_count(), 4):
			print("  ", a.track_get_path(t), " tipo=", a.track_get_type(t))
	var g := (load("res://assets/ghost/ghost_jogador.scn") as PackedScene).instantiate()
	var gs := g.get_node("Esqueleto") as Skeleton3D
	print("GHOST xf=", (gs as Node3D).transform)
	for i in gs.get_bone_count():
		print("G ", i, " ", gs.get_bone_name(i), " off=", gs.get_bone_rest(i).origin, " rot=", gs.get_bone_rest(i).basis.get_euler())
	quit()

func _arvore(n: Node, p: String) -> void:
	var x := ""
	if n is Node3D:
		x = str((n as Node3D).transform)
	print(p, n.name, " [", n.get_class(), "] ", x)
	if p.length() < 8:
		for c in n.get_children():
			_arvore(c, p + "  ")
