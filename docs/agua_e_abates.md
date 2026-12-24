# Água e anúncio de abates

## Água
- `scripts/water/`: `water_manager` (regiões, consulta de altura), `swimming_controller` (estados e nado),
  `oxygen_controller` (fôlego), `water_action_policy` (o que pode na água), `vehicle_water_controller`,
  `water_interaction` + `water_effects_pool` (só visual), `underwater_camera`, `water_audio_controller`.
- No Inspector: `resources/water/water_config.tres` (velocidades, fôlego, dano, limites do veículo) e um perfil
  por região (`oceano`, `lago`, `rio`, `pantano`: cor, ondas, visibilidade, resistência, espuma).
- Malhas de lago e rio: `godot --headless --path . -s res://tools/yamato/refazer_agua.gd`.
- Cópia de antes: tag `agua-original`. Voltar: `git revert` dos commits da água, ou
  `git checkout agua-original` para ver a versão antiga.
- Animações: `nadar` e `boiar` são do Mixamo. Lado, costas, mergulho, subida e afogamento usam esses dois
  clipes girados/misturados (provisórias).
- Testes: `tests/teste_agua.tscn`, `tests/foto_agua.tscn`, `tests/bench_agua.tscn`.

## Abates
- `scripts/kill_announcer/`; regras, prioridades e cores em `kill_announcer_config.tres`.
- Medalhas: `assets/medals/medalhas.png` (atlas 4x3, montado por `tools/medalhas/montar_atlas.py`).
- Vozes: ver `assets/announcer/LEIA-ME.md`.
- A partida só existe com bots: a parte de rede (servidor, reconexão) não foi feita nem testada.
- Cópia de antes: commit `cc21920`. Teste: `tests/teste_abates.tscn`.
