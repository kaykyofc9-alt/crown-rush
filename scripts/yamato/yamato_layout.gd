class_name YamatoLayout
extends RefCounted
## Mapa Yamatō: dados de layout (costa, pontos de interesse, estradas, lago e rio).
## Tudo foi traçado sobre a imagem de referência (1536×1024 px; a área do mapa vai de
## ~45 a ~1085 px). px() converte pixel da imagem para metros no mundo:
## +X = leste, +Z = sul (norte da imagem = −Z).

const MPP := 2.6                       # metros por pixel da imagem (mapa compacto)
const CENTER_PX := Vector2(565, 515)   # pixel que vira a origem do mundo
const MAP_SIZE := 3000.0               # lado do quadrado do mundo (m)
const GRID := 768                      # células do relevo por lado
const CELL := MAP_SIZE / GRID          # 3,90625 m
const CHUNK_CELLS := 64                # 64 células = 250 m por bloco
const CHUNK_SIZE := CELL * CHUNK_CELLS # 250 m
const CHUNKS := GRID / CHUNK_CELLS     # 12 × 12 blocos
const SEA_LEVEL := 0.0
const LAKE_LEVEL := 4.0

static func px(p: Vector2) -> Vector2:
	return (p - CENTER_PX) * MPP

## Contorno da ilha principal (px), sentido horário a partir do norte.
const COAST_PX := [
	Vector2(470, 92), Vector2(540, 58), Vector2(600, 44), Vector2(660, 48), Vector2(725, 58),
	Vector2(795, 74), Vector2(852, 100), Vector2(895, 128), Vector2(940, 152), Vector2(985, 185),
	Vector2(1012, 232), Vector2(1028, 282), Vector2(1052, 332), Vector2(1064, 382), Vector2(1052, 432),
	Vector2(1074, 482), Vector2(1066, 540), Vector2(1036, 580), Vector2(992, 600), Vector2(958, 628),
	Vector2(946, 668), Vector2(932, 708), Vector2(952, 762), Vector2(978, 818), Vector2(958, 878),
	Vector2(918, 918), Vector2(858, 940), Vector2(798, 932), Vector2(742, 950), Vector2(682, 924),
	Vector2(622, 960), Vector2(560, 950), Vector2(500, 974), Vector2(440, 960), Vector2(380, 978),
	Vector2(322, 932), Vector2(270, 902), Vector2(220, 884), Vector2(170, 862), Vector2(132, 830),
	Vector2(112, 790), Vector2(130, 742), Vector2(110, 700), Vector2(140, 652), Vector2(168, 620),
	Vector2(148, 580), Vector2(110, 540), Vector2(100, 490), Vector2(88, 440), Vector2(80, 392),
	Vector2(100, 342), Vector2(130, 302), Vector2(120, 252), Vector2(142, 200), Vector2(190, 150),
	Vector2(250, 122), Vector2(320, 110), Vector2(382, 110), Vector2(432, 100),
]

## Ilhotas: [centro px, raio px, altura m]. A primeira é o Santuário da Ilha.
const ISLETS := [
	[Vector2(1022, 690), 58.0, 14.0],
	[Vector2(432, 80), 16.0, 9.0], [Vector2(112, 226), 14.0, 8.0], [Vector2(1082, 392), 15.0, 9.0],
	[Vector2(140, 918), 22.0, 10.0], [Vector2(996, 930), 18.0, 8.0], [Vector2(72, 740), 13.0, 7.0],
	[Vector2(272, 86), 15.0, 8.0], [Vector2(1086, 210), 12.0, 7.0], [Vector2(48, 590), 10.0, 6.0],
]

