extends SceneTree
## Lista todos os valores de todos os .tres (config e resources), para comparar APK x projeto.
func _init() -> void:
	for d in ["res://config/", "res://resources/"]:
		varrer(d)
	quit()
func varrer(d: String) -> void:
	for s in DirAccess.get_directories_at(d):
		varrer(d + s + "/")
	for f0 in DirAccess.get_files_at(d):
		var f := f0.trim_suffix(".remap")
		if not f.ends_with(".tres"):
			continue
		var r: Resource = load(d + f)
		for p in r.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE:
				var v = r.get(p.name)
				print("CFG ", d, f, " ", p.name, " = ", var_to_str(v).sha256_text().left(8) if v is Object else str(v).replace("\n", ""))
