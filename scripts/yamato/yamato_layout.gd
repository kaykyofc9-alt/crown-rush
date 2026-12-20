class_name YamatoLayout
extends RefCounted
## Mapa Yamatō: dados de layout (costa, pontos de interesse, estradas, lago e rio).
## Tudo foi traçado sobre a imagem de referência (1536×1024 px; a área do mapa vai de
## ~45 a ~1085 px). px() converte pixel da imagem para metros no mundo:
## +X = leste, +Z = sul (norte da imagem = −Z).

const MPP := 3.6                       # metros por pixel da imagem
const CENTER_PX := Vector2(565, 515)   # pixel que vira a origem do mundo
const MAP_SIZE := 4000.0               # lado do quadrado do mundo (m)
const GRID := 1024                     # células do relevo por lado
const CELL := MAP_SIZE / GRID          # 3,90625 m
const CHUNK_CELLS := 64                # 64 células = 250 m por bloco
const CHUNK_SIZE := CELL * CHUNK_CELLS # 250 m
const CHUNKS := GRID / CHUNK_CELLS     # 16 × 16 blocos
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
	"fuji":      {"name": "Monte Fuji",        "px": Vector2(640, 150), "r": 0.0,   "blend": 0.0,  "h": -1.0},
	"aomori":    {"name": "Porto de Aomori",   "px": Vector2(248, 196), "r": 150.0, "blend": 70.0, "h": 3.0},
	"zen":       {"name": "Templo Zen",        "px": Vector2(915, 228), "r": 110.0, "blend": 120.0, "h": 40.0},
	"kamakura":  {"name": "Vila Kamakura",     "px": Vector2(350, 305), "r": 150.0, "blend": 130.0, "h": -1.0},
	"himeji":    {"name": "Castelo Himeji",    "px": Vector2(636, 385), "r": 175.0, "blend": 70.0, "h": 30.0},
	"onsen":     {"name": "Vila Onsen",        "px": Vector2(948, 470), "r": 150.0, "blend": 130.0, "h": -1.0},
	"sakura":    {"name": "Fazenda Sakura",    "px": Vector2(265, 548), "r": 190.0, "blend": 140.0, "h": -1.0},
	"santuario": {"name": "Santuário da Ilha", "px": Vector2(1022, 690), "r": 70.0, "blend": 60.0, "h": 14.0},
	"base":      {"name": "Base Costeira",     "px": Vector2(200, 760), "r": 160.0, "blend": 70.0, "h": 4.0},
	"kyoto":     {"name": "Cidade de Kyoto",   "px": Vector2(545, 790), "r": 260.0, "blend": 140.0, "h": -1.0},
	"tanaka":    {"name": "Fábrica Tanaka",    "px": Vector2(845, 800), "r": 190.0, "blend": 130.0, "h": -1.0},
}

## Monte Fuji (cone nevado ao norte).
const FUJI_PX := Vector2(640, 150)
const FUJI_RADIUS := 700.0
const FUJI_HEIGHT := 280.0
const SNOW_LINE := 118.0

## Lago central (elipse) com a ilhota do torii.
const LAKE_PX := Vector2(594, 592)
const LAKE_RX := 520.0
const LAKE_RZ := 245.0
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
	[[Vector2(256, 232), Vector2(320, 262), Vector2(380, 270), Vector2(452, 262)], 10.0, "asfalto"],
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
