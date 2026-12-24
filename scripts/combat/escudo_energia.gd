class_name EscudoEnergia
extends Node3D
## Núcleo de Escudo de um personagem: três escudos (Guard frontal, Bastion semicircular,
## Dome esférico) com energia e integridade compartilhadas. Só um ligado por vez.
## Impactos são analíticos (segmento × forma): tiros hitscan, projéteis e explosões
## consultam EscudoEnergia.interceptar() antes de aplicar dano — sem corpos de física.
## O drone (DroneElevacao) também entra na mesma lista de barreiras.
const D := preload("res://scripts/data/escudo_dados.gd")

## Barreiras ativas no mundo (escudos ligados e drones no ar): objetos com
## cruzar(a, b) -> t (0..1, ou -1) e absorver(dano, ponto, atacante).
static var barreiras: Array = []

var dono: Actor
var energia := D.ENERGIA_MAX
var integridade := 100.0
var tipo := D.Tipo.NENHUM
var ultimo := D.Tipo.GUARD       # último usado (tecla V / bot)
var _sem_uso := 0.0              # tempo desde o último consumo
var _sem_dano := 99.0
var bloqueado_ate := 0.0         # quebrou: só liga de novo depois disso
var _troca_ate := 0.0
var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _aparecer := 0.0
var _impactos: Array[Vector4] = [Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9), Vector4(0, 0, 0, -9)]
var _imp_i := 0
var quebras := 0
var absorvido := 0.0

signal mudou

func _init(p_dono: Actor) -> void:
	dono = p_dono
	name = "Escudo"

func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://scripts/combat/escudo.gdshader")
	_mi = MeshInstance3D.new()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.visible = false
	add_child(_mi)
	set_physics_process(true)

static func agora() -> float:
	return Time.get_ticks_msec() / 1000.0

func pode_ligar(t: int) -> bool:
	if not WaterActionPolicy.pode(dono, WaterActionPolicy.Acao.ESCUDO):
		return false
	return dono.alive and t != D.Tipo.NENHUM and energia >= D.ENERGIA_MIN_ATIVAR \
		and agora() >= bloqueado_ate and agora() >= _troca_ate and integridade > 1.0 \
		and dono.state == Actor.State.GROUND and dono.veiculo == null \
		and (dono.drone == null or not dono.drone.ativo())

## Liga o escudo pedido; pedir o mesmo que já está ligado desliga.
func alternar(t: int) -> bool:
	if tipo == t:
		desligar()
		return false
	return ligar(t)

func ligar(t: int) -> bool:
	if tipo != D.Tipo.NENHUM:
		desligar()
	if not pode_ligar(t):
		return false
	tipo = t
	ultimo = t
	_mi.mesh = _malha(t)
	_mi.position = Vector3.ZERO
	_mi.visible = true
	if not barreiras.has(self):
		barreiras.append(self)
	Sfx.play_at("escudo_ligar", global_position, 0.0 if dono.is_player else -6.0)
	mudou.emit()
	return true

func desligar() -> void:
	if tipo == D.Tipo.NENHUM:
		return
	tipo = D.Tipo.NENHUM
	_troca_ate = agora() + D.RECARGA_TROCA
	barreiras.erase(self)
	Sfx.play_at("escudo_desligar", global_position, -4.0 if dono.is_player else -10.0)
	mudou.emit()

func ligado() -> bool:
	return tipo != D.Tipo.NENHUM

func _physics_process(delta: float) -> void:
	if tipo != D.Tipo.NENHUM:
		if not dono.alive or dono.state != Actor.State.GROUND or dono.veiculo != null:
			desligar()
		else:
			energia -= D.CONSUMO[tipo] * delta
			_sem_uso = 0.0
			if energia <= 0.0:
				energia = 0.0
				desligar()
	else:
		_sem_uso += delta
		if _sem_uso >= D.ENERGIA_ESPERA:
			energia = minf(D.ENERGIA_MAX, energia + D.ENERGIA_RECARGA * delta)
	_sem_dano += delta
	if _sem_dano >= D.INTEGRIDADE_ESPERA and integridade < 100.0 and agora() >= bloqueado_ate:
		integridade = minf(100.0, integridade + D.INTEGRIDADE_RECUPERA * delta)
	# aparecer/sumir suave
	_aparecer = move_toward(_aparecer, 1.0 if tipo != D.Tipo.NENHUM else 0.0, delta * 7.0)
	_mi.visible = _aparecer > 0.01 and _mi.mesh != null
	if _mi.visible:
		_mat.set_shader_parameter("aparecer", _aparecer)
		_mat.set_shader_parameter("integridade", integridade / 100.0)
		_mat.set_shader_parameter("impactos", _impactos)

