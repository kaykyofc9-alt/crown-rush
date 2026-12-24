extends Node3D
## Auditoria de colisão no Yamatō: compara a malha VISUAL com a colisão de verdade.
##  - PISO: onde o chão visual fica acima do chão físico (o pé "afunda").
##  - PAREDE: onde a cápsula do personagem cabe na física mas encosta em parede visual
##    (corpo atravessado dentro de casa).
## Uso: godot --headless --path . res://tests/auditoria_colisao.tscn -- [raio=30] [passo=1.0] [filtro]
const VIS_PISO := 1 << 18
const VIS_PAREDE := 1 << 19
const R_CAPSULA := 0.35
var mapa: YamatoMap
var raio := 30.0
var passo := 1.0
var _corpos: Array[StaticBody3D] = []
var total_afunda := 0
var total_parede := 0
var por_fonte := {}
var fotos := ""
var _fotos_p: Array = []

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var filtro := ""
	if args.size() > 0: raio = float(args[0])
	if args.size() > 1: passo = float(args[1])
	if args.size() > 2: filtro = args[2]
	if args.size() > 3: fotos = args[3]
	mapa = YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 1)
	var locais: Array = []
	for v in mapa.village_info:
		if filtro == "" or String(v.name).to_lower().contains(filtro) or String(v.id).contains(filtro):
			locais.append(v)
	if filtro == "bairro":
		# Bairro Hanami: grade de centros cobrindo o platô inteiro e a Rua do Castelo
		locais.clear()
		for x in [-110.0, -30.0, 50.0, 130.0, 220.0]:
			for z in [-135.0, -60.0]:
				locais.append({"name": "bairro %d,%d" % [x, z], "pos": Vector3(x, 30.0, z)})
		locais.append({"name": "rua do castelo", "pos": Vector3(178.0, 30.0, -205.0)})
	# trechos de estrada em ladeira (onde o asfalto sobe acima do relevo)
	if filtro == "" or filtro == "estrada":
		locais.append_array(_estradas_ladeira(12))
	print("AUDIT locais=%d raio=%.0f passo=%.1f" % [locais.size(), raio, passo])
	for v in locais:
		var c: Vector3 = v.pos
		mapa.preload_around(c)
		mapa._content.update_streaming(c, false)
		for k in 12:
			mapa.update_streaming(c)
			mapa._content.update_streaming(c, false)
			await get_tree().process_frame
		mapa.preload_around(c)
		await get_tree().physics_frame
		await _auditar(String(v.name), c)
	print("AUDIT_FIM afunda=%d parede=%d" % [total_afunda, total_parede])
	var ks := por_fonte.keys()
	ks.sort_custom(func(a, b): return por_fonte[a] > por_fonte[b])
	for k in ks.slice(0, 40):
		print("AUDIT_FONTE %s %d" % [k, por_fonte[k]])
	get_tree().quit()

func _estradas_ladeira(qtd: int) -> Array:
	var extra: Dictionary = FileAccess.open("res://maps/yamato/estradas.dat", FileAccess.READ).get_var()
	var cand: Array = []
	for r in extra.estradas:
		var pts: PackedVector3Array = r.pts
		for i in range(2, pts.size() - 2, 6):
			var a := pts[i]
			var h0 := mapa.height_at(a.x - 4, a.z)
			var h1 := mapa.height_at(a.x + 4, a.z)
			var h2 := mapa.height_at(a.x, a.z - 4)
			var h3 := mapa.height_at(a.x, a.z + 4)
			var incl := maxf(absf(h1 - h0), absf(h3 - h2)) / 8.0
			cand.append([incl, Vector3(a.x, mapa.height_at(a.x, a.z), a.z)])
	cand.sort_custom(func(x, y): return x[0] > y[0])
	var out: Array = []
	for c in cand:
		var ok := true
		for o in out:
			if (o.pos as Vector3).distance_to(c[1]) < 150.0:
				ok = false
		if ok:
			out.append({"name": "estrada_%.2f" % c[0], "pos": c[1], "id": "estrada"})
		if out.size() >= qtd:
			break
	return out

# ------------------------------------------------------------------ cópia visual
func _montar_visual(c: Vector3) -> void:
	var caixa := AABB(c - Vector3(raio + 2, 400, raio + 2), Vector3(raio * 2 + 4, 800, raio * 2 + 4))
	for mi in _malhas(mapa):
		var nome := String(mi.get_path()).replace("/root/", "")
		var agua := nome.contains("/Lago") or nome.contains("/Rio") or nome.contains("Brejo") or nome.contains("Oceano") or nome.contains("Nuv")
		if agua or not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var gaabb := mi.global_transform * mi.get_aabb()
		if not gaabb.intersects(caixa):
			continue
		var faces := mi.mesh.get_faces()
		var xf := mi.global_transform
		var piso := PackedVector3Array()
		var parede := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			var a := xf * faces[i]
			var b := xf * faces[i + 1]
			var d := xf * faces[i + 2]
			var mn := a.min(b).min(d)
			var mx := a.max(b).max(d)
			if mx.x < caixa.position.x or mn.x > caixa.end.x or mx.z < caixa.position.z or mn.z > caixa.end.z:
				continue
			var n := (b - a).cross(d - a)
			if n.length_squared() < 1e-10:
				continue
			n = n.normalized()
			if absf(n.y) > 0.6:
				piso.append_array([a, b, d])
			if absf(n.y) < 0.6:
				parede.append_array([a, b, d])
		var fonte := _fonte(nome)
		if mi.mesh.resource_path != "":
			fonte = mi.mesh.resource_path.get_file()
		elif mi.get_parent() and mi.get_parent().get_script():
			fonte = String(mi.get_parent().get("tipo")) + "/" + mi.name
		for par in [[piso, VIS_PISO], [parede, VIS_PAREDE]]:
			if (par[0] as PackedVector3Array).is_empty():
				continue
			var shp := ConcavePolygonShape3D.new()
			shp.backface_collision = true
			shp.set_faces(par[0])
			var corpo := StaticBody3D.new()
			corpo.collision_layer = par[1]
			corpo.collision_mask = 0
			corpo.set_meta("fonte", fonte)
			var cs := CollisionShape3D.new()
			cs.shape = shp
			corpo.add_child(cs)
			add_child(corpo)
			_corpos.append(corpo)