## Pontos de interesse. "h": altura do platô (−1 = usa o relevo natural no centro).
## "r": raio aplainado (m). "blend": faixa de transição (m).
const POIS := {
	"fuji":      {"name": "Monte Fuji",        "px": Vector2(640, 150), "r": 0.0, "blend": 0.0,  "h": -1.0},
	"aomori":    {"name": "Porto de Aomori",   "px": Vector2(248, 196), "r": 150.0, "blend": 52.5, "h": 3.0},
	"zen":       {"name": "Templo Zen",        "px": Vector2(915, 228), "r": 110.0, "blend": 90.0, "h": 40.0},
	"kamakura":  {"name": "Vila Kamakura",     "px": Vector2(350, 305), "r": 150.0, "blend": 97.5, "h": -1.0},
	"himeji":    {"name": "Castelo Himeji",    "px": Vector2(636, 385), "r": 175.1, "blend": 52.5, "h": 30.0},
	"onsen":     {"name": "Vila Onsen",        "px": Vector2(948, 470), "r": 150.0, "blend": 97.5, "h": -1.0},
	"sakura":    {"name": "Fazenda Sakura",    "px": Vector2(265, 548), "r": 190.0, "blend": 105.0, "h": -1.0},
	"santuario": {"name": "Santuário da Ilha", "px": Vector2(1022, 690), "r": 70.0, "blend": 45.0, "h": 14.0},
	"base":      {"name": "Base Costeira",     "px": Vector2(200, 760), "r": 160.0, "blend": 52.5, "h": 4.0},
	"kyoto":     {"name": "Cidade de Kyoto",   "px": Vector2(545, 790), "r": 260.0, "blend": 105.0, "h": -1.0},
	"tanaka":    {"name": "Fábrica Tanaka",    "px": Vector2(845, 800), "r": 190.0, "blend": 97.5, "h": -1.0},
	# vilas dos biomas
	"geada":     {"name": "Vila Geada",        "px": Vector2(470, 215), "r": 115.1, "blend": 67.5, "h": -1.0},
	"oasis":     {"name": "Oásis Dourado",     "px": Vector2(735, 872), "r": 110.0, "blend": 60.0, "h": -1.0},
	"palafitas": {"name": "Palafitas do Brejo", "px": Vector2(300, 820), "r": 100.0, "blend": 52.5, "h": -1.0},
	"lumen":     {"name": "Vila Lúmen",        "px": Vector2(965, 345), "r": 110.0, "blend": 60.0, "h": -1.0},
	"bosque":    {"name": "Vila do Bosque",    "px": Vector2(170, 430), "r": 110.0, "blend": 60.0, "h": -1.0},
	"girassol":  {"name": "Sítio Girassol",    "px": Vector2(470, 500), "r": 100.0, "blend": 52.5, "h": -1.0},
	# bairro urbano central (platô retangular próprio: ver BAIRRO_*; "forma" pula o carimbo redondo)
	"hanami":    {"name": "Bairro Hanami",     "px": Vector2(588, 482), "r": 150.0, "blend": 30.0, "h": 30.0, "forma": "bairro"},
}

## Bairros da expansão (construir_expansao.gd): nome, centro (m, X e Z) e raio. Só para o mapa e o
## nome da região no HUD; quem escolhe onde pousar continua usando os POIS.
const DISTRITOS := [
	["Crow Airport", Vector2(-636, 480), 165.0], ["Crow Arena", Vector2(698, -426), 85.0], ["Fazenda Esmeralda", Vector2(-450, 450), 80.0],
	["Iron Industries", Vector2(-252, -476), 80.0], ["Crow Shopping", Vector2(486, -450), 75.0], ["Porto Dourado", Vector2(412, -24), 60.0],
	["Rush Park", Vector2(-610, -286), 70.0], ["Academia Central", Vector2(410, 568), 70.0], ["Complexo Ômega", Vector2(-806, -214), 55.0],
	["Neo Crow City", Vector2(-346, -230), 70.0], ["Sunset Hills", Vector2(-556, -130), 65.0], ["Vila Tropical", Vector2(-770, -394), 60.0],
	["Frost Village", Vector2(-66, -426), 50.0], ["Dust Town", Vector2(244, 900), 52.0]]

## Bairro Hanami: platô plano entre o Castelo Himeji e o lago (metros do mundo).
const BAIRRO_RECT := Rect2(-150.0, -158.0, 420.0, 143.0)
const BAIRRO_Y := 30.0
const BAIRRO_BLEND := 30.0

