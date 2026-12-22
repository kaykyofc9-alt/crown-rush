class_name DestruicaoDados
## Balanceamento da destruição (vida das peças, dano de picareta/balas, ponto fraco).
## Todos os números do sistema de destruição ficam aqui.

## Construção (paredes/rampas/pisos) desligada por enquanto: some botões, tecla B, HUD de
## materiais e os bots param de construir e de coletar material. true religa tudo.
const CONSTRUCAO_ATIVA := false

## Vida base por material (DestructiblePiece.MaterialType: MADEIRA, PEDRA, METAL).
const HP_MATERIAL := [150.0, 300.0, 450.0]
## Multiplicador de vida por forma (BLOCO, PAREDE, PISO, RAMPA, PILAR).
const MULT_FORMA := [1.4, 1.0, 1.0, 1.0, 0.8]
## Dano da picareta nas peças = dano da arma × isto (o ponto fraco dobra).
const MULT_PICARETA := 1.0
## Balas também quebram peças (fração do dano da arma).
const MULT_BALA := 0.6
## Raio (m) em volta do marcador que conta como ponto fraco — generoso para o celular.
const RAIO_PONTO_FRACO := 0.45
## Distância do novo ponto fraco em relação ao golpe anterior (m).
const PONTO_FRACO_MIN := 0.5   # maior que o raio: bater no mesmo lugar não conta
const PONTO_FRACO_MAX := 0.85
## Intervalo entre as peças no desmoronamento em cadeia (s).
const ATRASO_DOMINO := 0.05
## Limite de peças visitadas por busca (BFS). Acima disso considera "apoiado" (nunca trava).
const MAX_VISITAS_BFS := 4096
## Torres de vigia de madeira espalhadas pelo mapa.
const TORRES_NO_MAPA := 8

# ---------------------------------------------------------------- materiais e construção
## Material ganho por golpe de picareta (índice = MaterialType: MADEIRA, PEDRA, METAL).
const MATERIAL_POR_GOLPE := [7, 6, 5]
## Dano da picareta em pessoas (no cenário vale o dano da arma, 55). Vida 100: 5 golpes.
const DANO_PICARETA_ATOR := 20.0
## Bônus ao derrubar o objeto inteiro.
const MATERIAL_AO_DESTRUIR := [20, 15, 12]
## Máximo de cada material no inventário.
const MATERIAL_MAX := 500
## Custo de cada peça construída (qualquer material).
const CUSTO_PECA := 10
## Tempo (s) para a peça construída chegar à vida máxima (madeira rápida, metal lento).
const TEMPO_CONSTRUCAO := [1.0, 1.8, 2.6]
## Vida inicial da peça recém-colocada (fração da máxima).
const VIDA_INICIAL := 0.35
## Intervalo mínimo entre duas peças do mesmo construtor (s).
const INTERVALO_CONSTRUCAO := 0.22
## Limite de peças construídas no mapa (celular): acima disso, as mais antigas somem.
const MAX_PECAS_CONSTRUIDAS := 260
