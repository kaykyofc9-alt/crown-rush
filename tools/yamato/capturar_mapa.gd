extends Node
## Etapa 1 do minimapa (só na preparação do mapa, nunca durante o jogo): fotografa o mundo de
## verdade visto de cima, sem luz, em 16 quadros de 750 m, separado em chão, estradas,
## construções e altura das construções. A etapa 2 (desenhar_minimapa.py) pinta o mapa.
## Uso: bash tools/yamato/gerar_minimapa.sh
const L := preload("res://scripts/yamato/yamato_layout.gd")
const MK := preload("res://scripts/yamato/kit/materiais_kit.gd")
const DIR := "res://maps/yamato/"
const TELA := 2048
const LADO := 750.0
const ALTURA := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
varying float y;
void vertex() { y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	float v = clamp((y + 10.0) / 400.0, 0.0, 0.999) * 32.0;
	ALBEDO = vec3(floor(v) / 31.0, floor(fract(v) * 32.0) / 31.0, 0.0);
}"""
var vp: SubViewport
var saida := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--saida="):
			saida = a.trim_prefix("--saida=")
	assert(saida != "")
	vp = SubViewport.new()
	vp.size = Vector2i(TELA, TELA)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = LADO
	cam.near = 1.0
	cam.far = 900.0
	cam.rotation_degrees.x = -90.0
	vp.add_child(cam)
	cam.current = true
	_dados()
	var dados: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
	var alt := ShaderMaterial.new()
	alt.shader = Shader.new()
	alt.shader.code = ALTURA
	for j in 4:
		for i in 4:
			var r := Rect2(-1500.0 + i * LADO, -1500.0 + j * LADO, LADO, LADO)
			cam.position = Vector3(r.get_center().x, 600.0, r.get_center().y)
			# chão e estradas
			var chao := Node3D.new()
			var ruas := Node3D.new()
			for cz in L.CHUNKS:
				for cx in L.CHUNKS:
					var q := Rect2(-1500.0 + cx * 250.0, -1500.0 + cz * 250.0, 250.0, 250.0)
					var p := DIR + "terreno/c_%02d_%02d.res" % [cx, cz]
					if q.grow(5.0).intersects(r) and ResourceLoader.exists(p):
						var m: Mesh = load(p)
						for s in m.get_surface_count():
							var parte := ArrayMesh.new()
							parte.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(s))
							var mi := MeshInstance3D.new()
							mi.mesh = parte
							var rua: bool = m.surface_get_name(s) == "estrada"
							mi.material_override = _mat("estrada" if rua else "terreno")
							(ruas if rua else chao).add_child(mi)
			await _foto(chao, "t_%d_%d" % [i, j])
			await _foto(ruas, "e_%d_%d" % [i, j])
			# construções: cor e altura
			var casas := Node3D.new()
			for t: Vector2i in dados.tiles:
				var q := Rect2(-1500.0 + t.x * 125.0, -1500.0 + t.y * 125.0, 125.0, 125.0)
				if q.grow(60.0).intersects(r):
					var mi := MeshInstance3D.new()
					mi.mesh = MK.aplicar(load(DIR + "construcoes/n_%02d_%02d.res" % [t.x, t.y]))
					casas.add_child(mi)
			for reg in dados.locais:
				if r.grow(40.0).has_point(Vector2(reg.pos.x, reg.pos.z)):
					var c: Node3D = load("res://scenes/buildings/%s.tscn" % reg.tipo).instantiate()
					c.position = reg.pos
					c.rotation.y = reg.giro
					casas.add_child(c)
			for g: GeometryInstance3D in casas.find_children("*", "GeometryInstance3D", true, false):
				g.visibility_range_end = 0.0
			await _foto(casas, "c_%d_%d" % [i, j], alt)
			print("quadro ", i, " ", j)
	print("CAPTURA_FIM")
	get_tree().quit()

var _mats := {}
func _mat(nome: String) -> ShaderMaterial:
	if not _mats.has(nome):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/yamato_%s.gdshader" % nome)
		m.set_shader_parameter("ruido", load(DIR + "ruido.png"))
		if nome == "terreno":
			m.set_shader_parameter("detalhe", 0.0)
			m.set_shader_parameter("tamanho_mapa", L.MAP_SIZE)
			for b in ["bioma_chao", "bioma_rocha"]:
				m.set_shader_parameter(b, load(DIR + b + ".png"))
		_mats[nome] = m
	return _mats[nome]

func _foto(no: Node3D, nome: String, altura: Material = null) -> void:
	vp.add_child(no)
	for passo in (2 if altura else 1):
		if passo == 1:
			for g: GeometryInstance3D in no.find_children("*", "GeometryInstance3D", true, false):
				g.material_override = altura
			nome = "h" + nome.substr(1)
		await get_tree().process_frame
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.save_png(saida + "/" + nome + ".png")
	no.free()

## A altura vai em 32 × 32 níveis lineares (0,4 m), que o renderizador Mobile grava sem erro.

## Dados que não são malha: água, pontes, árvores.
func _dados() -> void:
	var e: Dictionary = FileAccess.open(DIR + "estradas.dat", FileAccess.READ).get_var()
	var pontes := []
	for p in e.pontes:
		pontes.append([p.a.x, p.a.z, p.b.x, p.b.z, p.width])
	var gelo := []
	for g in L.LAGOS_GELO:
		var c := L.px(g[0])
		gelo.append([c.x, c.y, g[1]])
	var lago := L.px(L.LAKE_PX)
	var brejo := L.px(L.BREJO_PX)
	var vulcao := L.px(L.VULCAO_PX)
	var v: Dictionary = FileAccess.open(DIR + "vegetacao.dat", FileAccess.READ).get_var()
	var veg := {}
	for k in v:
		veg[k] = Array(v[k])
	FileAccess.open(saida + "/dados.json", FileAccess.WRITE).store_string(JSON.stringify({
		"pontes": pontes, "gelo": gelo, "lago": [lago.x, lago.y, L.LAKE_RX, L.LAKE_RZ, L.LAKE_LEVEL],
		"brejo": [brejo.x, brejo.y, L.BREJO_RAIO, L.BREJO_NIVEL], "vulcao": [vulcao.x, vulcao.y, L.VULCAO.w * 0.8],
		"n": L.GRID + 1, "celula": L.CELL, "lado": L.MAP_SIZE, "veg": veg}))
