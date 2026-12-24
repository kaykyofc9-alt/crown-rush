extends "res://tests/teste_vidro.gd"
## Sequência de fotos de uma vidraça quebrando + custo. Uso: godot --path . res://tests/foto_vidro.tscn -- pasta
func _ready() -> void:
	_pasta = OS.get_cmdline_user_args()[0]
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _esperar(1.0)
	m.espera_restante = 99999.0
	p = m.player
	p.state = Actor.State.GROUND
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	m.controller.process_mode = Node.PROCESS_MODE_DISABLED
	m.hud.visible = false
	m.touch.visible = false
	var a := _achar(m.island._content.construcoes.vidracas, false)
	var v: Vidracas = a[0]
	var i: int = a[1]
	var n: Vector3 = a[2]
	await _carregar(a[3])
	p.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var c: Vector3 = v.centro(i)
	var cam := Camera3D.new()
	cam.fov = 55.0
	add_child(cam)
	cam.global_position = c - n * 3.0 + n.cross(Vector3.UP) * 1.5 + Vector3.UP * 0.3
	if not p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, c - n * 0.3, Actor.LAYER_WORLD)).is_empty():
		cam.global_position = c + n * 3.2 + n.cross(Vector3.UP) * 1.3 + Vector3.UP * 0.3
	cam.look_at(c - Vector3.UP * 0.5)
	cam.make_current()
	await _esperar(1.0)
	await _foto("vidro_0")
	Vidracas.tentar({"collider": v, "shape": i, "position": c + v._xf[i].basis.x * _tam(v, i).x * 0.12 + Vector3.UP * 0.1}, -n)
	var fx: Node3D = m.effects.vidro
	print("VIDRO painel ", v._tam[i], " cacos=", fx.CACOS)
	fx.set_process(false)
	var k := 1
	for t: float in [0.03, 0.12, 0.3, 0.55, 1.6]:
		for q in fx._nos:
			(q.material_override as ShaderMaterial).set_shader_parameter("t", t)
		await get_tree().process_frame
		await _foto("vidro_%d" % k)
		k += 1
	print("FOTO_VIDRO_FIM")
	get_tree().quit()
