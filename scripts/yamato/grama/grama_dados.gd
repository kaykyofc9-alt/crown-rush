extends RefCounted
## Números de balanceamento da grama (densidade, alcance, LOD, perfis por bioma).
## Tudo o que se ajusta depois de testar fica aqui, não espalhado no código.

enum { CURTA, MEDIA, ALTA, FLORES, SUSUKI, LARGA }
const NOMES := ["curta", "media", "alta", "flores", "susuki", "larga"]

## Lado do chunk de grama (m). 40 m: medido entre 32 e 64 (ver docs/grama.md).
const CHUNK := 40.0
## Chunks novos montados por quadro (o cálculo roda em thread; aqui só o envio à GPU).
const MONTAR_POR_QUADRO := 1

## Por qualidade (Baixo, Médio, Alto, Ultra).
const DENSIDADE := [0.25, 0.5, 0.75, 1.0]
const RAIO := [30.0, 55.0, 90.0, 130.0]
## Fração do raio até onde vai o LOD 0 (tufo completo). Depois: LOD 1 (malha simples).
const LOD0_FRAC := [0.0, 0.4, 0.42, 0.45]
## Instâncias mantidas no LOD 1 (fração das do LOD 0).
const LOD1_DENS := 0.4
## Depois desta fração do raio: LOD 2 (mesma malha simples, bem menos tufos).
const LOD2_FRAC := 0.7
const LOD2_DENS := 0.18
const VENTO := [0.0, 0.6, 1.0, 1.0]
const INTERACAO := [false, false, true, true]

## Qualidade adaptativa: FPS alvo e janelas (s) para baixar/subir, passo e piso do fator.
const ADAPT_BAIXA_S := 4.0
const ADAPT_SOBE_S := 12.0
const ADAPT_PASSO := 0.15
const ADAPT_MIN := 0.45

## Tufos por m² (qualidade 100%) por bioma: [CURTA, MEDIA, ALTA, FLORES, SUSUKI, LARGA].
## Índices de bioma = L.B_* (Planície, Neve, Deserto, Floresta, Pântano, Místico, Vulcão, Flores).
const PERFIL := [
	[1.76, 1.344, 0.16, 0.112, 0.0, 0.0],   # Planície
	[0.8, 0.256, 0.0, 0.0, 0.0, 0.0],      # Neve (congelada, esparsa)
	[0.384, 0.192, 0.064, 0.0, 0.0, 0.0],     # Deserto (seca, esparsa)
	[0.96, 1.44, 0.32, 0.0, 0.0, 0.448],    # Floresta (tropical, folhas largas)
	[0.64, 1.12, 0.512, 0.0, 0.0, 0.32],    # Pântano
	[1.12, 1.28, 0.16, 0.16, 0.0, 0.0],    # Bosque Místico
	[0.192, 0.064, 0.0, 0.0, 0.0, 0.0],      # Vulcão (queimada, rara)
	[1.28, 1.28, 0.128, 0.704, 0.0, 0.0],    # Campos Floridos
]
## Capim susuki em volta dos templos/vilas japonesas (anel de POI), tufos por m².
const SUSUKI_POIS := ["santuario", "zen", "himeji", "onsen", "sakura"]
const SUSUKI_DENS := 0.25
const SUSUKI_ANEL := Vector2(8.0, 55.0)   # de r+8 a r+55 m da borda do POI

## Altura de cada tipo (m): [mín, máx] (escala da instância sobre a malha de 1 m de referência).
const ESCALA := [Vector2(0.75, 1.2), Vector2(0.8, 1.25), Vector2(0.85, 1.3), Vector2(0.85, 1.15), Vector2(0.8, 1.2), Vector2(0.8, 1.2)]