## 0..1: quanto o ponto está dentro do platô do bairro (1 = miolo, 0 = fora da faixa de transição).
static func peso_bairro(x: float, z: float, blend := BAIRRO_BLEND) -> float:
	var r := BAIRRO_RECT
	var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
	return 1.0 - smoothstep(0.0, blend, sqrt(dx * dx + dz * dz))

static func no_bairro(x: float, z: float, margem := 0.0) -> bool:
	return BAIRRO_RECT.grow(margem).has_point(Vector2(x, z))

## Monte Fuji (cone nevado ao norte).
const FUJI_PX := Vector2(640, 150)
const FUJI_RADIUS := 520.0
const FUJI_HEIGHT := 235.0
const SNOW_LINE := 100.0

## Lago central (elipse) com a ilhota do torii.
const LAKE_PX := Vector2(594, 592)
const LAKE_RX := 375.0
const LAKE_RZ := 178.0
const TORII_ISLET_PX := Vector2(598, 600)

## Rio principal (estreito): vem do leste, passa entre o castelo e a Vila Onsen e cai no lago.
const RIVER_PX := [Vector2(880, 410), Vector2(838, 440), Vector2(806, 482), Vector2(784, 520),
	Vector2(760, 548), Vector2(726, 572)]
const RIVER_WIDTH := 26.0
const RIVER_TOP_LEVEL := 13.0

## Estradas: [pontos px, largura m, tipo]. "asfalto" ou "terra".
const ROADS := [
	# Anel central em volta do castelo e do lago.
	[[Vector2(452, 262), Vector2(560, 236), Vector2(690, 236), Vector2(780, 278), Vector2(808, 372),
		Vector2(790, 470), Vector2(812, 560), Vector2(818, 642), Vector2(760, 700), Vector2(640, 694),
		Vector2(530, 694), Vector2(432, 664), Vector2(386, 566), Vector2(384, 452), Vector2(412, 340),
		Vector2(452, 262)], 11.0, "asfalto"],
	# Volta do Fuji.
	[[Vector2(452, 262), Vector2(480, 172), Vector2(540, 100), Vector2(640, 72), Vector2(746, 86),
		Vector2(826, 142), Vector2(846, 222), Vector2(780, 278)], 9.0, "asfalto"],
	# Porto de Aomori → Kamakura → anel.
	[[Vector2(256, 232), Vector2(318, 250), Vector2(392, 238), Vector2(452, 262)], 10.0, "asfalto"],
	# Costa oeste: Porto → Fazenda → Base Costeira.
	[[Vector2(256, 232), Vector2(200, 330), Vector2(170, 440), Vector2(212, 520), Vector2(250, 610),
		Vector2(228, 700), Vector2(206, 740)], 9.0, "asfalto"],
	# Fazenda → anel.
	[[Vector2(300, 548), Vector2(386, 540)], 8.0, "terra"],
	# Anel → Cidade de Kyoto → Fábrica.
	[[Vector2(432, 664), Vector2(452, 742), Vector2(520, 790), Vector2(640, 800), Vector2(760, 790),
		Vector2(842, 804)], 11.0, "asfalto"],
	# Kyoto → Base Costeira.
	[[Vector2(452, 742), Vector2(340, 790), Vector2(262, 780), Vector2(206, 740)], 10.0, "asfalto"],
	# Anel → Vila Onsen.
	[[Vector2(790, 470), Vector2(870, 486), Vector2(938, 476)], 9.0, "asfalto"],
	# Anel → Templo Zen (sobe o morro).
	[[Vector2(808, 300), Vector2(860, 258), Vector2(912, 244)], 8.0, "terra"],
	# Anel → Fábrica (leste).
	[[Vector2(818, 642), Vector2(850, 720), Vector2(842, 804)], 10.0, "asfalto"],
	# Fábrica → ponte do Santuário.
	[[Vector2(900, 760), Vector2(930, 712), Vector2(948, 690)], 7.0, "terra"],
	# Anel → píer do lago (sul do castelo).
	[[Vector2(560, 694), Vector2(570, 650)], 6.0, "terra"],
	# Castelo → anel norte.
	[[Vector2(636, 340), Vector2(640, 236)], 9.0, "asfalto"],
	# Castelo → anel leste (ponte sobre o rio).
	[[Vector2(700, 400), Vector2(790, 410)], 8.0, "asfalto"],
	# Bairro Hanami → anel oeste e → anel leste (começam na borda do platô do bairro).
	[[Vector2(507.3, 481.0), Vector2(470, 474), Vector2(430, 470), Vector2(386, 470)], 11.0, "asfalto", "bairro"],
	[[Vector2(668.8, 480.0), Vector2(720, 474), Vector2(760, 468), Vector2(796, 470)], 11.0, "asfalto", "bairro"],
]

