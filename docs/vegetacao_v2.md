# Vegetação V2 (árvores reformuladas): piloto

Estado: **aprovada e ligada no mapa (padrão desde a 0.10.0)**. A V1 continua disponível com `-- --veg=1` ou `Settings.versao_arvores = 1`.

## Backup e restauração da V1
- Backup completo fora do projeto: `Crown Rush/backup_vegetacao_v1/` (malhas `veg/`, colisões,
  `vegetacao.dat`, scripts, shader, geradores e `match_yamato.tres`), com `MANIFESTO.sha256` (102 arquivos).
- Tag git: `vegetacao-v1`.
- Restaurar: `sh ../backup_vegetacao_v1/restaurar.sh` (confere o manifesto, copia e confere de novo).
  Testado duas vezes: "RESTAURADO: vegetação V1 idêntica ao backup" e git sem diferenças.
- A V2 não sobrescreve nada da V1: ela fica em `maps/yamato/veg_v2/`.

## Seletor V1/V2 (sem reconstruir o mapa)
- `Settings.versao_arvores` (1 = V1, padrão; 2 = V2), ou `-- --veg=2` / `-- --veg=1` na linha de comando.
- Carrega só a versão escolhida. Espécie sem modelo V2 continua com a V1.
- Posições, escalas, rotações e colisão dos troncos são as mesmas da V1: a cobertura competitiva não muda.

## Arquivos
- `scripts/yamato/vegetacao_v2.gd`: gerador (espécies, LODs, variantes, texturas).
- `scripts/yamato/veg_v2_casca.gdshader`, `veg_v2_folhas.gdshader`, `veg_v2_vento.gdshaderinc`.
- `tools/yamato/gerar_vegetacao_v2.gd`: gera tudo em `maps/yamato/veg_v2/` (~5 s).
- `tests/piloto_arvores.gd/.tscn`: área piloto, fotos e medida V1×V2.
- Alterados: `scripts/yamato/yamato_vegetacao.gd` (seletor), `scripts/autoload/settings.gd` (`versao_arvores`).

## Espécies e triângulos (variante 0)
| Espécie | LOD0 (<30 m) | LOD1 (30–80) | LOD2 (80–180) | LOD3 (>180) |
|---|---|---|---|---|
| folhosa (temperada) | 2495 | 1160 | 439 | 255 |
| outono | 2582 | 1234 | 439 | 255 |
| sakura | 2756 | 1339 | 457 | 270 |
| pinheiro / conífera | 879 | 216 | 113 | 44 |
| pinheiro com neve | 879 | 216 | 113 | 44 |
| palmeira | 401 | 222 | 81 | 40 |
| árvore queimada (vulcão) | 1567 | 537 | 312 | 80 |

3 variantes por espécie (semente determinística). Tudo é gerado no editor, nada em tempo de jogo.

## Materiais
- 2 materiais para todas as espécies: casca (opaca; textura 256² que repete + normal map leve) e
  folhas (alpha scissor com borda afiada por derivada; atlas 512² com 4 regiões: folha larga, sakura,
  ramo de pinho e folha de palmeira). Texturas geradas por código, com mipmaps.
- Copas = cartões recortados sobre miolos opacos escuros: pouco overdraw e silhueta cheia de longe.
- Vento na GPU: balanço ∝ altura² × peso (COLOR.a) + tremor das folhas; fase por instância.
  Qualidade Baixo = desligado, Médio = só balanço, Alto/Ultra = completo.

## Medida (PC de teste, 1280×720, floresta de 240 árvores, mesma câmera)
| Vista | V1 ms/quadro | V2 ms/quadro | draw V1 | draw V2 | triângulos V1 | triângulos V2 |
|---|---|---|---|---|---|---|
| dentro da floresta | 7,76 | 10,51 | 123 | 174 | 1,82 M | 1,53 M |
| borda | 7,61 | 8,43 | 142 | 191 | 1,31 M | 1,15 M |
| aérea | 8,03 | 8,54 | 131 | 151 | 0,89 M | 0,93 M |

VRAM: 180 → 181 MB. Medida de PC com ruído (entre rodadas a mesma vista variou de 7 a 11 ms);
ainda não medido no celular. A V2 tem menos triângulos, mas mais draw calls (2 superfícies por
malha e grupos de LOD), e a folhagem recortada custa mais quando a câmera está dentro da floresta.

## Pendências
- Aprovado pelo usuário ("por momento as árvores tão boas").
- No jogo: células a menos de 35 m (sai a 55 m) usam LOD0, as demais do raio de detalhe LOD1, e o resto do mapa a silhueta (LOD3). LOD2 e as variantes 1–2 ainda não entram no mapa.
- Partida de 150 s (PC, Médio): V2 mínimo 37 FPS, V1 mínimo 40 FPS.
- Medir no celular (60–90 FPS) com a V2 ligada.
- Neve do pinheiro nevado ainda muito uniforme.
- Bioma de outono não existe no mapa: o modelo outono está pronto, mas não tem onde aparecer.
