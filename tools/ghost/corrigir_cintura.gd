extends SceneTree
## Refaz os pesos de pele do tronco de um personagem criado por gerar_rig_molde.gd.
## Lá os pesos vêm do rig de origem, que tem a coluna em outra altura: a pele dobrava ~10 cm
## acima da junta e a coxa puxava a barriga, então a cintura entortava ao andar e pular.
## Aqui cada altura do tronco recebe a mesma divisão quadril/coluna do molde (Ghost ou Aya) e a
## coxa termina na virilha. Braços, ombros, pescoço, cabelo e joelhos ficam como estavam, e a
## forma em repouso não muda. Rodar de novo dá o mesmo resultado.
## Uso: godot --headless --path . --script res://tools/ghost/corrigir_cintura.gd -- <molde.scn> <prefixo>
const COLUNA := ["Hips", "Spine", "Spine1", "Spine2"]
const PASSO := 0.02

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var perfil := _perfil(args[0])
	for tipo: String in ["_jogador.scn", "_bot.scn"]:
		_corrigir(args[1] + tipo, perfil)
	quit()

## Divisão média quadril/coluna por altura (faixas de 2 cm, suavizadas), sem a coxa.
func _perfil(caminho: String) -> Array:
	var n: Node3D = (load(caminho) as PackedScene).instantiate()
	var sk: Skeleton3D = n.get_node("Esqueleto")
	var a := (sk.get_node("Corpo") as MeshInstance3D).mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var faixas := []
	for f in 80:
		faixas.append(Vector4.ZERO)
	for i in vs.size():
		if absf(vs[i].x) > 0.17:
			continue
		var f := clampi(int(vs[i].y / PASSO), 0, 79)
		for k in 4:
			var c := COLUNA.find(sk.get_bone_name(a[Mesh.ARRAY_BONES][i * 4 + k]))
			if c >= 0:
				faixas[f][c] += a[Mesh.ARRAY_WEIGHTS][i * 4 + k]
	var quadril := sk.get_bone_global_rest(sk.find_bone("LeftUpLeg")).origin.y
	for f in 80:
		var s: float = faixas[f].x + faixas[f].y + faixas[f].z + faixas[f].w
		if (f + 0.5) * PASSO < quadril + 0.03:
			faixas[f] = Vector4(1, 0, 0, 0)
		elif s < 1.0 or (f + 0.5) * PASSO > sk.get_bone_global_rest(3).origin.y + 0.04:
			faixas[f] = Vector4(0, 0, 0, 1)
		else:
			faixas[f] /= s
	for volta in 2:
		var ant := faixas.duplicate()
		for f in range(1, 79):
			faixas[f] = (ant[f - 1] + ant[f] * 2.0 + ant[f + 1]) * 0.25
	n.free()
	return faixas

func _corrigir(caminho: String, perfil: Array) -> void:
	var raiz: Node3D = (load(caminho) as PackedScene).instantiate()
	var sk: Skeleton3D = raiz.get_node("Esqueleto")
	var corpo: MeshInstance3D = sk.get_node("Corpo")
	var a := corpo.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var up_e := sk.find_bone("LeftUpLeg")
	var up_d := sk.find_bone("RightUpLeg")
	var col := []
	for nm: String in COLUNA:
		col.append(sk.find_bone(nm))
	var yq := sk.get_bone_global_rest(up_e).origin.y
	var mudou := 0
	for i in vs.size():
		var v := vs[i]
		var resto := {}
		var tronco := 0.0
		var esq := 0.0
		var dirt := 0.0
		for k in 4:
			var b := bo[i * 4 + k]
			var w := we[i * 4 + k]
			if w <= 0.0:
				continue
			if b == up_e or b == up_d:
				esq += w if b == up_e else 0.0
				dirt += w if b == up_d else 0.0
				tronco += w
			elif b in col:
				tronco += w
			else:
				resto[b] = float(resto.get(b, 0.0)) + w
		if tronco <= 0.001:
			continue
		mudou += 1
		# coxa: inteira 13 cm abaixo da junta, zero 5 cm acima (um pouco mais alta por fora)
		var alto := v.y - yq - 0.03 * smoothstep(0.08, 0.17, absf(v.x))
		var coxa := 1.0 - smoothstep(-0.13, 0.05, alto)
		var lado := smoothstep(-0.03, 0.03, v.x)
		if esq + dirt > 0.05 and v.y < yq - 0.08:
			lado = esq / (esq + dirt)
		var f := clampf(v.y / PASSO - 0.5, 0.0, 78.0)
		var p: Vector4 = (perfil[int(f)] as Vector4).lerp(perfil[int(f) + 1], f - int(f))
		var novo := resto
		novo[up_e] = tronco * coxa * lado
		novo[up_d] = tronco * coxa * (1.0 - lado)
		for c in 4:
			novo[col[c]] = tronco * (1.0 - coxa) * p[c]
		var lista := novo.keys()
		lista.sort_custom(func(x: int, y: int) -> bool: return novo[x] > novo[y])
		var tot := 0.0
		for k in mini(lista.size(), 4):
			tot += float(novo[lista[k]])
		for k in 4:
			var tem: bool = k < lista.size() and float(novo[lista[k]]) > 0.0
			bo[i * 4 + k] = lista[k] if tem else 0
			we[i * 4 + k] = float(novo[lista[k]]) / tot if tem else 0.0
	a[Mesh.ARRAY_BONES] = bo
	a[Mesh.ARRAY_WEIGHTS] = we
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(75.0, 60.0, [])
	var lods := []
	for l in im.get_surface_lod_count(0):
		lods.append(im.get_surface_lod_indices(0, l).size() / 3)
	corpo.mesh = im.get_mesh()
	var pk := PackedScene.new()
	pk.pack(raiz)
	print("%s: %d de %d vértices, %d tris, LODs %s, erro=%d" % [caminho, mudou, vs.size(), a[Mesh.ARRAY_INDEX].size() / 3, lods, ResourceSaver.save(pk, caminho, ResourceSaver.FLAG_COMPRESS)])
	raiz.free()