## Ponte longa até o Santuário da Ilha (px).
const SHRINE_BRIDGE_PX := [Vector2(948, 690), Vector2(968, 690)]

static func coast_points_m() -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in COAST_PX:
		out.append(px(p))
	return out

static func poi_position(id: String) -> Vector2:
	return px(POIS[id].px)

static func poi_names() -> Dictionary:
	var out := {}
	for id in POIS:
		out[id] = POIS[id].name
	return out

# ================================================================ biomas
## Tipos de bioma (índice nas tabelas abaixo). Planície = o que sobra.
enum { B_PLANICIE, B_NEVE, B_DESERTO, B_FLORESTA, B_PANTANO, B_MISTICO, B_VULCAO, B_FLORES }
const NOMES_BIOMA := ["Planície", "Neve", "Deserto", "Floresta", "Pântano", "Bosque Místico", "Vulcão", "Campos Floridos"]

## Regiões: [tipo, centro px, raio m]. A borda é ondulada por ruído (sem linhas retas) e a
## transição é larga (grama amarelando antes do deserto, geada antes da neve).
const REGIOES_BIOMA := [
	[B_NEVE, Vector2(625, 125), 662.4],
	[B_DESERTO, Vector2(790, 875), 460.8],
	[B_FLORESTA, Vector2(178, 400), 403.2],
	[B_PANTANO, Vector2(360, 860), 309.6],
	[B_MISTICO, Vector2(990, 320), 302.4],
	[B_VULCAO, Vector2(985, 555), 216.0],
	[B_FLORES, Vector2(300, 610), 309.6],
]

## Cor do chão por bioma (rgb) e força da troca da grama (a). Planície: grama padrão.
const COR_CHAO := [Color(0, 0, 0, 0), Color(0.80, 0.88, 0.86, 0.85), Color(0.95, 0.73, 0.42, 1.0),
	Color(0.17, 0.42, 0.15, 0.8), Color(0.32, 0.40, 0.19, 0.9), Color(0.60, 0.50, 0.80, 0.72),
	Color(0.27, 0.22, 0.21, 1.0), Color(0.55, 0.80, 0.30, 0.6)]
## Tinta da rocha por bioma (rgb) e força (a).
const COR_ROCHA := [Color(0, 0, 0, 0), Color(0.62, 0.68, 0.78, 0.5), Color(0.86, 0.47, 0.30, 0.85),
	Color(0.40, 0.50, 0.32, 0.45), Color(0.42, 0.44, 0.32, 0.5), Color(0.50, 0.40, 0.68, 0.7),
	Color(0.45, 0.20, 0.14, 0.9), Color(0, 0, 0, 0)]

## Mesas do deserto (cânions): [centro px, raio m, altura m].
const MESAS := [[Vector2(705, 885), 49.6, 34.0], [Vector2(805, 895), 36.8, 46.0], [Vector2(878, 862), 30.4, 28.0],
	[Vector2(660, 915), 27.2, 22.0], [Vector2(752, 935), 24.0, 26.0]]
