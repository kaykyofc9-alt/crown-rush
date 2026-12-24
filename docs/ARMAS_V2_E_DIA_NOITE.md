# Armas V2 e ciclo de dia e noite

**Aprovados pelo dono do jogo e ligados por padrão** desde 24/12/2026.
Ligar/desligar: `project.godot`, seção `[crown_rush]`.

| Chave | Original | Novo | Teste rápido |
|---|---|---|---|
| `armas_versao` | `1` | `2` | `-- --armas=1` ou `2` |
| `ciclo_dia_noite` | `false` | `true` | `-- --ciclo=0` ou `1`, `--hora=17` |

## Voltar ao original
1. Basta pôr `armas_versao=1` e `ciclo_dia_noite=false`: nada do sistema novo é carregado.
   Os ícones originais estão em `tools/armas/v1/icones/`: copiar para `assets/ui/armas/`.
2. Para apagar de vez o código novo: tags do Git `armas-v1` e `luz-original` (mesmo commit, 71d900b),
   por exemplo `git checkout armas-v1 -- scripts/actors/weapon_models.gd`.
3. Cópia avulsa do código das armas originais: `tools/armas/v1/` (não vai no APK).

## Armas V2
- Só o visual muda. Dano, cadência, recuo, dispersão, pente, recarga, boca do cano, pontos das mãos
  são os mesmos. Ícones refeitos com `tools/armas/gerar_icones.tscn`. A picareta continua a original.
- Fonte: `tools/armas/modelar.py` (Blender, sem janela) → `tools/armas/fonte/*.glb` →
  `tools/armas/importar.gd` e `importar_texturas.py` → `assets/armas_v2/`.

| Arma | Triângulos por nível (corpo) | Brilho | Textura |
|---|---|---|---|
| Fuzil `faisca_ar` | 3244 > 2148 > 1074 | 36 | 1024 |
| Submetralhadora `vespa_smg` | 2302 > 1436 > 718 | 40 | 512 |
| Escopeta `trovao` | 3250 > 2304 > 1152 > 576 | 144 | 1024 |
| Sniper `agulha` | 4110 > 2144 > 1072 | 68 | 1024 |
| Pistola `rojao` | 1744 > 1272 > 636 > 318 | 60 | 512 |

- 2 materiais por arma (corpo e brilho), como antes. Texturas: cor, ORM (oclusão, rugosidade, metal) e
  relevo (o relevo sai no gráfico Baixo), comprimidas para a placa e com mipmaps.
- Níveis de detalhe automáticos pelo tamanho na tela. A arma do jogador segura a malha cheia; a do chão simplifica antes.
- Skins cosméticas: mesma malha, trocar as texturas em `WeaponModels._dados_v2`.

## Dia e noite
- `scripts/world/iluminacao/`: gerente (`DayNightCycleManager`), perfil (`DayNightProfile`), céu,
  luzes da cidade e painel de teste (**F8**, só em versão de desenvolvimento).
- Cores e forças: `resources/iluminacao/dia_padrao.tres` (editável no Inspector). Refazer o padrão:
  `godot --headless --path . -s res://tools/iluminacao/gerar_perfil.gd`.
- 24 h em 18 min; começa às 06:00 (`initial_hour`). A hora vem do relógio da partida.
- Uma única luz com sombra (sol de dia, lua à noite). O céu visível é uma cúpula; o Sky da Godot fica
  parado e com a luz em `LIGHT_ONLY`. **Não tirar isso**: o sol andando refazia a radiância e custava 1 a 3 ms de GPU.
- Janelas: um material para o mapa inteiro; parte acende pela posição, sem luz por janela.
- O lobby não usa o ciclo. Na sala de espera o céu fica parado na hora inicial; o dia começa a andar com a partida.

## Medições (PC de desenvolvimento, 1280x640, gráfico Médio, sem trava de FPS)
Refazer: `tests/bench_armas.tscn` e `tests/bench_render.tscn -- --livre`. **Nenhum celular foi medido.**

| Mapa | FPS médio | GPU no centro do Hanami |
|---|---|---|
| Original | 92,9 e 94,4 | 6,7 ms |
| Ciclo, 12 h | 93,5 | 6,6 ms |
| Ciclo, 21 h | 94,0 | 6,6 ms |

| Armas (2 rodadas) | V1 | V2 |
|---|---|---|
| 10 personagens | 152 / 158 FPS | 156 / 155 FPS |
| 25 personagens | 78 / 77 FPS | 75 / 76 FPS |
| 50 personagens + 60 no chão | 42 / 44 FPS | 41 / 47 FPS |
| Carregar as 5 | 29 / 29 ms | 82 / 57 ms (antes da partida) |

A memória de vídeo não pôde ser medida neste PC (o contador não mudou); o cálculo pelo tamanho das
texturas dá cerca de 10 MB para as 5 armas. O gerente do ciclo custa 0,0034 ms de CPU por quadro a 60 FPS.

### Engasgos de 1 em 1 segundo (corrigido em 24/12/2026)
Não eram do ciclo nem das armas: o registro contra crash (`diagnostico.gd`) imprimia no log e relia o
arquivo a cada segundo, ~28 ms de uma vez no PC. Agora a linha periódica só vai para `diag_atual.txt` (0,2 ms).
Carro por 12 s, quadros acima de 33 ms: antes 0 a 11 por rodada (nos dois modos), depois 0 em 3 rodadas.
Refazer: `tests/diag_custo.tscn` e `tests/bench_carro.tscn`. Quanto isso pesava no celular não foi medido.

### Uso à noite
`tests/foto_noite_usos.tscn` fotografa ao meio-dia e à meia-noite 8 interiores, carro, drone e planador.
Os interiores ficam com 75% a 79% da claridade do dia.
