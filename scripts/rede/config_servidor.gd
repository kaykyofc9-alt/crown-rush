class_name ConfigServidor
extends RefCounted
## Configuração do servidor: um arquivo .cfg (servidor/*.cfg) e, por cima dele, argumentos
## --nome=valor. Nada de endereço, porta ou senha dentro do código.

var porta := 7350
var porta_busca := 0             # responde a "tem servidor nesta rede?" (0 = porta + 10)
var endereco := "*"              # interface onde escuta ("*" = todas; "127.0.0.1" = só este PC)
var publico := ""                # endereço divulgado aos jogadores (o do túnel, por exemplo)
var modo := "battle_royale"      # battle_royale | 4x4
var participantes := 50          # pessoas + bots
var max_pessoas := 50
var completar_com_bots := true
var minimo_pessoas := 2          # quem vem do botão JOGAR só entra quando há esse número
var espera := 45.0               # segundos de sala depois que a primeira pessoa entra
var fotos_por_segundo := 20      # posições enviadas (a simulação interna é sempre 60)
var raio_perto := 160.0          # m: todas as fotos
var raio_medio := 420.0          # m: 1 em cada 4; além disso, 1 por segundo
var compensacao_ms := 250        # quanto o tiro pode "voltar no tempo", no máximo
var tempo_reconexao := 90.0      # segundos com o lugar guardado depois de cair
var rodadas_para_vencer := 4      # 4x4
var preparo := 5.0               # 4x4: s parados no começo da rodada
var duracao_rodada := 110.0      # 4x4: s até a tempestade fechar de vez
var semente := 0                 # 0 = sorteada
var estado := ""                 # arquivo onde o servidor escreve os números para o painel

static func carregar() -> ConfigServidor:
	var c := ConfigServidor.new()
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			args[a.get_slice("=", 0).trim_prefix("--").replace("-", "_")] = a.substr(a.find("=") + 1)
	var f := ConfigFile.new()
	var arq: String = args.get("config", "")
	if arq != "":
		var e := f.load(arq)
		if e != OK:
			push_error("Configuração não abriu (%s): %s" % [error_string(e), arq])
	for p in c.get_property_list():
		if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var v: Variant = f.get_value("servidor", p.name, c.get(p.name))
		if args.has(p.name):
			v = args[p.name]
		c.set(p.name, type_convert(str_to_var(v) if v is String and p.type == TYPE_BOOL else v, p.type))
	if c.modo == "4x4":
		c.participantes = 8
	c.participantes = clampi(c.participantes, 2, 100)
	c.max_pessoas = clampi(c.max_pessoas, 1, c.participantes)
	c.fotos_por_segundo = clampi(c.fotos_por_segundo, 5, 60)
	c.compensacao_ms = clampi(c.compensacao_ms, 0, 400)
	return c
