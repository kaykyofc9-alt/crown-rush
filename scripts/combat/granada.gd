class_name Granada
extends Node3D
## Granada explosiva. Sem RigidBody: anda por raio a cada passo de física (barato no
## celular), quica no chão/paredes, rola até parar e explode no fim do pavio.
## Dano em área com queda por distância; parede entre a explosão e o alvo bloqueia.
## Também danifica construções (DestructiblePiece) e o cenário destrutível.

const PAVIO := 2.4
const RAIO := 7.0
const DANO_MAX := 105.0
const DANO_MIN := 15.0
const DANO_PECA := 420.0         # construções no centro da explosão
const DANO_CENARIO := 220.0      # árvores, pedras, carros
const GRAVIDADE := 22.0
const QUIQUE := 0.38
const VEL_LANCE := 19.0

var dono: Actor
var arena: Node
var vel := Vector3.ZERO
var _t := 0.0
var _parada := false
var _corpo: Node3D
## Onde a granada vai parar (previsão do arco; o HUD mostra o aviso ali). INF = sem previsão.
var pouso := Vector3.INF
var _prev_t := 0.0

static var _malha: ArrayMesh

## Lança a partir de "origem" na direção "dir" (já normalizada). Devolve a granada criada.
static func lancar(p_arena: Node, p_dono: Actor, origem: Vector3, dir: Vector3) -> Granada:
	var g := Granada.new()
	g.dono = p_dono
	g.arena = p_arena
	# arco: um pouco para cima, como um arremesso de mão
	g.vel = (dir + Vector3(0, 0.28, 0)).normalized() * VEL_LANCE
	if p_dono:
		g.vel += Vector3(p_dono.velocity.x, 0, p_dono.velocity.z) * 0.5
	g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p_arena.add_child(g)
	g.global_position = origem
	CenarioRede.contar(["g", p_arena.actors.find(p_dono) if "actors" in p_arena else -1, origem, g.vel])
	return g

func _ready() -> void:
	add_to_group("granadas")
	_corpo = MeshInstance3D.new()
	(_corpo as MeshInstance3D).mesh = malha()
	(_corpo as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_corpo)

## Malha cartoon original: corpo verde-oliva gomado, faixa amarela, alça e argola.
static func malha() -> ArrayMesh:
	if _malha != null:
		return _malha
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corpo := SphereMesh.new()
	corpo.radius = 0.09
	corpo.height = 0.2
	corpo.radial_segments = 10
	corpo.rings = 6
	var faixa := CylinderMesh.new()
	faixa.top_radius = 0.093
	faixa.bottom_radius = 0.093
	faixa.height = 0.03
	faixa.radial_segments = 10
	faixa.rings = 1
	var topo := CylinderMesh.new()
	topo.top_radius = 0.03
	topo.bottom_radius = 0.035
	topo.height = 0.06
	topo.radial_segments = 8
	topo.rings = 1
	var alca := BoxMesh.new()
	alca.size = Vector3(0.025, 0.11, 0.02)
	var argola := TorusMesh.new()
	argola.inner_radius = 0.018
	argola.outer_radius = 0.028
	argola.rings = 8
	argola.ring_segments = 6
	var partes := [
		[corpo, Color(0.33, 0.45, 0.2), Transform3D.IDENTITY],
		[faixa, Color(1.0, 0.8, 0.15), Transform3D.IDENTITY],
		[topo, Color(0.25, 0.25, 0.27), Transform3D(Basis(), Vector3(0, 0.11, 0))],
		[alca, Color(0.3, 0.3, 0.32), Transform3D(Basis(Vector3.BACK, -0.35), Vector3(0.045, 0.07, 0))],
		[argola, Color(0.75, 0.75, 0.78), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.035, 0.14, 0))],
	]
	for p: Array in partes:
		var m: PrimitiveMesh = p[0]
		var arr := m.get_mesh_arrays()
		var xf: Transform3D = p[2]
		var cor: Color = p[1]
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in idx:
			st.set_color(cor)
			st.set_normal(xf.basis * ns[i])
			st.add_vertex(xf * vs[i])
	_malha = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.5
	_malha.surface_set_material(0, mat)
	return _malha

## Segundos até explodir.
func restante() -> float:
	return maxf(PAVIO - _t, 0.0)

## Previsão de onde ela para: segue o arco (passos de 1/20 s) até tocar num chão; numa
## parede só reflete (como no jogo). Refeita a cada 0,1 s, então converge depois dos quiques.
func _prever() -> void:
	if _parada:
		pouso = global_position
		return
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = []
	if is_instance_valid(dono):
		ex.append(dono.get_rid())
	var p := global_position
	var v := vel
	var dt := 0.05
	var t := 0.0
	var falta := restante()
	while t < falta + 0.3:
		v.y -= GRAVIDADE * dt
		var q := PhysicsRayQueryParameters3D.create(p, p + v * dt, Actor.LAYER_WORLD, ex)
		var h := space.intersect_ray(q)
		if h:
			var n: Vector3 = h.normal
			p = (h.position as Vector3) + n * 0.1
			if n.y > 0.6:
				pouso = p
				return
			v = v.bounce(n) * QUIQUE
		else:
			p += v * dt
		t += dt
	pouso = p

