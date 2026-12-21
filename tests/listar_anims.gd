extends SceneTree
func _init() -> void:
	for p in OS.get_cmdline_user_args():
		var r = load(p)
		print(p, " -> ", r.get_class() if r else "null")
		if r is AnimationLibrary:
			var ns: Array = r.get_animation_list()
			print("  ", ns.size(), " anims: ", ns)
			var a: Animation = r.get_animation(ns[0])
			print("  trilhas ", a.get_track_count(), " ex: ", a.track_get_path(0), " ", a.track_get_path(1), " tipo ", a.track_get_type(0), " dur ", a.length)
	quit()
