# Expansão do mapa: auditoria, masterplan e casa piloto

Ponto de restauração: tag git `checkpoint-antes-expansao` (antes de qualquer mudança da expansão).
Regra seguida: o mapa não foi aumentado nem reconstruído. Nada foi regerado: a casa piloto
entra como mais um registro em `construcoes.dat["locais"]`, num lote livre achado por ferramenta.

## 1. Auditoria (estado atual)

| Item | Valor medido |
|---|---|
| Ilha Yamatō | 3000 × 3000 m de mapa, relevo 769 × 769 vértices (3,9 m) |
| POIs nomeados | 18 (11 principais + 6 vilas de bioma + Monte Fuji) + Bairro Central (420 × 143 m) |
| Construções exploráveis | 11 locais em `construcoes.dat` (biblioteca, escola, castelo e 8 urbanas: hospital, hotel, delegacia, bombeiros, prefeitura, 2 residenciais, arranha-céu) |
| Ladrilhos de construção | 577 arquivos (n_/f_ de 125 m), colisão por malha em `colisao/` |
| Pisos rentes ao chão (ruas, calçadas, pisos) | 178 mil triângulos, 2,8% da área do mapa (máscara da grama) |
| Kit modular existente | `scripts/buildings/`: kit_construcao (paredes, lajes, escadas, telhados, japonês), modulos (paleta, alturas H = 3,6 m, ESP = 0,22 m), mobília urbana, rotas AStar3D por prédio para os bots |
| Desempenho (PC de teste, smoke q1 touch 150 s) | 7978–8601 quadros, mínimo 34–43 FPS nos picos de combate/morte, 120–460 draw calls, ~290 MB RAM |

Medidas de celular não foram feitas nesta rodada (o APK só é gerado quando pedido).

### Espaço livre
A ilha já está ocupada por POIs, vilas, estradas e vegetação. Não há área vazia do tamanho
de um bairro inteiro sem derrubar mata nativa ou mexer em POIs existentes. Existe espaço para
lotes isolados (casas, pequenos comércios) ao longo das estradas, nas planícies (a ferramenta
`tools/yamato/adicionar_casa_piloto.gd` encontra esses lotes automaticamente: plano, sem
árvore, sem estrada/construção, perto de uma estrada).

## 2. Masterplan (sem aumentar o mapa)

Cada bairro/POI pedido vira um distrito DENTRO de uma região existente de tema parecido,
reaproveitando o relevo, as estradas e o bioma que já combinam com ele:

| Pedido | Onde entra | Situação |
|---|---|---|
| Sunset Hills (subúrbio) | planícies do oeste, lotes ao longo das estradas | **casa piloto feita** (seção 3); próximas casas pela mesma ferramenta |
| Neo Crow City | Bairro Central (já tem prédios urbanos exploráveis) | adiado: só ampliar interiores existentes |
| Vila Tropical | Vila do Bosque / Palafitas do Brejo (floresta e pântano) | adiado |
| Porto Dourado | Porto de Aomori | adiado |
| Frost Village | Vila Geada (bioma de neve) | adiado |
| Dust Town | Oásis Dourado (bioma do deserto) | adiado |
| Iron Industries | Fábrica Tanaka | adiado |
| Crow Shopping | Cidade de Kyoto (eixo comercial) | adiado |
| Academia Central | Escola de Kyoto (piloto já existe) | parcialmente atendido |
| Crow Airport | Base Costeira (área plana e aberta) | adiado: pede pista longa, revisar espaço |
| Rush Park / Crow Arena | Sítio Girassol / Fazenda Sakura (áreas abertas) | adiado |
| Complexo Ômega | Vila Lúmen (bosque místico) | adiado |
| Fazenda Esmeralda | Fazenda Sakura | adiado |

Motivo dos adiamentos: cada distrito novo precisa de lotes sem mata (as árvores têm colisão
própria em `vegetacao.dat` + `veg/col_*`), rotas dos bots e medida de desempenho no celular.
A ordem recomendada: validar a casa piloto no celular → 6 a 10 casas em Sunset Hills →
comércio pequeno (mesmo kit) → só então POIs grandes, um por vez, com medida de FPS.

## 3. Casa piloto de 2 andares (Sunset Hills)

- Tipo `casa_sunset` no kit urbano (`scripts/buildings/urbanas.gd`): 16 m de frente, 2 andares
  de 3,6 m + terraço na cobertura, escada interna, interior residencial (sala, cozinha/jantar,
  quartos com camas), janelas com vidro quebrável, pórtico de entrada, loot por andar e
  rotas AStar3D para os bots (as mesmas das construções urbanas).
- Embasamento de pedra de 1,5 m e três degraus sólidos na porta (lote com caimento).
- Lote achado pela ferramenta (bioma quente, plano, sem árvore, estrada na frente):
  centro (78, 444), piso em y = 23,48, frente para +Z, estrada a 4 m, desnível 1,04 m
  coberto pelo embasamento. Margem do lago, oeste do Sítio Girassol.
- Máscara da grama regerada (12 lotes): o quintal e o piso ficam sem grama.

### Verificação
- `tests/teste_construcoes.tscn` (casa incluída): portas 7, janelas 24, andares 3 (2 + terraço),
  escadas 2, loot 5, coberturas 5, 17 476 triângulos perto / 208 longe, 160 colisores, 0 falhas.
- `tests/teste_construcoes_mapa.tscn`: bot vai da porta ao loot do 2º andar em 10,0 s e sai
  em 13,0 s depois da mudança da zona; 25/25 raios de apoio (folga máx. 0,94 m sob o
  embasamento); 0 falhas.
- Foto aérea conferida (2 andares, terraço com pergolado, sacadas, pórtico).
- Não medido: FPS no celular com a casa (APK não gerado nesta rodada).
