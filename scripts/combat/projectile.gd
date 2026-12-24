class_name Projectile
extends Node3D
## Projétil com gravidade (sniper). Testa colisão por segmento a cada tick.

var shooter: Actor
var data: WeaponData
var velocity := Vector3.ZERO
var start := Vector3.ZERO
var life := 2.0
var atraso := 0                  # compensação de rede do atirador, fixada no disparo

func launch(p_shooter: Actor, p_data: WeaponData, from: Vector3, dir: Vector3) -> void:
	shooter = p_shooter
	data = p_data
	atraso = shooter.atraso_mira if shooter else 0
	start = from
	global_position = from
	velocity = dir * data.projectile_speed
	var m := BoxMesh.new()
	m.size = Vector3(0.05, 0.05, 1.2)
	var mi := Toon.mesh_instance(m, Toon.mat(data.color.lerp(Color.WHITE, 0.5), 2.5, false), self)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	velocity.y -= data.projectile_gravity * delta
	var from := global_position
	var to := from + velocity * delta
	var ex: Array[RID] = []
	if is_instance_valid(shooter):
		ex.append(shooter.get_rid())
	var hit: Dictionary
	if is_instance_valid(shooter):
		shooter.atraso_mira = atraso
		hit = shooter.raio_bala(from, to)
	else:
		hit = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Actor.MASCARA_BALA))
	# escudo energético / drone no caminho (até o ponto atingido ou o fim do passo)
	if not EscudoEnergia.barreiras.is_empty():
		var bar := EscudoEnergia.interceptar(from, hit.position if hit else to, shooter if is_instance_valid(shooter) else null)
		if not bar.is_empty():
			var atir: Actor = shooter if is_instance_valid(shooter) else null
			var dano := atir.dano_na_distancia(data, start.distance_to(bar.ponto)) if atir else data.damage
			bar.alvo.absorver(dano, bar.ponto, atir)
			queue_free()
			return
	if hit and Vidracas.tentar(hit, velocity.normalized()):
		# vidraça: quebra e a bala segue
		hit = get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(hit.position + velocity.normalized() * 0.03, to, Actor.MASCARA_BALA, ex))
	if hit:
		if hit.collider is Actor and is_instance_valid(shooter):
			shooter.apply_hit(hit.collider, data, hit.position, start.distance_to(hit.position))
		elif hit.collider is Veiculo:
			(hit.collider as Veiculo).receber_dano(data.damage * 0.6, shooter if is_instance_valid(shooter) else null)
		elif hit.collider is DestructiblePiece and is_instance_valid(shooter) and shooter.arena.has_method("atingir_estrutura"):
			shooter.arena.atingir_estrutura(shooter, hit.collider, data.damage, hit.position)
		queue_free()
		return
	global_position = to
	if velocity.length_squared() > 0.01:
		look_at(to + velocity, Vector3.UP)
