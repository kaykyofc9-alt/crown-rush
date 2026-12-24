extends Node
## Progresso do jogador salvo em user://crown_perfil.cfg: nome, nível/XP, moedas (ouro),
## diamantes, itens possuídos, itens equipados, personagem escolhido e passe de temporada.
## Moedas e diamantes são só do jogo (não existe compra com dinheiro real).

signal mudou

const PATH := "user://crown_perfil.cfg"
const XP_POR_NIVEL := 1000
const XP_POR_NIVEL_PASSE := 600
const NIVEIS_PASSE := 30

var nome := "Jogador"
var nivel := 1
var xp := 0
var ouro := 2000
var diamantes := 150
var possui := {}          # id -> true
var equipado := {}        # categoria -> id
var personagem := "ghost"
var modo := "solo"
var passe_nivel := 1
var passe_xp := 0
var passe_elite := false
var passe_resgatado := {} # "g12" / "e12" -> true
var missoes := {}         # id -> progresso
var stats := {"partidas": 0, "vitorias": 0, "abates": 0, "melhor": 0}

func _ready() -> void:
	carregar()
	for c in Catalogo.CATEGORIAS:
		if not equipado.has(c):
			var padrao: String = Catalogo.padrao(c)
			if padrao != "":
				equipado[c] = padrao
				possui[padrao] = true

func carregar() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	nome = str(cfg.get_value("p", "nome", nome))
	nivel = int(cfg.get_value("p", "nivel", nivel))
	xp = int(cfg.get_value("p", "xp", xp))
	ouro = int(cfg.get_value("p", "ouro", ouro))
	diamantes = int(cfg.get_value("p", "diamantes", diamantes))
	possui = cfg.get_value("p", "possui", possui)
	equipado = cfg.get_value("p", "equipado", equipado)
	personagem = str(cfg.get_value("p", "personagem", personagem))
	modo = str(cfg.get_value("p", "modo", modo))
	passe_nivel = int(cfg.get_value("passe", "nivel", passe_nivel))
	passe_xp = int(cfg.get_value("passe", "xp", passe_xp))
	passe_elite = bool(cfg.get_value("passe", "elite", passe_elite))
	passe_resgatado = cfg.get_value("passe", "resgatado", passe_resgatado)
	missoes = _dic(cfg.get_value("passe", "missoes", missoes))
	# perfil de versão antiga: completa as estatísticas que faltarem (senão o fim de
	# partida quebrava ao ler stats.melhor/vitorias)
	var lidas := _dic(cfg.get_value("p", "stats", stats))
	for k in stats:
		if not lidas.has(k):
			lidas[k] = stats[k]
	stats = lidas
	possui = _dic(possui)
	equipado = _dic(equipado)
	passe_resgatado = _dic(passe_resgatado)

## Arquivo editado/corrompido: um campo que deveria ser dicionário vira dicionário vazio.
static func _dic(v) -> Dictionary:
	return v if v is Dictionary else {}

func salvar() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("p", "nome", nome)
	cfg.set_value("p", "nivel", nivel)
	cfg.set_value("p", "xp", xp)
	cfg.set_value("p", "ouro", ouro)
	cfg.set_value("p", "diamantes", diamantes)
	cfg.set_value("p", "possui", possui)
	cfg.set_value("p", "equipado", equipado)
	cfg.set_value("p", "personagem", personagem)
	cfg.set_value("p", "modo", modo)
	cfg.set_value("p", "stats", stats)
	cfg.set_value("passe", "nivel", passe_nivel)
	cfg.set_value("passe", "xp", passe_xp)
	cfg.set_value("passe", "elite", passe_elite)
	cfg.set_value("passe", "resgatado", passe_resgatado)
	cfg.set_value("passe", "missoes", missoes)
	cfg.save(PATH)
	mudou.emit()

# ---------------------------------------------------------------- economia
func tem(id: String) -> bool:
	return possui.has(id)

func saldo(moeda: String) -> int:
	return diamantes if moeda == "diamante" else ouro