## Dano recebido pelo escudo. Devolve o dano que passou (sempre 0: o escudo segura o tiro
## inteiro; o que sobra quando quebra é descartado, como na maioria dos jogos do gênero).
func absorver(dano: float, ponto: Vector3, atacante: Actor) -> float:
	if tipo == D.Tipo.NENHUM:
		return dano
	_sem_dano = 0.0
	absorvido += dano
	integridade -= dano / D.RESISTENCIA[tipo] * 100.0
	var local := _mi.global_transform.affine_inverse() * ponto
	_impactos[_imp_i] = Vector4(local.x, local.y, local.z, _tempo_shader())
	_imp_i = (_imp_i + 1) % 4
	Sfx.play_at("escudo_impacto", ponto, -6.0 if dono.is_player else -10.0)
	if atacante != null and atacante.arena and atacante.arena.has_method("spawn_impact"):
		atacante.arena.spawn_impact(ponto, (ponto - _centro()).normalized())
	if integridade <= 0.0:
		integridade = 0.0
		quebras += 1
		bloqueado_ate = agora() + D.RECARGA_QUEBRA
		Sfx.play_at("escudo_quebrar", ponto, 0.0 if dono.is_player else -4.0)
		desligar()
	mudou.emit()
	return 0.0

## TIME do shader = segundos desde o início do motor (mesma base de get_ticks_msec).
func _tempo_shader() -> float:
	return fmod(float(Time.get_ticks_msec()) / 1000.0, 3600.0)   # TIME do shader volta a 0 a cada hora

func _centro() -> Vector3:
	return dono.global_position + Vector3.UP * (D.DOME_ALTURA if tipo == D.Tipo.DOME else D.GUARD_ALTURA)

# ------------------------------------------------------------------ impactos analíticos
## Primeiro ponto em que o segmento a→b entra num escudo/drone que não seja do "excluir".
static func interceptar(a: Vector3, b: Vector3, excluir: Node = null) -> Dictionary:
	var melhor := 2.0
	var alvo: Object = null
	for x in barreiras:
		if not is_instance_valid(x) or x == excluir or x.get("dono") == excluir:
			continue
		var t: float = x.cruzar(a, b)
		if t >= 0.0 and t < melhor:
			melhor = t
			alvo = x
	if alvo == null:
		return {}
	return {"alvo": alvo, "t": melhor, "ponto": a.lerp(b, melhor)}

## t (0..1) da entrada do segmento na forma do escudo, ou -1.
func cruzar(a: Vector3, b: Vector3) -> float:
	if tipo == D.Tipo.NENHUM:
		return -1.0
	var xf := dono.global_transform
	var inv := xf.affine_inverse()
	var la := inv * a
	var lb := inv * b
	var dl := lb - la
	match tipo:
		D.Tipo.DOME:
			var c := Vector3(0, D.DOME_ALTURA, 0)
			if (la - c).length() < D.DOME_RAIO:
				return -1.0   # quem atira de dentro (aliado colado) não é barrado
			return _esfera(la, dl, c, D.DOME_RAIO, func(_p: Vector3) -> bool: return true)
		D.Tipo.GUARD:
			var c := Vector3(0, D.GUARD_ALTURA, D.GUARD_RECUO)
			var cosmax := cos(deg_to_rad(D.GUARD_MEIO_ANGULO))
			return _esfera(la, dl, c, D.GUARD_RAIO, func(p: Vector3) -> bool: return (p - c).normalized().dot(Vector3.FORWARD) >= cosmax)
		D.Tipo.BASTION:
			return _cilindro(la, dl)
	return -1.0

static func _esfera(o: Vector3, d: Vector3, c: Vector3, r: float, ok: Callable) -> float:
	var m := o - c
	var A := d.dot(d)
	if A < 1e-8:
		return -1.0
	var B := m.dot(d)
	var C := m.dot(m) - r * r
	var disc := B * B - A * C
	if disc < 0.0:
		return -1.0
	var s := sqrt(disc)
	for t in [(-B - s) / A, (-B + s) / A]:
		if t >= 0.0 and t <= 1.0 and ok.call(o + d * t):
			return t
	return -1.0

func _cilindro(o: Vector3, d: Vector3) -> float:
	var r := D.BASTION_RAIO
	var A := d.x * d.x + d.z * d.z
	if A < 1e-8:
		return -1.0
	var B := o.x * d.x + o.z * d.z
	var C := o.x * o.x + o.z * o.z - r * r
	var disc := B * B - A * C
	if disc < 0.0:
		return -1.0
	var s := sqrt(disc)
	for t in [(-B - s) / A, (-B + s) / A]:
		if t < 0.0 or t > 1.0:
			continue
		var p: Vector3 = o + d * t
		if p.y >= -0.1 and p.y <= D.BASTION_ALTURA and p.z <= 0.0:   # metade da frente (-Z)
			return t
	return -1.0

