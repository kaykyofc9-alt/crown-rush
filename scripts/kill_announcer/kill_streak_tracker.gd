class_name KillStreakTracker
extends RefCounted
## Contagem de abates de uma pessoa: multikill (dentro da janela) e sequência sem morrer são
## independentes. Só dados: usa o horário que recebe, sem Timer.

var multi := 0
var streak := 0
var _ultimo := -1.0e9

## Devolve as conquistas deste abate (sem contar headshot e first blood).
func registrar(agora: float, cfg: KillAnnouncerConfig) -> Array[String]:
	multi = multi + 1 if agora - _ultimo <= cfg.janela_multikill else 1
	_ultimo = agora
	streak += 1
	var out: Array[String] = []
	var maior: int = cfg.streak.keys().max()
	if cfg.streak.has(mini(streak, maior)):
		out.append(cfg.streak[mini(streak, maior)])
	if cfg.multikill.has(multi):
		out.append(cfg.multikill[multi])
	return out

## A última conquista se repete sem parar: a voz só fala de vez em quando.
func voz_repetida(cfg: KillAnnouncerConfig) -> bool:
	var maior: int = cfg.streak.keys().max()
	return streak > maior and (streak - maior) % maxi(cfg.repetir_ultima_a_cada, 1) != 0

func reiniciar() -> void:
	multi = 0
	streak = 0
	_ultimo = -1.0e9