## Compra um item do catálogo. Retorna "" se deu certo, ou o motivo da recusa.
func comprar(id: String) -> String:
	var it: Dictionary = Catalogo.item(id)
	if it.is_empty():
		return "Item inexistente."
	if tem(id):
		return "Você já possui este item."
	var preco: int = it.preco
	if saldo(it.moeda) < preco:
		return "Saldo insuficiente."
	if it.moeda == "diamante":
		diamantes -= preco
	else:
		ouro -= preco
	possui[id] = true
	salvar()
	return ""

func equipar(id: String) -> void:
	var it: Dictionary = Catalogo.item(id)
	if it.is_empty() or not tem(id):
		return
	equipado[it.cat] = id
	salvar()

func equipado_em(cat: String) -> String:
	return str(equipado.get(cat, Catalogo.padrao(cat)))

# ---------------------------------------------------------------- progresso
## Fim de partida: XP, ouro e XP do passe pela colocação, abates e tempo vivo.
func fim_de_partida(colocacao: int, abates: int, tempo: float, vitoria: bool, participantes := 50) -> Dictionary:
	# a colocação vale proporcionalmente ao tamanho da partida (10º de 100 = 5º de 50)
	var lugar := ceili(colocacao * 50.0 / maxi(participantes, 1)) if participantes > 50 else colocacao
	var ganho_xp := 120 + abates * 60 + int(tempo / 6.0) + (400 if vitoria else maxi(0, 50 - lugar) * 6)
	var ganho_ouro := 40 + abates * 25 + (250 if vitoria else maxi(0, 50 - lugar) * 3)
	stats.partidas += 1
	stats.abates += abates
	if vitoria:
		stats.vitorias += 1
	if stats.melhor == 0 or colocacao < stats.melhor:
		stats.melhor = colocacao
	ganhar_xp(ganho_xp)
	ouro += ganho_ouro
	ganhar_xp_passe(int(ganho_xp * 0.8))
	progresso_missao("partidas", 1)
	progresso_missao("abates", abates)
	if colocacao <= 10:
		progresso_missao("top10", 1)
	salvar()
	return {"xp": ganho_xp, "ouro": ganho_ouro}

func ganhar_xp(q: int) -> void:
	xp += q
	while xp >= XP_POR_NIVEL:
		xp -= XP_POR_NIVEL
		nivel += 1
		diamantes += 10

func ganhar_xp_passe(q: int) -> void:
	passe_xp += q
	while passe_xp >= XP_POR_NIVEL_PASSE and passe_nivel < NIVEIS_PASSE:
		passe_xp -= XP_POR_NIVEL_PASSE
		passe_nivel += 1

func progresso_missao(tipo: String, q: int) -> void:
	for m in Catalogo.MISSOES:
		if m.tipo == tipo:
			missoes[m.id] = mini(int(missoes.get(m.id, 0)) + q, m.meta)

func resgatar_missao(id: String) -> bool:
	for m in Catalogo.MISSOES:
		if m.id == id and int(missoes.get(id, 0)) >= m.meta and not missoes.has(id + "_ok"):
			missoes[id + "_ok"] = 1
			ganhar_xp_passe(m.xp)
			salvar()
			return true
	return false

## Resgata a recompensa do nível do passe (trilha "g" gratuita ou "e" elite).
func resgatar_passe(trilha: String, n: int) -> bool:
	var chave := "%s%d" % [trilha, n]
	if passe_resgatado.has(chave) or n > passe_nivel or (trilha == "e" and not passe_elite):
		return false
	var r: Dictionary = Catalogo.recompensa_passe(trilha, n)
	if r.is_empty():
		return false
	match r.tipo:
		"ouro": ouro += r.q
		"diamante": diamantes += r.q
		"item": possui[r.id] = true
	passe_resgatado[chave] = true
	salvar()
	return true

func ativar_elite() -> String:
	if passe_elite:
		return "O Passe Elite já está ativo."
	if diamantes < Catalogo.PRECO_ELITE:
		return "Diamantes insuficientes."
	diamantes -= Catalogo.PRECO_ELITE
	passe_elite = true
	salvar()
	return ""

func recompensas_disponiveis() -> int:
	var n := 0
	for i in range(1, passe_nivel + 1):
		for t in (["g", "e"] if passe_elite else ["g"]):
			if not passe_resgatado.has("%s%d" % [t, i]) and not Catalogo.recompensa_passe(t, i).is_empty():
				n += 1
	return n
