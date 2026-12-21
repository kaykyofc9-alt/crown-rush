class_name Catalogo
extends RefCounted
## Catálogo de itens cosméticos, preços da loja, recompensas do passe e missões.
## Números de balanceamento da economia ficam todos aqui.

const RARIDADES := ["Comum", "Incomum", "Raro", "Épico", "Lendário", "Mítico"]
const COR_RARIDADE := [Color(0.55, 0.57, 0.6), Color(0.3, 0.72, 0.3), Color(0.2, 0.5, 0.95),
	Color(0.62, 0.3, 0.95), Color(0.95, 0.68, 0.15), Color(0.9, 0.2, 0.25)]
const CATEGORIAS := ["skins", "armas", "mochilas", "paraquedas", "pranchas", "emotes", "avatares", "bandeiras"]
const NOME_CAT := {"skins": "SKINS", "armas": "ARMAS", "mochilas": "MOCHILAS", "paraquedas": "PARAQUEDAS",
	"pranchas": "PRANCHAS", "emotes": "EMOTES", "avatares": "AVATARES", "bandeiras": "BANDEIRAS"}
const PRECO_ELITE := 950

## cor = cor principal do item (skin: tom da jaqueta; arma: brilho; paraquedas: tecido...).
const ITENS := [
	# skins do Ghost: troca o tom roxo da roupa
	{"id": "skin_ghost", "cat": "skins", "nome": "Ghost", "r": 3, "preco": 0, "moeda": "ouro", "cor": Color(0.42, 0.18, 0.62), "desc": "Estilo oficial do Crown Rush."},
	{"id": "skin_carmesim", "cat": "skins", "nome": "Ghost Carmesim", "r": 3, "preco": 1200, "moeda": "diamante", "cor": Color(0.75, 0.1, 0.15), "desc": "Vermelho de quem não recua."},
	{"id": "skin_artico", "cat": "skins", "nome": "Ghost Ártico", "r": 2, "preco": 6000, "moeda": "ouro", "cor": Color(0.35, 0.65, 0.95), "desc": "Frio na mira, gelo na zona."},
	{"id": "skin_jade", "cat": "skins", "nome": "Ghost Jade", "r": 2, "preco": 6000, "moeda": "ouro", "cor": Color(0.15, 0.62, 0.4), "desc": "Verde das florestas de Yamatō."},
	{"id": "skin_ouro", "cat": "skins", "nome": "Ghost Coroado", "r": 4, "preco": 1800, "moeda": "diamante", "cor": Color(0.92, 0.68, 0.15), "desc": "Para quem já levou a coroa."},
	{"id": "skin_sombra", "cat": "skins", "nome": "Ghost Sombra", "r": 1, "preco": 3000, "moeda": "ouro", "cor": Color(0.16, 0.16, 0.2), "desc": "Discreto entre as cerejeiras."},
	{"id": "skin_sakura", "cat": "skins", "nome": "Ghost Sakura", "r": 5, "preco": 2400, "moeda": "diamante", "cor": Color(0.95, 0.4, 0.7), "desc": "Edição da Temporada 1 — Yamatō."},
	# armas: cor do brilho das armas
	{"id": "arma_padrao", "cat": "armas", "nome": "Padrão", "r": 0, "preco": 0, "moeda": "ouro", "cor": Color(0.3, 0.85, 1.0), "desc": "Brilho de fábrica."},
	{"id": "arma_neon", "cat": "armas", "nome": "Neon Violeta", "r": 3, "preco": 999, "moeda": "diamante", "cor": Color(0.75, 0.3, 1.0), "desc": "Brilho roxo em todas as armas."},
	{"id": "arma_brasa", "cat": "armas", "nome": "Brasa", "r": 2, "preco": 5000, "moeda": "ouro", "cor": Color(1.0, 0.4, 0.1), "desc": "Laranja incandescente."},
	{"id": "arma_toxica", "cat": "armas", "nome": "Tóxica", "r": 1, "preco": 2500, "moeda": "ouro", "cor": Color(0.4, 1.0, 0.3), "desc": "Verde radioativo."},
	{"id": "arma_rubi", "cat": "armas", "nome": "Rubi", "r": 4, "preco": 1499, "moeda": "diamante", "cor": Color(1.0, 0.15, 0.25), "desc": "Vermelho lendário."},
	# mochilas (aparecem nas costas)
	{"id": "mochila_nenhuma", "cat": "mochilas", "nome": "Sem mochila", "r": 0, "preco": 0, "moeda": "ouro", "cor": Color(0.3, 0.3, 0.3), "desc": "Leve e rápido."},
	{"id": "mochila_tatica", "cat": "mochilas", "nome": "Tática", "r": 1, "preco": 2500, "moeda": "ouro", "cor": Color(0.25, 0.28, 0.2), "desc": "Lona militar com alças."},
	{"id": "mochila_samurai", "cat": "mochilas", "nome": "Estandarte Samurai", "r": 4, "preco": 899, "moeda": "diamante", "cor": Color(0.8, 0.1, 0.12), "desc": "Bandeira nas costas."},
	# paraquedas (tecido do velame)
	{"id": "para_padrao", "cat": "paraquedas", "nome": "Padrão", "r": 0, "preco": 0, "moeda": "ouro", "cor": Color(1.0, 0.55, 0.2), "desc": "Confiável."},
	{"id": "para_sakura", "cat": "paraquedas", "nome": "Pétala", "r": 3, "preco": 699, "moeda": "diamante", "cor": Color(1.0, 0.45, 0.75), "desc": "Cai como uma flor de cerejeira."},
	{"id": "para_noite", "cat": "paraquedas", "nome": "Noite", "r": 2, "preco": 4000, "moeda": "ouro", "cor": Color(0.2, 0.2, 0.45), "desc": "Some no céu escuro."},
	{"id": "para_fenix", "cat": "paraquedas", "nome": "Fênix", "r": 4, "preco": 899, "moeda": "diamante", "cor": Color(1.0, 0.25, 0.1), "desc": "Asas de fogo."},
	# pranchas (sob os pés na queda livre)
	{"id": "prancha_nenhuma", "cat": "pranchas", "nome": "Sem prancha", "r": 0, "preco": 0, "moeda": "ouro", "cor": Color(0.3, 0.3, 0.3), "desc": "Queda livre clássica."},
	{"id": "prancha_onda", "cat": "pranchas", "nome": "Onda", "r": 2, "preco": 4500, "moeda": "ouro", "cor": Color(0.2, 0.7, 1.0), "desc": "Surfe nas nuvens."},
	{"id": "prancha_dragao", "cat": "pranchas", "nome": "Dragão", "r": 4, "preco": 1299, "moeda": "diamante", "cor": Color(0.85, 0.15, 0.1), "desc": "Escamas vermelhas."},
	# emotes (lobby)
	{"id": "emote_acenar", "cat": "emotes", "nome": "Acenar", "r": 0, "preco": 0, "moeda": "ouro", "cor": Color(0.8, 0.8, 0.8), "desc": "Oi!"},
	{"id": "emote_vitoria", "cat": "emotes", "nome": "Vitória", "r": 2, "preco": 399, "moeda": "diamante", "cor": Color(1.0, 0.8, 0.2), "desc": "Braços para o alto."},
	{"id": "emote_saudacao", "cat": "emotes", "nome": "Saudação", "r": 1, "preco": 2000, "moeda": "ouro", "cor": Color(0.5, 0.7, 1.0), "desc": "Respeito ao adversário."},
	{"id": "emote_danca", "cat": "emotes", "nome": "Passinho", "r": 3, "preco": 399, "moeda": "diamante", "cor": Color(0.8, 0.4, 1.0), "desc": "Dança de comemoração."},
	# avatares (moldura do perfil)
	{"id": "avatar_padrao", "cat": "avatares", "nome": "Padrão", "r": 0, "preco": 0, "moeda": "ouro", "cor": Color(0.6, 0.6, 0.65), "desc": "Moldura simples."},
	{"id": "avatar_neon", "cat": "avatares", "nome": "Neon", "r": 2, "preco": 1500, "moeda": "ouro", "cor": Color(0.6, 0.3, 1.0), "desc": "Moldura roxa."},
	{"id": "avatar_coroa", "cat": "avatares", "nome": "Coroa", "r": 4, "preco": 499, "moeda": "diamante", "cor": Color(1.0, 0.75, 0.15), "desc": "Moldura dourada."},
	# bandeiras (fundo do cartão de perfil)
	{"id": "bandeira_padrao", "cat": "bandeiras", "nome": "Padrão", "r": 0, "preco": 0, "moeda": "ouro", "cor": Color(0.35, 0.2, 0.6), "desc": "Roxo Crown Rush."},
	{"id": "bandeira_sakura", "cat": "bandeiras", "nome": "Sakura", "r": 2, "preco": 1500, "moeda": "ouro", "cor": Color(0.9, 0.35, 0.6), "desc": "Rosa das cerejeiras."},
	{"id": "bandeira_samurai", "cat": "bandeiras", "nome": "Samurai", "r": 3, "preco": 299, "moeda": "diamante", "cor": Color(0.75, 0.12, 0.12), "desc": "Vermelho do clã."},
]