func _physics_process(dt: float) -> void:
	_t += dt
	if _t >= PAVIO:
		_explodir()
		return
	_prev_t -= dt
	if _prev_t <= 0.0:
		_prev_t = 0.1
		_prever()
	if _parada:
		return
	vel.y -= GRAVIDADE * dt
	var de := global_position
	var para := de + vel * dt
	var ex: Array[RID] = []
	if is_instance_valid(dono):
		ex.append(dono.get_rid())
	var q := PhysicsRayQueryParameters3D.create(de, para, Actor.LAYER_WORLD | Actor.LAYER_ACTORS | Actor.LAYER_VIDRO, ex)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	if h and Vidracas.tentar(h, vel.normalized()):
		# vidraça: quebra e a granada passa (perde um pouco de força)
		vel *= 0.8
		h = {}
	if h:
		var n: Vector3 = h.normal
		global_position = (h.position as Vector3) + n * 0.1
		vel = vel.bounce(n) * QUIQUE
		if n.y > 0.6 and vel.length() < 1.5:
			vel = Vector3.ZERO
			_parada = true
		elif vel.length() > 3.0:
			Sfx.play_at("granada_quique", global_position, -8.0)
	else:
		global_position = para
	# gira no ar (rolando quando quica)
	if _corpo and vel.length() > 0.2:
		_corpo.rotate(vel.cross(Vector3.UP).normalized() if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT, -vel.length() * dt * 6.0)

func _explodir() -> void:
	set_physics_process(false)
	var c := global_position + Vector3(0, 0.35, 0)
	var space := get_world_3d().direct_space_state
	# personagens: dano com queda por distância, bloqueado por parede
	if arena and "actors" in arena:
		for a: Actor in arena.actors:
			if not is_instance_valid(a) or not a.alive or a.state != Actor.State.GROUND:
				continue
			var alvo := a.global_position + Vector3(0, 0.9, 0)
			var d := c.distance_to(alvo)
			if d > RAIO:
				continue
			var q := PhysicsRayQueryParameters3D.create(c, alvo, Actor.LAYER_WORLD)
			if space.intersect_ray(q):
				continue
			var k := clampf(d / RAIO, 0.0, 1.0)
			var dano := lerpf(DANO_MAX, DANO_MIN, k * k)
			# escudo energético entre a explosão e o personagem segura o dano
			if not EscudoEnergia.barreiras.is_empty() and EscudoEnergia.bloquear_explosao(c, alvo, dano, dono if is_instance_valid(dono) else null):
				continue
			a.take_damage(dano, dono if is_instance_valid(dono) else null, false, "Granada")
			# empurrão para longe da explosão
			var emp := (alvo - c).normalized() * lerpf(9.0, 2.0, k)
			a.velocity += Vector3(emp.x, absf(emp.y) * 0.5 + 3.0 * (1.0 - k), emp.z)
	# drones no ar dentro do raio também levam o dano
	for x in EscudoEnergia.barreiras.duplicate():
		if x is DroneElevacao and x.ativo():
			var dd: float = (x as DroneElevacao)._modelo.global_position.distance_to(c)
			if dd < RAIO:
				x.absorver(lerpf(DANO_MAX, DANO_MIN, dd / RAIO), x._modelo.global_position, dono if is_instance_valid(dono) else null)
	Vidracas.quebrar_raio(get_world_3d(), c, RAIO * 0.8)
	# construções e cenário destrutível
	var esfera := SphereShape3D.new()
	esfera.radius = RAIO * 0.65
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = esfera
	pq.transform = Transform3D(Basis(), c)
	pq.collision_mask = Actor.LAYER_WORLD
	var ja := {}
	for r: Dictionary in space.intersect_shape(pq, 48):
		var col: Object = r.collider
		if col == null or ja.has(col):
			continue
		if col is Veiculo:
			ja[col] = true
			var kv := clampf(c.distance_to((col as Veiculo).global_position) / esfera.radius, 0.0, 1.0)
			(col as Veiculo).receber_dano(DANO_PECA * 0.8 * (1.0 - kv * 0.6), dono if is_instance_valid(dono) else null)
		elif col is DestructiblePiece:
			ja[col] = true
			var pc := col as DestructiblePiece
			var k2 := clampf(c.distance_to(pc.centro()) / esfera.radius, 0.0, 1.0)
			pc.take_damage(DANO_PECA * (1.0 - k2 * 0.7))
		elif arena and "island" in arena and arena.island and arena.island.has_method("golpear"):
			var forma := int(r.get("shape", 0))
			if not arena.island.consultar(col, forma).is_empty():
				var res: Dictionary = arena.island.golpear(col, forma, c, DANO_CENARIO)
				if not res.is_empty() and res.get("destruido", false) and arena.has_method("efeito_quebra"):
					arena.efeito_quebra(res, (c - (res.pos as Vector3)).normalized() * -1.0)
	if arena and "effects" in arena and arena.effects:
		arena.effects.explosao(c)
	Sfx.play_at("explosao", c, 6.0)
	# tremor de câmera para o jogador perto
	if arena and "player" in arena and is_instance_valid(arena.player) and "rig" in arena and arena.rig:
		var dp: float = (arena.player as Actor).global_position.distance_to(c)
		if dp < 35.0:
			arena.rig.shake = maxf(arena.rig.shake, 1.3 * (1.0 - dp / 35.0))
			if dp < 12.0:
				Settings.vibrar(60)
	queue_free()
