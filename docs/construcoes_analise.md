# Construções no Yamatō

## Integração na partida

Os lotes ficam nos platôs de Kyoto e Kamakura. Os centros estão em metros no sistema X, Y, Z do Godot. A biblioteca fica voltada para o norte e as demais entradas ficam para o sul.

| Local | Centro | Pontos por piso | Acesso |
| --- | --- | --- | --- |
| Biblioteca de Kyoto | (93, 25.89479, 1137) | 2 + 2 + 1 | Terraço aberto no último lance |
| Escola de Kyoto | (-237, 25.89479, 837) | 3 + 3 | Entrada pelo pátio e corredor das salas |
| Castelo Kamakura | (-699, 23.00273, -838) | 3 + 3 + 2 | Escadaria do portão e dois lances internos |

O castelo da Vila Kamakura preserva o conjunto de Himeji. Os três lotes já estavam sem árvores. O gerador mede todos os vértices do relevo sob cada lote, reserva mais 5 m para as copas e filtra vegetação natural e decorativa. O piso fica 3,5 cm acima da maior cota, com laje de 22 cm ou embasamento de pedra. A posição aleatória de torres e itens soltos respeita uma faixa adicional de 10 m. As três entradas em `village_info` alimentam a legenda regional sob o minimapa e também entram no sorteio de pouso dos bots.

Para repetir só a etapa dos lotes, execute `godot_console --headless --path . --script res://tools/yamato/gerar_yamato.gd -- locais`. A etapa também roda depois de gerar construções ou vegetação. Se mudar a localização de um lote, regenere ambas as camadas para restaurar a vegetação da posição anterior.

`construcoes.dat` guarda as transformações e os limites. `YamatoConstrucoes` instancia as cenas originais, conserva suas formas inclinadas e aplica a distância da qualidade às fachadas. Cada fachada distante usa uma superfície. O acabamento sai a 95 m e o mobiliário a 48 m, com margem de transição. A visibilidade não desativa os corpos. Os pontos locais viram posições mundiais antes de `_spawn_loot`, com o mesmo sorteio de baú, arma, raridade e consumíveis do restante do mapa. A munição de arma fica 75 cm ao longo do corredor local.

`scripts/buildings/rotas.gd` monta um grafo AStar3D por prédio, em coordenadas locais. Ele conecta o perímetro à entrada principal, aos patamares, aos corredores e aos pontos de loot. O cérebro pede a rota ao mudar de modo ou alvo. Uma interrupção de combate ou um travamento invalida o caminho. A saída usa as mesmas ligações em sentido inverso. A aproximação a longa distância continua por raios.

### Reprodução das verificações

- `godot_console --headless --path . res://tests/teste_construcoes_mapa.tscn` abre a partida, valida os 19 spawns, testa 25 raios por lote e verifica volumes, vias externas, calçadas de Kyoto, vegetação e visibilidade. O teste isola o item real do segundo andar em cada região. Os cérebros escolhem o alvo e os personagens coletam por proximidade. Em seguida o teste reduz o raio seguro para verificar a descida e a saída.
- `godot_console --headless --path . --fixed-fps 60 res://tests/teste_construcoes_mapa.tscn -- --todos` acrescenta abordagens por trás e pelos lados, com um consumível de teste em cada posição.
- `godot_console --path . res://tests/foto_construcoes_mapa.tscn` carrega o Yamato e seu ambiente gráfico, sem interface, em dois enquadramentos por construção. As imagens ficam em `tests/output/construcoes_mapa/`.

### Medições de 21/12/2026

O teste de mapa em tempo real confirmou 75 de 75 raios contra o relevo, 3,5 cm de diferença máxima entre a origem e o solo, 18 itens nos pontos principais e um baú. As verificações de interseção e de visibilidade passaram. O teste mede a coleta automática no piso certo e a passagem pelo acesso externo ao fugir da zona.

| Local | Porta até o loot do segundo andar | Saída após a mudança da zona | Fotos em `tests/output/construcoes_mapa/` |
| --- | ---: | ---: | --- |
| Biblioteca | 7,87 s | 10,57 s | `biblioteca_longe.png`, `biblioteca_perto.png` |
| Escola | 16,37 s | 18,63 s | `escola_longe.png`, `escola_perto.png` |
| Castelo | 9,20 s | 10,83 s | `castelo_longe.png`, `castelo_perto.png` |