## Pacotes: conjunto de itens com desconto.
const PACOTES := [
	{"id": "pac_sakura", "nome": "PACOTE SAKURA", "sub": "CONJUNTO MÍTICO", "itens": ["skin_sakura", "para_sakura", "bandeira_sakura"], "preco": 2900, "moeda": "diamante", "cor": Color(0.95, 0.4, 0.7)},
	{"id": "pac_samurai", "nome": "PACOTE SAMURAI", "sub": "CONJUNTO LENDÁRIO", "itens": ["skin_carmesim", "mochila_samurai", "bandeira_samurai", "arma_rubi"], "preco": 3200, "moeda": "diamante", "cor": Color(0.8, 0.12, 0.15)},
	{"id": "pac_gelo", "nome": "PACOTE GELO", "sub": "CONJUNTO RARO", "itens": ["skin_artico", "prancha_onda", "para_noite"], "preco": 11000, "moeda": "ouro", "cor": Color(0.35, 0.65, 0.95)},
]

## Troca de diamantes por ouro (não existe compra com dinheiro real).
const TROCAS := [
	{"id": "troca_1", "diamantes": 100, "ouro": 5000},
	{"id": "troca_2", "diamantes": 450, "ouro": 25000},
	{"id": "troca_3", "diamantes": 850, "ouro": 50000},
]

