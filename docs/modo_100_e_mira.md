# Modo de 100 participantes e assistência de mira

## Modo intenso (100, experimental)
- Escolha no lobby: **CLÁSSICO (50, padrão)** ou **INTENSO (100)**. Salvo em `Settings.participantes`.
- Parâmetros por modo: `config/modo_classico.tres` e `config/modo_intenso.tres` (`scripts/match/modo_config.gd`): pouso, loot e tática.
- Simulação por distância: `config/simulacao.tres` (`scripts/match/simulacao_config.gd`). Vale para os dois modos.
  - Até 12 m: 60 passos/s. Até 150 m: 30. Até 300 m: 15. Além: 10. Combate nunca abaixo de 15; pulando, caindo ou nadando, 30.
  - O tempo pulado entra no passo seguinte: velocidade, cadência e dano são os mesmos.
  - Além de 30 m, movimento leve (varredura do corpo + raio no chão); qualquer obstáculo volta ao movimento completo.
- `GradeEspacial`: participantes por célula de 48 m; cada bot só procura inimigo em volta.
- Orçamento por passo para decisões (combate passa na frente) e por quadro para poses.
- Tática (só no modo de 100): investigar tiros, emboscar, flanquear, patrulhar localidades e dividir os pousos.
- O jogo não tem rede: tudo aqui é jogador + bots. A separação entrada/simulação/câmera foi mantida para um servidor futuro.

### Medir
`godot --path . --resolution 1280x640 res://tests/bench_partida.tscn -- --sem-espera --ciclo=0 --participantes=100 --cena=mapa|bairro|junto [--csv=arquivo]`

Partida inteira: `res://tests/teste_partida_cheia.tscn -- --sem-espera --autopilot --participantes=100` (com `--headless --fixed-fps 60`).

## Assistência de mira
- `scripts/aim_assist/` (controller, seletor, puxada, perfil, config, painel de desenvolvimento) e `resources/aim_assist/*.tres` (tudo ajustável no Inspector).
- Atirando, a mira gruda no **peito** (80% da altura do pescoço da postura atual) em 1/4 de segundo e acompanha o alvo. Nunca vai sozinha à cabeça.
- Com alvo, a assistência segura o coice da arma. Sem alvo, o coice é o normal.
- Na altura da cabeça há atrito para cima: a puxada para ali. Se passar da cabeça e o jogador parar de puxar, a mira volta ao peito em 0,25 s.
- Puxar para cima: soma o arrasto do jogador (antes da resistência, sem o recuo) em 0,15 s, ou um arrasto longo e lento. Passou do limite, a atração vertical solta e só volta quando a mira desce ao tronco ou o gatilho é solto.
- Sniper e mira 8x: nenhuma ajuda, nem resistência. Desliga também com kit, escudo, drone, água, veículo, olho livre, giroscópio, mochila e picareta.
- Paredes, árvores, veículos e escudos bloqueiam (câmera -> peito e olhos -> peito).
- Configurações > ASSISTÊNCIA DE MIRA: Padrão, Precisão e Controle total, separados para toque e mouse. O jogo não lê controle físico, por isso não há essa opção.
- Comparar com o sistema antigo: `--mira-original`. Painel: `--debug-mira` (só em build de desenvolvimento).
- Teste: `res://tests/teste_mira.tscn -- --sem-espera`; com `--combate` simula trocas de tiro (alvo andando, coice, segurar e puxar).

## Voltar atrás
- Antes do modo de 100: tag `cinquenta-original`. Antes da mira (já com o modo de 100): tag `mira-original`.
- `git checkout <tag> -- scripts config resources project.godot` restaura os arquivos sem apagar o histórico.

## Resultados medidos (24/12/2026)
PC de desenvolvimento (Celeron 6305, Intel UHD, 3,8 GB), Godot de editor, 1280x640, qualidade Média. **Não medido em celular.**

| Cena | FPS antes | FPS depois | 1% piores antes | 1% piores depois |
|---|---|---|---|---|
| 50 espalhados | 39,4 | 75,2 | 15,4 | 34,0 |
| 100 espalhados | 5,7 | 47,3 | 4,2 | 17,0 |
| 50 juntos no mesmo ponto | 8,8 | 26,7 | - | 13,1 |
| 100 juntos no mesmo ponto | 4,0 | 12,5 | - | 7,2 |
| 100, sendo 30 num bairro | 4,7 | 20,4 | - | 10,7 |
| Salto com 50 / 100 | - | 116 / 93 | - | 67 / 52 |

- Partida inteira simulada: 100 em 18min25s e 50 em 15min44s, sem teleporte e sem erro de script.
- 5 partidas de 100 seguidas: +0,4 MB entre a 2ª e a 5ª (`tests/teste_seguidas.tscn`).
- Bots parados: de 48% das amostras de 30 s para 2% (`tests/teste_partida_cheia.tscn`).
- Assistência de mira: 0,14 a 0,17 ms por quadro em média; mesmo comportamento a 30/60/90/120 FPS.