func _fonte(nome: String) -> String:
	if nome.contains("/B_") or nome.contains("Perto_"):
		return "terreno/estrada"
	var partes := nome.split("/")
	for p in partes:
		if p.begins_with("@") or p.contains("MeshInstance"):
			continue
	if partes.size() > 3:
		return "/".join(partes.slice(1, mini(partes.size(), 4)))
	return nome

func _malhas(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for f in n.get_children():
		if f is MeshInstance3D:
			out.append(f)
		if f is Node3D and not (f as Node3D).visible:
			continue
		out.append_array(_malhas(f))
	return out

func _limpar() -> void:
	for c in _corpos:
		c.queue_free()
	_corpos.clear()

# ------------------------------------------------------------------ auditoria
func _auditar(nome: String, c: Vector3) -> void:
	_montar_visual(c)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var espaco := get_world_3d().direct_space_state
	var afunda := 0
	var pior := 0.0
	var pior_p := Vector3.ZERO
	var pior_fonte := ""
	var parede := 0
	var parede_p: Array = []
	var pontos := 0
	var cap := CapsuleShape3D.new()
	cap.radius = R_CAPSULA * 0.8
	cap.height = 1.3
	var qs := PhysicsShapeQueryParameters3D.new()
	qs.shape = cap
	var n := int(raio / passo)
	for iz in range(-n, n + 1):
		for ix in range(-n, n + 1):
			var x := c.x + ix * passo
			var z := c.z + iz * passo
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, c.y + 150, z), Vector3(x, c.y - 150, z), 1)
			var h := espaco.intersect_ray(q)
			if h.is_empty() or h.normal.y < 0.6:
				continue
			var yc: float = h.position.y
			# chão visual logo acima do físico?
			var qv := PhysicsRayQueryParameters3D.create(Vector3(x, yc + 0.9, z), Vector3(x, yc - 0.6, z), VIS_PISO)
			qv.hit_back_faces = false
			var hv := espaco.intersect_ray(qv)
			pontos += 1
			if not hv.is_empty() and hv.normal.y > 0.6:
				var dif: float = hv.position.y - yc
				if dif > 0.06:
					afunda += 1
					if fotos != "" and afunda % 25 == 1 and _fotos_p.size() < 6:
						_fotos_p.append(["afunda_%.2f" % dif, Vector3(x, yc, z)])
					var f: String = hv.collider.get_meta("fonte", "?")
					por_fonte["piso " + f] = por_fonte.get("piso " + f, 0) + 1
					if dif > pior:
						pior = dif
						pior_p = Vector3(x, yc, z)
						pior_fonte = f
			# cápsula em pé cabe na física? então não pode encostar em parede visual
			qs.transform = Transform3D(Basis(), Vector3(x, yc + 0.32 + 0.65 + 0.08, z))
			qs.collision_mask = 1
			if not espaco.intersect_shape(qs, 1).is_empty():
				continue
			qs.collision_mask = VIS_PAREDE
			var r := espaco.intersect_shape(qs, 1)
			if not r.is_empty():
				parede += 1
				if fotos != "" and parede % 20 == 1 and _fotos_p.size() < 12:
					_fotos_p.append(["parede", Vector3(x, yc, z)])
				var f2: String = r[0].collider.get_meta("fonte", "?")
				por_fonte["parede " + f2] = por_fonte.get("parede " + f2, 0) + 1
				if parede_p.size() < 6:
					parede_p.append("(%.1f,%.1f,%.1f)%s" % [x, yc, z, f2])
	total_afunda += afunda
	total_parede += parede
	print("AUDIT %s pontos=%d afunda=%d pior=%.2f em (%.1f,%.1f,%.1f) %s | parede=%d %s" % [nome, pontos, afunda, pior,
		pior_p.x, pior_p.y, pior_p.z, pior_fonte, parede, " ".join(parede_p)])
	_limpar()
	await get_tree().physics_frame
	if fotos != "":
		await _tirar_fotos(nome)

func _tirar_fotos(nome: String) -> void:
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	cam.fov = 60
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 1)
	var marca := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = R_CAPSULA
	cm.height = 1.74
	marca.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.1, 0.1, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marca.material_override = mat
	add_child(marca)
	var i := 0
	for f in _fotos_p:
		var p: Vector3 = f[1]
		marca.global_position = p + Vector3(0, 0.87, 0)
		cam.global_position = p + Vector3(3.2, 2.4, 3.2)
		cam.look_at(p + Vector3(0, 0.6, 0))
		for k in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%d_%s.png" % [fotos, nome.validate_filename(), i, f[0]])
		print("AUDIT_FOTO %s %d %s (%.1f,%.1f,%.1f)" % [nome, i, f[0], p.x, p.y, p.z])
		i += 1
	_fotos_p.clear()
	cam.queue_free()
	sol.queue_free()
	marca.queue_free()
