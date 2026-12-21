extends Node3D
## Fotografias no próprio Yamato, com os setores e a vegetação carregados.
const DIR := "res://tests/output/construcoes_mapa/"
const VISTAS := {
	"biblioteca": [[Vector3(34,27,56), Vector3(0,3,0), 40], [Vector3(12,7,26), Vector3(0,4,2), 37]],
	"escola": [[Vector3(-36,32,61), Vector3(0,2,5), 40], [Vector3(-14,11,35), Vector3(0,3.2,5), 43]],
	"castelo": [[Vector3(-32,33,62), Vector3(0,4,2), 41], [Vector3(16,11,36), Vector3(0,7,2), 41]]
}

const URBANAS := "res://tests/output/construcoes_urbanas/"
const INTERIORES := {
	"hospital":[Vector3(-2.82,5.61,-5.49),Vector3(-8.44,4.81,-3.03),62],
	"hotel":[Vector3(-2.34,2.2,5.95),Vector3(-6.3,1.13,-1.46),59],
	"delegacia":[Vector3(-1.35,2.25,4.99),Vector3(-6.36,1.32,-2.12),66],
	"bombeiros":[Vector3(-3.24,2.21,6.55),Vector3(-7.28,1.29,2.45),65],
	"prefeitura":[Vector3(-2.31,2.12,5.7),Vector3(-7.05,1.3,0.0),62],
	"residencial":[Vector3(-2.63,1.82,5.64),Vector3(-6.46,1.13,1.76),65],
	"residencial_grande":[Vector3(-2.78,5.45,-5.78),Vector3(-8.64,4.86,-2.75),61],
	"arranha_ceu":[Vector3(-2.68,9.13,-1.02),Vector3(-7.35,8.29,-4.21),66],
}

func _vistas(c: Node3D) -> Array:
	if c.tipo == "arranha_ceu":
		return [[Vector3(24,59,107),Vector3(0,15,0),28],
			[Vector3(6,15,40),Vector3(0,17.9,0),69],INTERIORES[c.tipo],
			[Vector3(12,41,-9.3),Vector3(1,34.34,0),62]]
	var vistas := [[Vector3(-11,62,91),Vector3(0,4.8,0),18],
		[Vector3(8.2,10.7,32),Vector3(0,5.87,1),39],INTERIORES[c.tipo]]
	if c.tipo=="hotel":
		vistas.append([Vector3(-2.74,5.37,-5.74),Vector3(-8.64,4.86,-2.99),61])
		vistas.append([Vector3(0.6,2.27,-1.28),Vector3(-6.7,1.1,-4.15),60])
	if c.tipo=="hospital":
		vistas.append([Vector3(-1.32,2.05,5.71),Vector3(-6.85,1.15,-0.47),64])
	if c.tipo=="bombeiros":
		vistas[1] = [Vector3(-7.15,9.8,32),Vector3(0,7.65,1),43]
	return vistas

func _ready() -> void:
	var urbanas := "--urbanas" in OS.get_cmdline_user_args()
	var dir := URBANAS if urbanas else DIR
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK:
		get_tree().quit(1)
		return
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var mapa := YamatoMap.new()
	add_child(mapa)
	mapa.build(load("res://config/match_yamato.tres"), 77, 1)
	var cam := Camera3D.new()
	cam.environment = Environment.new()
	add_child(cam)
	cam.current = true
	var sol := DirectionalLight3D.new()
	add_child(sol)
	mapa.configure_environment(cam.environment, sol, 1)
	for c in mapa._content.construcoes.locais:
		var vistas: Array
		if urbanas and INTERIORES.has(c.tipo):
			vistas = _vistas(c)
			var alvo := Vector3(0,15 if c.tipo=="arranha_ceu" else 5,0)
			vistas.append([Vector3(-31,119,217),alvo,14 if c.tipo=="arranha_ceu" else 11])
		elif urbanas and c.tipo in ["biblioteca","escola"]:
			# Repetir o salto de câmera que deixava o Hikari no LOD distante.
			vistas = VISTAS[c.tipo]
		elif not urbanas and VISTAS.has(c.tipo):
			vistas = VISTAS[c.tipo]
		else:
			continue
		for i in vistas.size():
			var vista: Array = vistas[i]
			cam.position = c.to_global(vista[0])
			cam.look_at(c.to_global(vista[1]))
			cam.fov = vista[2]
			cam.reset_physics_interpolation()
			mapa.preload_around(cam.position)
			for quadro in (12 if urbanas else 55):
				mapa.update_streaming(cam.position)
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var panorama := urbanas and INTERIORES.has(c.tipo) and i==vistas.size()-1
			assert(c.is_visible_in_tree() and c.get_node("Construcao/Interior").visible == (i>0 and not panorama))
			if panorama:
				assert(c.get_node("Construcao/Panorama").is_visible_in_tree())
			if urbanas and c.tipo=="biblioteca":
				continue
			if urbanas and c.tipo=="escola":
				assert(mapa._content.construcoes._near.has(Vector2i(14,22)))
			var sufixo: String = "panorama" if panorama else ["longe","perto","interior","quarto","restaurante"][i]
			if i==3 and not panorama and c.tipo!="hotel":
				sufixo = "recepcao" if c.tipo=="hospital" else "telhado"
			var caminho := dir+"%s_%s.png" % [c.tipo,sufixo]
			if get_viewport().get_texture().get_image().save_png(caminho) != OK:
				get_tree().quit(1)
				return
			print("FOTO ", caminho)
	get_tree().quit()
