# Grama estilizada (Yamatō)

Arquivos: `scripts/yamato/grama/`
- `grama_dados.gd` — balanceamento: densidade/alcance por qualidade, LOD, perfis por bioma, susuki, adaptativa.
- `grama_malhas.gd` — tufos procedurais (curta, média, alta, flores, susuki, larga) em LOD 0 e LOD 1.
- `grama.gdshader` — opaco, dupla face, degradê base→ponta, vento por vértice (base presa), desvio do personagem (Alto/Ultra), afunda no fim do alcance (sem transparência e sem "estalo").
- `grama_gerador.gd` — distribuição de um chunk em thread (WorkerThreadPool), determinística por chunk/tipo. Sem raycast: lê relevo, splat, máscara de estrada, nível do rio e `maps/yamato/grama_mascara.bin`.
- `yamato_grama.gd` — chunks de 40 m em volta da câmera, um MultiMesh por tipo e chunk (AABB do chunk com folga para o vento), montagem limitada a 1 chunk por quadro, LOD 0/1/2 por `visible_instance_count`, qualidade na hora, adaptativa com histerese.
- `tools/yamato/gerar_mascara_grama.gd` — assa a máscara de exclusão (1 bit/m²): pisos das malhas de construção rentes ao chão (ruas e calçadas da cidade, praças, pisos), lotes. Rodar de novo quando mudar as construções (~25 s, headless).

## Qualidade
| | Baixo | Médio | Alto | Ultra |
|---|---|---|---|---|
| Densidade | 25% | 50% | 75% | 100% |
| Alcance | 30 m | 55 m | 90 m | 130 m |
| Vento | não | sim | sim | sim |
| Desvio do personagem | não | não | sim | sim |

Configurações → Gráficos → "Grama" (Auto segue a qualidade) e "Grama automática". Muda sem reiniciar a partida.

## Medidas (PC de teste, 1280×720, `tests/foto_grama.tscn`)
Médio, região piloto (6 biomas): +12…+36 mil instâncias visíveis, +30…150 mil primitivas, 13–56 draw calls a mais; FPS com/sem grama 180/199 (planície), 186/216 (flores), 184/239 (susuki).
Ultra: planície 121/145 FPS (+750 mil primitivas); cidade 94/109.
Partida completa (smoke q1 touch 150 s): 8536 quadros com grama, 8601 sem (`--sem-grama`).
Chunk de 40 m: 32 m dobrava o número de MultiMesh (draw calls) no Ultra; 64 m deixava o recorte por câmera grosso e a montagem de um chunk mais pesada.

## Limites
- Grama alta não muda a cobertura entre qualidades (só a densidade geral cai); no Baixo ela fica rala mas presente.
- Sem colisão e sem sincronização de rede (só visual).
