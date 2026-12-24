class_name Marcacoes
extends Node3D
## Marcações de destino: uma por jogador, vistas só pela própria equipe. Guarda os dados,
## o feixe no mundo e a distância (5×/s). Na rede só passam criação, troca e remoção
## (pacote/receber); cada aparelho calcula a própria distância.

signal mudou(dono: Actor)

const CHEGOU := 10.0            # m: perto disso a marcação some
const INTERVALO_MS := 200       # no máximo 5 marcações por segundo por jogador
const CORES := [Color("35a7ff"), Color("4be06a"), Color("ff9a2e"), Color("b46bff")]
const FEIXE := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 cor : source_color;
varying float alto;
void vertex() {
	// de longe o feixe engrossa um pouco, para não sumir num pixel
	float d = distance((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz, CAMERA_POSITION_WORLD);
	VERTEX.xz *= max(1.0, d * 0.006);
	alto = VERTEX.y;
}
void fragment() { ALBEDO = cor * (0.55 * pow(1.0 - alto / 140.0, 1.5)); }"""

var arena: MatchController
var limites := Rect2()
## Actor -> {pos: Vector3, t: float (idade), dist: float}
var marcas := {}
var _ultima := {}               # Actor -> ms da última marcação
var _feixes := {}               # Actor -> MeshInstance3D (reaproveitado)
var _tick := 0.0
static var _shader: Shader

func setup(m: MatchController) -> void:
	arena = m
	limites = m.island.limites_mapa()
	set_process(false)

## Marca (ou troca) o destino de um jogador. false = recusado.
func set_waypoint(dono: Actor, xz: Vector2) -> bool:
	if dono == null or not xz.is_finite() or not limites.has_point(xz):
		return false
	var agora := Time.get_ticks_msec()
	if agora - int(_ultima.get(dono, -INTERVALO_MS)) < INTERVALO_MS:
		return false
	_ultima[dono] = agora
	marcas[dono] = {"pos": Vector3(xz.x, _altura(xz), xz.y), "t": 0.0, "dist": 0.0}
	_medir(dono)
	_mostrar_feixe(dono)
	set_process(true)
	mudou.emit(dono)
	return true

func remove_waypoint(dono: Actor) -> void:
	if marcas.erase(dono):
		if _feixes.has(dono):
			_feixes[dono].visible = false
		mudou.emit(dono)
	set_process(not marcas.is_empty())

## Donos cuja marcação `quem` pode ver (ele e a equipe).
func visiveis(quem: Actor) -> Array:
	return marcas.keys().filter(func(d: Actor) -> bool: return is_instance_valid(d) and _aliado(quem, d))

func cor(dono: Actor) -> Color:
	return CORES[indice(dono)]

## Lugar do jogador na equipe (0..3).
func indice(dono: Actor) -> int:
	var n := 0
	for a: Actor in arena.actors:
		if a == dono:
			break
		if a.team == dono.team:
			n += 1
	return n % CORES.size()

# ---------------------------------------------------------------- rede
## O que vai pela rede quando a marcação muda (nada mais).
func pacote(dono: Actor) -> Dictionary:
	var d := {"id": arena.actors.find(dono), "equipe": dono.team, "tem": marcas.has(dono)}
	if d.tem:
		d.xz = Vector2(marcas[dono].pos.x, marcas[dono].pos.z)
	return d

## Servidor: `remetente` é quem a conexão diz que é; o pacote não pode falar por outro.
func receber(remetente: Actor, d: Dictionary) -> bool:
	var eu := arena.actors.find(remetente)
	if eu < 0 or not d.get("id") is int or d.id != eu or not d.get("equipe") is int or d.equipe != remetente.team or not d.get("tem") is bool:
		return false
	if d.tem:
		return remetente.alive and d.get("xz") is Vector2 and set_waypoint(remetente, d.xz)
	remove_waypoint(remetente)
	return true

# ---------------------------------------------------------------- interno
func _aliado(a: Actor, b: Actor) -> bool:
	return a == b or (a != null and a.team == b.team)

## Superfície no ponto (telhado, ponte, chão ou água): um raio só, na hora de marcar.
func _altura(xz: Vector2) -> float:
	var chao := maxf(arena.island.height_at(xz.x, xz.y), 0.0)
	var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, 500.0, xz.y), Vector3(xz.x, -10.0, xz.y), 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return maxf(chao, r.position.y) if r else chao

func _medir(dono: Actor) -> void:
	# a distância mostrada é sempre a de quem está olhando
	var eu: Actor = arena.foco if arena.foco != null else arena.player
	marcas[dono].dist = eu.global_position.distance_to(marcas[dono].pos)

func _process(delta: float) -> void:
	_tick -= delta
	for d in marcas:
		marcas[d].t += delta
	if _tick > 0.0:
		return
	_tick = 0.2
	for d in marcas.keys():
		if not is_instance_valid(d) or not d.alive:
			remove_waypoint(d)
			continue
		_medir(d)
		var v: Vector3 = d.global_position - marcas[d].pos
		if d.state != Actor.State.IN_SHIP and Vector2(v.x, v.z).length() < CHEGOU and absf(v.y) < 25.0:
			remove_waypoint(d)
		elif _feixes.has(d):
			_feixes[d].visible = _mostra(d)

func _mostra(dono: Actor) -> bool:
	return Settings.feixe_marcacao and _aliado(arena.foco if arena.foco != null else arena.player, dono)

func _mostrar_feixe(dono: Actor) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f: MeshInstance3D = _feixes.get(dono)
	if f == null:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = FEIXE
		var c := CylinderMesh.new()
		c.top_radius = 0.22
		c.bottom_radius = 0.3
		c.height = 140.0
		c.radial_segments = 8
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		f = MeshInstance3D.new()
		var am := ArrayMesh.new()     # base no chão: y vai de 0 a 140
		var arr := c.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i].y += 70.0
		arr[Mesh.ARRAY_VERTEX] = v
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		f.mesh = am
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter("cor", cor(dono))
		f.material_override = mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.extra_cull_margin = 20.0
		add_child(f)
		_feixes[dono] = f
	f.global_position = marcas[dono].pos
	f.visible = _mostra(dono)