## Explosão em "centro" atingindo "alvo": o escudo do alvo (ou outro no caminho) segura?
static func bloquear_explosao(centro: Vector3, alvo: Vector3, dano: float, atacante: Actor) -> bool:
	var h := interceptar(centro, alvo)
	if h.is_empty():
		return false
	h.alvo.absorver(dano, h.ponto, atacante)
	return true

# ------------------------------------------------------------------ malhas
static var _malhas := {}

static func _malha(t: int) -> ArrayMesh:
	if _malhas.has(t):
		return _malhas[t]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match t:
		D.Tipo.DOME:
			_casca(st, Vector3(0, D.DOME_ALTURA, 0), D.DOME_RAIO, 0.0, PI, -PI, PI, 36, 18, false)
		D.Tipo.GUARD:
			var m := deg_to_rad(D.GUARD_MEIO_ANGULO)
			# calota virada para -Z: longitude em volta de -Z, latitude limitada
			_casca(st, Vector3(0, D.GUARD_ALTURA, D.GUARD_RECUO), D.GUARD_RAIO, PI * 0.5 - m, PI * 0.5 + m, PI - m, PI + m, 12, 12)
		D.Tipo.BASTION:
			var n := 20
			var r := D.BASTION_RAIO
			for i in n:
				var a0 := PI * i / n
				var a1 := PI * (i + 1) / n
				for j in 6:
					var y0 := D.BASTION_ALTURA * j / 6.0
					var y1 := D.BASTION_ALTURA * (j + 1) / 6.0
					# metade da frente (-Z): x = cos, z = -sin
					var q00 := Vector3(cos(a0) * r, y0, -sin(a0) * r)
					var q10 := Vector3(cos(a1) * r, y0, -sin(a1) * r)
					var q01 := Vector3(q00.x, y1, q00.z)
					var q11 := Vector3(q10.x, y1, q10.z)
					var u0 := float(i) / n * 3.0
					var u1 := float(i + 1) / n * 3.0
					var v0 := y0 / D.BASTION_ALTURA * 1.6
					var v1 := y1 / D.BASTION_ALTURA * 1.6
					_quad(st, q00, q10, q11, q01, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1),
						[_beira(i, j, n, 6), _beira(i + 1, j, n, 6), _beira(i + 1, j + 1, n, 6), _beira(i, j + 1, n, 6)])
	st.generate_normals()
	var m := st.commit()
	_malhas[t] = m
	return m

## Pedaço de esfera: theta (0 = topo .. PI = base), phi em volta do eixo Y (0 = +X; -Z = PI/2... usa atan2).
static func _casca(st: SurfaceTool, c: Vector3, r: float, th0: float, th1: float, ph0: float, ph1: float, nph: int, nth: int, aberta := true) -> void:
	for i in nph:
		for j in nth:
			var p: Callable = func(ii: int, jj: int) -> Vector3:
				var th := lerpf(th0, th1, float(jj) / nth)
				var ph := lerpf(ph0, ph1, float(ii) / nph)
				# ph = PI aponta para -Z (frente do personagem)
				return c + Vector3(sin(th) * sin(ph), cos(th), sin(th) * cos(ph)) * r
			var uv: Callable = func(ii: int, jj: int) -> Vector2:
				return Vector2(float(ii) / nph * (ph1 - ph0) / PI * 2.0, float(jj) / nth * (th1 - th0) / PI * 2.0)
			_quad(st, p.call(i, j), p.call(i + 1, j), p.call(i + 1, j + 1), p.call(i, j + 1), uv.call(i, j), uv.call(i + 1, j), uv.call(i + 1, j + 1), uv.call(i, j + 1),
				[_beira(i, j, nph, nth), _beira(i + 1, j, nph, nth), _beira(i + 1, j + 1, nph, nth), _beira(i, j + 1, nph, nth)] if aberta else [0.0, 0.0, 0.0, 0.0])

## 1 na beirada de um escudo aberto, 0 por dentro (o shader acende a moldura).
static func _beira(i: int, j: int, ni: int, nj: int) -> float:
	return 1.0 if i == 0 or j == 0 or i == ni or j == nj else 0.0

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, be: Array) -> void:
	for v in [[a, ua, be[0]], [b, ub, be[1]], [c, uc, be[2]], [a, ua, be[0]], [c, uc, be[2]], [d, ud, be[3]]]:
		st.set_uv(v[1])
		st.set_color(Color(v[2], 0, 0))
		st.add_vertex(v[0])
