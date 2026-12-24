class_name KillAnnouncerManager
extends CanvasLayer
## Recebe as eliminações confirmadas da partida, conta as sequências de cada um (bots
## também) e, só para o jogador, mostra a medalha e chama o narrador.
## Não mexe em dano nem em vida: apenas escuta o que o combate já decidiu.

signal elimination_confirmed(evento: Dictionary)
signal headshot_confirmed(evento: Dictionary)
signal multikill_updated(atacante: Actor, total: int)
signal kill_streak_updated(atacante: Actor, total: int)
signal achievement_triggered(atacante: Actor, id: String)

const CFG: KillAnnouncerConfig = preload("res://scripts/kill_announcer/kill_announcer_config.tres")
const CENA := "res://scripts/kill_announcer/kill_medal.tscn"   # (preload fecharia um círculo com o HUD)
var audio: KillAudioManager
var medalha: KillMedalController
var _jogador: Actor
var _contas := {}            # id do atacante -> KillStreakTracker
var _vistos := {}            # id da vítima -> true (cada um só é eliminado uma vez)
var _saiu_primeiro := false
var _seq := 0

func setup(jogador: Actor) -> void:
	_jogador = jogador
	layer = 3
	audio = KillAudioManager.new()
	add_child(audio)
	audio.setup(CFG)
	medalha = (load(CENA) as PackedScene).instantiate()
	add_child(medalha)
	medalha.setup(CFG)
	medalha.aquecer()

func sequencia_de(a: Actor) -> KillStreakTracker:
	var id := a.get_instance_id()
	if not _contas.has(id):
		_contas[id] = KillStreakTracker.new()
	return _contas[id]

## Chamado uma vez por morte confirmada. "agora" em segundos, relógio que só anda para a frente.
func registrar(vitima: Actor, atacante: Actor, arma: String, headshot: bool, agora := -1.0) -> void:
	var vid := vitima.get_instance_id()
	if _vistos.has(vid):
		return                                   # evento repetido
	_vistos[vid] = true
	sequencia_de(vitima).reiniciar()
	if vitima == _jogador:
		audio.parar()
		medalha.esconder()
	if atacante == null or atacante == vitima or atacante.team == vitima.team:
		return                                   # queda, tempestade, si mesmo ou aliado
	if agora < 0.0:
		agora = Time.get_ticks_msec() * 0.001
	_seq += 1
	var conta := sequencia_de(atacante)
	var ids := conta.registrar(agora, CFG)
	var primeiro := not _saiu_primeiro
	_saiu_primeiro = true
	if primeiro:
		ids.append("first_blood")
	var evento := {"id": _seq, "atacante": atacante, "vitima": vitima, "arma": arma, "headshot": headshot,
		"hora": agora, "multikill": conta.multi, "streak": conta.streak, "first_blood": primeiro}
	elimination_confirmed.emit(evento)
	multikill_updated.emit(atacante, conta.multi)
	kill_streak_updated.emit(atacante, conta.streak)
	if headshot:
		headshot_confirmed.emit(evento)
	for id in ids:
		achievement_triggered.emit(atacante, id)
	if atacante == _jogador:
		_celebrar(evento, ids, conta)
	elif primeiro and Settings.first_blood_global:
		audio.anunciar(["first_blood"] as Array[String])

func _celebrar(e: Dictionary, ids: Array[String], conta: KillStreakTracker) -> void:
	ids.sort_custom(func(a: String, b: String) -> bool: return CFG.prio(a) < CFG.prio(b))
	var hs: bool = e.headshot
	var maior: String = ids[0] if not ids.is_empty() else ("headshot" if hs else "normal")
	# headshot manda na caveira; o nome escrito é o da conquista mais importante
	var qual := "headshot" if hs else ("normal" if maior == "first_blood" else maior)
	var partes: PackedStringArray = []
	if hs and maior != "headshot":
		partes.append("HEADSHOT")
	if ids.size() > 1:
		partes.append(CFG.nomes[ids[1]])
	partes.append(String((e.vitima as Actor).display_name))
	if conta.streak > 1:
		partes.append("%d abates" % conta.streak)
	var dur := CFG.duracao_conquista if not ids.is_empty() else (CFG.duracao_headshot if hs else CFG.duracao_normal)
	medalha.mostrar(qual, maior, "  •  ".join(partes), dur)
	audio.som("abate_cabeca" if hs else "abate", -1.0)
	if not ids.is_empty():
		audio.som("conquista_%d" % (3 if CFG.prio(maior) <= 2 else (2 if CFG.prio(maior) == 3 else 1)), -5.0)
	# voz: a conquista mais importante e, se sobrar espaço, "headshot"
	var falas: Array[String] = []
	if not ids.is_empty() and not (maior == "crown_slayer" and conta.voz_repetida(CFG)):
		falas.append(maior)
	if hs:
		falas.append("headshot")
	audio.anunciar(falas)