const MISSOES := [
	{"id": "d_partidas", "nome": "Jogue 3 partidas", "tipo": "partidas", "meta": 3, "xp": 300, "freq": "Diária"},
	{"id": "d_abates", "nome": "Elimine 5 oponentes", "tipo": "abates", "meta": 5, "xp": 400, "freq": "Diária"},
	{"id": "s_top10", "nome": "Fique no Top 10 cinco vezes", "tipo": "top10", "meta": 5, "xp": 1200, "freq": "Semanal"},
	{"id": "s_abates", "nome": "Elimine 40 oponentes", "tipo": "abates", "meta": 40, "xp": 1500, "freq": "Semanal"},
]

static func item(id: String) -> Dictionary:
	for it in ITENS:
		if it.id == id:
			return it
	return {}

static func da_categoria(cat: String) -> Array:
	return ITENS.filter(func(it: Dictionary) -> bool: return it.cat == cat)

static func padrao(cat: String) -> String:
	for it in ITENS:
		if it.cat == cat and it.preco == 0:
			return it.id
	return ""

static func cor_item(id: String) -> Color:
	var it: Dictionary = item(id)
	return it.cor if not it.is_empty() else Color.WHITE

## Recompensa de cada nível do passe: trilha "g" (gratuita) ou "e" (elite).
static func recompensa_passe(trilha: String, n: int) -> Dictionary:
	if trilha == "g":
		if n % 5 == 0:
			return {"tipo": "diamante", "q": 50, "nome": "50 diamantes"}
		if n % 2 == 0:
			return {"tipo": "ouro", "q": 300, "nome": "300 de ouro"}
		return {}
	var especiais := {3: "emote_saudacao", 6: "para_noite", 10: "skin_jade", 14: "mochila_tatica", 18: "arma_brasa", 22: "avatar_neon", 26: "prancha_onda", 30: "skin_ouro"}
	if especiais.has(n):
		var it: Dictionary = item(especiais[n])
		return {"tipo": "item", "id": it.id, "nome": it.nome}
	if n % 2 == 1:
		return {"tipo": "diamante", "q": 100, "nome": "100 diamantes"}
	return {"tipo": "ouro", "q": 600, "nome": "600 de ouro"}
