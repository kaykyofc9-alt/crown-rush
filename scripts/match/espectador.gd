class_name Espectador
extends Node
## Modo espectador: depois de eliminado, a câmera segue quem continua vivo. Começa por quem
## eliminou o jogador; quando o assistido cai, passa para quem o eliminou (ou o mais perto).
## Arrastar (mouse ou dedo) gira a câmera; parado, ela volta para trás do assistido.
## A/D ou setas trocam de jogador.

signal trocou(alvo: Actor)

const GRAUS_POR_PIXEL := 0.2
const VOLTA_S := 2.0          # sem arrastar por esse tempo: a câmera se alinha de novo
const ESPERA_QUEDA_S := 1.5   # fica um instante no lugar da queda antes de trocar

var arena: MatchController
var alvo: Actor
var _sem_arrastar := 99.0
var _troca_em := -1.0
var _proximo: Actor

func comecar(p_arena: MatchController, primeiro: Actor) -> void:
	arena = p_arena
	arena.rig.espectador = true
	arena.rig.olho_livre = false
	_focar(primeiro if _serve(primeiro) and not arena.equipes else _mais_perto(arena.player.global_position))

func _serve(a: Actor) -> bool:
	return is_instance_valid(a) and a.alive and a != arena.player

func vivos() -> Array[Actor]:
	var out: Array[Actor] = []
	for a in arena.actors:
		if _serve(a):
			out.append(a)
	# com times: primeiro os aliados; sem nenhum vivo, qualquer um
	var aliados := out.filter(func(a: Actor) -> bool: return a.team == arena.player.team)
	return aliados if arena.equipes and not aliados.is_empty() else out

func _mais_perto(pos: Vector3) -> Actor:
	var best: Actor = null
	for a in vivos():
		if best == null or a.global_position.distance_squared_to(pos) < best.global_position.distance_squared_to(pos):
			best = a
	return best

func trocar(passo: int) -> void:
	var l := vivos()
	if l.is_empty():
		return
	Sfx.play("ui", -6.0)
	# (o assistido pode ter acabado de cair: find devolve -1 e começa da ponta)
	_focar(l[posmod(l.find(alvo) + passo, l.size())])

func _focar(a: Actor) -> void:
	_troca_em = -1.0
	if a == null:
		return
	# a câmera esconde o corpo quando encosta nele: devolve o do assistido anterior
	if is_instance_valid(alvo) and alvo.alive:
		alvo.visual.visible = true
	alvo = a
	arena.foco = a
	arena.rig.follow_actor(a)
	arena.rig.yaw = a.yaw
	arena.rig.pitch = -0.2
	_sem_arrastar = 99.0
	trocou.emit(a)

## O assistido foi eliminado.
func ao_cair(vitima: Actor, autor: Actor) -> void:
	if vitima == alvo:
		_proximo = autor
		_troca_em = ESPERA_QUEDA_S

func _process(delta: float) -> void:
	if arena == null or not is_instance_valid(alvo):
		return
	if _troca_em >= 0.0:
		_troca_em -= delta
		if _troca_em < 0.0:
			_focar(_proximo if _serve(_proximo) and not arena.equipes else _mais_perto(alvo.global_position))
		return
	_sem_arrastar += delta
	if _sem_arrastar > VOLTA_S and alvo.alive:
		var k := 1.0 - exp(-4.0 * delta)
		arena.rig.yaw = lerp_angle(arena.rig.yaw, alvo.yaw, k)
		arena.rig.pitch = lerpf(arena.rig.pitch, -0.2, k)

func _unhandled_input(ev: InputEvent) -> void:
	if arena == null:
		return
	# (no celular o toque chega também como mouse: emulate_mouse_from_touch)
	if ev is InputEventMouseMotion and ev.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		arena.rig.add_look(ev.relative.x * GRAUS_POR_PIXEL, ev.relative.y * GRAUS_POR_PIXEL)
		_sem_arrastar = 0.0
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode in [KEY_A, KEY_LEFT]:
			trocar(-1)
		elif ev.keycode in [KEY_D, KEY_RIGHT]:
			trocar(1)
