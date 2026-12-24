extends SceneTree
## Transforma os GLB do Blender (tools/armas/fonte) nas malhas do jogo, com LOD embutido:
## a própria Godot escolhe o nível pela distância, tamanho na tela e campo de visão, sem script.
## Uso: godot --headless --path . -s res://tools/armas/importar.gd [-- arma ...]
const FONTE := "res://tools/armas/fonte/"
const DEST := "res://assets/armas_v2/"

func _initialize() -> void:
	var nomes := OS.get_cmdline_user_args()
	if nomes.is_empty():
		nomes = PackedStringArray(["faisca_ar", "vespa_smg", "trovao", "agulha", "rojao"])
	for n in nomes:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(FONTE + n + ".glb"), st) != OK:
			print("ERRO ", n)
			continue
		var im: ImporterMesh = st.meshes[0].mesh
		var novo := ImporterMesh.new()
		for s in im.get_surface_count():
			var a := im.get_surface_arrays(s)
			var ss := SurfaceTool.new()
			ss.create_from_arrays(a)
			if s == 0:
				ss.generate_tangents()
				a = ss.commit_to_arrays()
			else:
				a[Mesh.ARRAY_TEX_UV] = null   # brilho: cor lisa, não usa textura
				a[Mesh.ARRAY_TANGENT] = null
			novo.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, ["corpo", "brilho"][mini(s, 1)])
		novo.generate_lods(60.0, 25.0, [])
		var linha := n + ":"
		for s in novo.get_surface_count():
			linha += " [%s %d" % [novo.get_surface_name(s), (novo.get_surface_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3]
			for l in novo.get_surface_lod_count(s):
				linha += " > %d(%.4f)" % [novo.get_surface_lod_indices(s, l).size() / 3, novo.get_surface_lod_size(s, l)]
			linha += "]"
		print(linha)
		var m := novo.get_mesh()
		print("   salvar: ", ResourceSaver.save(m, DEST + n + ".res", ResourceSaver.FLAG_COMPRESS), " caixa ", m.get_aabb())
	print("IMPORTAR_FIM")
	quit()
