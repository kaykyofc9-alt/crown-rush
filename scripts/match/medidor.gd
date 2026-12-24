class_name Medidor
extends RefCounted
## Contadores de diagnóstico da partida (só somas; quem lê é tests/bench_partida).

static var raios := 0          # linha de visão, desvio e cobertura dos bots
static var decisoes := 0
static var poses := 0
static var rotas := 0

static func zerar() -> void:
	raios = 0
	decisoes = 0
	poses = 0
	rotas = 0

static var t := {}
static func soma(nome: String, t0: int) -> void:
	t[nome] = t.get(nome, 0) + Time.get_ticks_usec() - t0
	t[nome + "#"] = t.get(nome + "#", 0) + 1