No ensaio adicional `--todos`, os bots completaram 19 coletas e 19 saídas. A coleta mais demorada levou 33,53 s na escola e a saída mais demorada levou 21,10 s no castelo. O registro está em `tests/output/teste_construcoes_mapa_085112.log`.

O verificador retornou `CHECK_OK`. Os testes de construções, janela, mapa e mecânicas terminaram com zero falhas. A última execução de mecânicas incluiu o carro, a árvore e a desativação da colisão, o baú, o degrau, a pausa e a eliminação.

As três partidas usaram Godot 4.4 Mobile com Intel UHD no Windows e `res://tests/smoke_match.tscn -- --autopilot --touch --quality=1 --seconds=170`. O teste mede o mínimo após 5 s. Os intervalos de draw calls e da memória estática do Godot são das 17 leituras de 10 em 10 s.

| Versão | Quadros | Mínimo de FPS | Draw calls | RAM |
| --- | ---: | ---: | ---: | ---: |
| Referência do dono | — | 57 | 150–260 | ~200 MB |
| Integração inicial | 10.172 | 55 | 121–273 | 201–203 MB |
| Carga em etapas e limite de visibilidade do loot | 10.166 | 54 | 152–376 | 201–207 MB |
| Final, com vegetação em superfície única | 10.174 | 58 | 120–264 | 201–207 MB |

A versão final manteve as 27.005 instâncias de vegetação natural. O shader usa o alfa da cor de vértice para distinguir copas de partes rígidas. Cada MultiMesh desenha uma superfície. O terreno carrega até quatro setores em paralelo e monta até dois por quadro. O detalhamento das construções antigas entra um ladrilho por quadro. O loot dos pilotos acompanha o alcance do mobiliário.

Na última fumaça, as medianas foram 60 FPS, 232 draw calls e 203 MB. O pouso varia com a semente e a fumaça não garante uma visita aos pilotos. Esses números não isolam o custo de cada prédio nem comprovam 60–90 FPS em celular. O ambiente registrou erros de leitura dos certificados e de gravação do cache de shaders, além de avisos de interpolação e de objetos pendentes ao sair. Os logs ficaram em `tests/output/`, incluindo `smoke_match_084658.log` e `teste_construcoes_mapa_085009.log`.

## Análise anterior à integração

- O gerador prepara os dados em `maps/yamato/`. `YamatoMap.build` lê alturas e mantém a colisão do terreno. No mapa de 4 km de lado, blocos distantes de 1 km dão lugar a setores de 250 m. Acima de 240 m do solo a câmera usa o nível distante.
- `YamatoContent` coordena vegetação e construções. A vegetação agrupa MultiMeshes por espécie em áreas de 500 m, com troncos físicos e detalhe em células próximas de 125 m. Reservar a planta e os acessos ao colocar os pilotos.
- `tools/yamato/gerar_construcoes.gd` escolhe entre arquitetura japonesa e prédios modernos em `_kit`. Em `peca`, apoia a construção pela maior altura amostrada, gira e reúne superfícies, transforma loot e colisores e registra a ocupação. As casas japonesas separam peitoril, verga e ombreiras em caixas. Vidro visual e passagem física são independentes.
- `YamatoConstrucoes` lê `construcoes.dat`, mantém caixas na camada 1 pelo PhysicsServer3D e troca malhas por ladrilho de 125 m. O detalhe chega em segundo plano a 170–420 m conforme a qualidade. Na integração, preservar o descarte separado de interiores e as rampas inclinadas. O exportador atual reduz formas não retangulares a caixas.
- `MatchController._spawn_loot` sorteia baú ou item por posição de `island.loot_points`. Converter os pontos locais para o mundo antes de `build` terminar. `_loot_y` respeita pisos elevados até 80 m acima do terreno. O grupo sozinho ainda não gera itens.
- `BotBrain._go_to` ignora a diferença vertical. Raios a 0,60, 1,50 e 2,18 m orientam o desvio e o Actor resolve o salto. Para perseguir entre andares faltam rotas explícitas pelos patamares ou navegação equivalente.
- `DestructiblePiece` registra peças individuais na grade de sustentação de 2,5 × 2 × 2,5 m. `Estruturas` monta conjuntos e `PontoFraco` trata acertos. Os pilotos são estáticos. Separar futuras peças quebráveis antes de juntar superfícies.
- Em `assets/` há o personagem Ghost em FBX e cenas SCN, além de imagens. Nenhum GLB foi encontrado. Os pilotos usam geometria original gerada em GDScript.
