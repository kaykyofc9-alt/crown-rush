class_name AimTargetSelector
extends RefCounted
## Escolhe quem o jogador está tentando acertar: só quem já está perto da mira, vivo, inimigo
## e com o peito à vista. Usa a grade da partida e no máximo dois candidatos com raio por busca.

var alvo: Actor
var visivel := false
var raios := 0                       # diagnóstico
var _cfg: AimAssistConfig
var _lista: Array[Actor] = []
var _busca_t := 0.0
var _visao_t := 0.0
var _q: PhysicsRayQueryParameters3D
## Depois de eliminar alguém a mira não pula sozinha para o próximo.
var esperando_intencao := false

func _init(cfg: AimAssistConfig) -> void:
	_cfg = cfg
	_q = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, Actor.LAYER_WORLD | Actor.LAYER_VEICULO)

func soltar() -> void:
	alvo = null
	visivel = false

func atualizar(dt: float, eu: Actor, arena: Node, cam: Vector3, frente: Vector3, p: AimAssistProfile, manual: Vector2) -> void:
	_busca_t -= dt
	_visao_t -= dt
	var alcance := minf(p.alcance, _cfg.alcance_maximo)
	if alvo != null:
		if not is_instance_valid(alvo) or not alvo.alive:
			esperando_intencao = true
			soltar()
		elif not _serve(alvo, eu) or _angulo(alvo, cam, frente) > _cone(p, alvo.ponto_peito().distance_to(cam)) + _cfg.angulo_manter_mais or alvo.global_position.distance_to(eu.global_position) > alcance * 1.05:
			soltar()
		elif _visao_t <= 0.0:
			_visao_t = _cfg.conferir_visao
			visivel = _ve(eu, alvo, cam)
			if not visivel:
				soltar()
	if _busca_t > 0.0 or esperando_intencao:
		return
	_busca_t = 1.0 / _cfg.buscas_por_segundo
	(arena.grade as GradeEspacial).perto(eu.global_position, alcance, _lista)
	# dois melhores por nota (menor = melhor); o alvo atual tem vantagem
	var a1: Actor
	var a2: Actor
	var n1 := INF
	var n2 := INF
	for a in _lista:
		if a == eu or not _serve(a, eu):
			continue
		var para := a.ponto_peito() - cam
		var d := para.length()
		var cosseno := para.dot(frente) / maxf(d, 0.01)
		if cosseno < 0.96:
			continue
		var ang := rad_to_deg(acos(minf(cosseno, 1.0)))
		var cone := _cone(p, d)
		if ang > cone:
			continue
		var nota := ang / cone + 0.25 * d / alcance
		if a == alvo:
			nota -= _cfg.vantagem_atual
		if manual.length_squared() > 0.0025:
			# o jogador está levando a mira para o lado deste?
			var lado := frente.cross(Vector3.UP).dot(para)
			nota -= 0.15 * signf(lado) * signf(manual.x) if absf(manual.x) > absf(manual.y) else 0.0
		if nota < n1:
			n2 = n1
			a2 = a1
			n1 = nota
			a1 = a
		elif nota < n2:
			n2 = nota
			a2 = a
	if a1 == null or a1 == alvo:
		return
	if _ve(eu, a1, cam):
		alvo = a1
	elif a2 != null and a2 != alvo and alvo == null and _ve(eu, a2, cam):
		alvo = a2
	else:
		return
	visivel = true
	_visao_t = _cfg.conferir_visao

## Abertura (graus) em que a mira pega alguém: de perto o corpo ocupa mais ângulo.
func _cone(p: AimAssistProfile, dist: float) -> float:
	return clampf(rad_to_deg(atan(_cfg.raio_pega / maxf(dist, 0.5))), p.angulo_aquisicao, _cfg.angulo_maximo)

func _serve(a: Actor, eu: Actor) -> bool:
	return a.alive and a.team != eu.team and a.state == Actor.State.GROUND and a.visible and a.veiculo == null and not a.agua.mergulhado

func _angulo(a: Actor, cam: Vector3, frente: Vector3) -> float:
	return rad_to_deg(frente.angle_to(a.ponto_peito() - cam))

## Câmera -> peito e olhos -> peito livres de parede, árvore, porta, veículo e escudo.
func _ve(eu: Actor, a: Actor, cam: Vector3) -> bool:
	var peito := a.ponto_peito()
	var olhos := eu.eye_position()
	var espaco := eu.get_world_3d().direct_space_state
	# a câmera fica atrás do personagem: o que está entre ela e ele não conta
	var dir := (peito - cam).normalized()
	_q.from = cam + dir * maxf((olhos - cam).dot(dir), 0.0)
	_q.to = peito
	raios += 1
	if not espaco.intersect_ray(_q).is_empty():
		return false
	_q.from = olhos
	raios += 1
	if not espaco.intersect_ray(_q).is_empty():
		return false
	return EscudoEnergia.interceptar(olhos, peito, eu).is_empty()