## Vulcão: centro px, raio da base (m), altura (m), raio da cratera (m).
const VULCAO_PX := Vector2(985, 555)
const VULCAO := Vector4(0, 205.0, 82.0, 30.0)
## Lagos congelados (escorregam): [centro px, raio m].
const LAGOS_GELO := [[Vector2(520, 192), 41.6], [Vector2(776, 108), 36.8], [Vector2(418, 160), 32.0]]
## Brejo: centro px, raio m da área alagada; nível da água rasa.
const BREJO_PX := Vector2(360, 860)
const BREJO_RAIO := 140.0
const BREJO_NIVEL := 3.3

static var _ruido_bioma: FastNoiseLite

## Pesos dos biomas no ponto (soma 1).
static func pesos_bioma(x: float, z: float) -> PackedFloat32Array:
	if _ruido_bioma == null:
		_ruido_bioma = FastNoiseLite.new()
		_ruido_bioma.seed = 4242
		_ruido_bioma.frequency = 1.0 / 280.0
		_ruido_bioma.fractal_octaves = 3
	var w := PackedFloat32Array()
	w.resize(8)
	var soma := 0.0
	for r in REGIOES_BIOMA:
		var c := px(r[1])
		var d := Vector2(x, z).distance_to(c) / float(r[2]) + _ruido_bioma.get_noise_2d(x, z) * 0.3
		var v := 1.0 - smoothstep(0.62, 1.05, d)
		if v > 0.0:
			w[r[0]] = maxf(w[r[0]], v)
			soma += v
	if soma > 1.0:
		for i in 8:
			w[i] /= soma
		soma = 1.0
	w[B_PLANICIE] = 1.0 - soma
	return w

static func bioma_dominante(x: float, z: float) -> int:
	var w := pesos_bioma(x, z)
	var b := 0
	for i in 8:
		if w[i] > w[b]:
			b = i
	return b

## Marcos gigantes (indestrutíveis): sakuras colossais torcidas e formações de pedra.
const SAKURAS_COLOSSAIS := [Vector2(455, 350), Vector2(700, 520), Vector2(300, 470), Vector2(330, 650),
	Vector2(500, 700), Vector2(880, 560), Vector2(720, 320), Vector2(420, 240), Vector2(930, 330), Vector2(340, 500)]
const ROCHAS_COLOSSAIS := [[Vector2(690, 840), 1.2], [Vector2(850, 900), 1.0], [Vector2(585, 240), 1.1],
	[Vector2(870, 170), 1.0], [Vector2(488, 440), 0.9], [Vector2(760, 640), 0.8], [Vector2(985, 270), 1.0],
	[Vector2(230, 330), 1.0], [Vector2(430, 905), 0.9], [Vector2(935, 600), 0.8], [Vector2(300, 660), 0.9]]

## Metade da largura da superfície do rio (as beiras ficam enterradas na margem).
const RIO_MEIA := RIVER_WIDTH * 0.5 + 3.0

## Eixo do rio já suavizado e a altura da água em cada ponto: [PackedVector2Array,
## PackedFloat32Array]. A malha (gerar_malhas.gd) e as regras (WaterBody) usam o mesmo.
static func eixo_rio() -> Array:
	var linha := PackedVector2Array()
	for p in RIVER_PX:
		linha.append(px(p))
	for k in 3:
		var nova := PackedVector2Array([linha[0]])
		for i in linha.size() - 1:
			nova.append(linha[i].lerp(linha[i + 1], 0.25))
			nova.append(linha[i].lerp(linha[i + 1], 0.75))
		nova.append(linha[-1])
		linha = nova
	var total := 0.0
	for i in linha.size() - 1:
		total += linha[i].distance_to(linha[i + 1])
	var niveis := PackedFloat32Array()
	var acc := 0.0
	for i in linha.size():
		niveis.append(lerpf(RIVER_TOP_LEVEL, LAKE_LEVEL, acc / total) - 0.25)
		if i < linha.size() - 1:
			acc += linha[i].distance_to(linha[i + 1])
	return [linha, niveis]
