extends SceneTree
## A malha da personagem feminina veio ~9 cm à frente do esqueleto (eixo Z): o quadril ficava na
## superfície das costas e o joelho atrás da perna, então ao dobrar a perna o joelho amassava e
## "invertia". Empurra os vértices para trás até os ossos ficarem no meio do volume. Pesos,
## UV e materiais continuam iguais. Rodar uma vez (headless):
##   godot --headless --path . --script res://tools/feminina/realinhar_malha.gd -- 0.09
## A medida foi feita por cortes da malha na altura de cada osso (joelho +9,2 cm, mão +9,6 cm,
## antebraço +9,3 cm, peito +9,7 cm; no Ghost a diferença é ~1 cm).

const CENAS := ["res://assets/feminina/feminina_jogador.scn", "res://assets/feminina/feminina_bot.scn"]

func _init() -> void:
	var dz := float(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 0.09
	for caminho: String in CENAS:
		var ps := load(caminho) as PackedScene
		var cena: Node = ps.instantiate()
		var mi: MeshInstance3D = cena.get_node("Esqueleto/Corpo")
		var velho := mi.mesh as ArrayMesh
		var novo := ArrayMesh.new()
		for s in velho.get_surface_count():
			var arr := velho.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				v[i].z -= dz
			arr[Mesh.ARRAY_VERTEX] = v
			var fmt := velho.surface_get_format(s)
			novo.add_surface_from_arrays(velho.surface_get_primitive_type(s), arr, velho.surface_get_blend_shape_arrays(s), {}, fmt)
			novo.surface_set_material(s, velho.surface_get_material(s))
			novo.surface_set_name(s, velho.surface_get_name(s))
		novo.resource_name = velho.resource_name
		mi.mesh = novo
		var saida := PackedScene.new()
		saida.pack(cena)
		var err := ResourceSaver.save(saida, caminho)
		print("REALINHADO ", caminho, " dz=", dz, " err=", err, " verts=", novo.surface_get_array_len(0))
		cena.free()
	quit()
