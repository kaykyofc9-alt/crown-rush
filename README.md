# Crown Rush

Battle royale 3D em terceira pessoa, estilo cartoon, para Android. Feito em **Godot 4.4** (renderizador Mobile).
Todo o conteúdo — modelos, sons, texturas e código — é original e gerado por código (primitivas e síntese de áudio).

## Baixar
Veja a aba **Releases**. O APK é arm64, assinado com chave de depuração (instalação manual: "permitir fontes desconhecidas").

## Novidades da v0.2 — mapa Yamatō
- Ilha de 4 × 4 km com 11 pontos de interesse: Monte Fuji, Castelo Himeji, Cidade de Kyoto, Vila Kamakura, Templo Zen, Porto de Aomori, Vila Onsen, Fazenda Sakura, Base Costeira, Fábrica Tanaka e Santuário da Ilha
- Lago central com torii vermelho, rio, estradas de asfalto e de terra, pontes
- Cerca de 27 mil árvores (cerejeiras, pinheiros, coníferas, bambu, arbustos) em MultiMesh com nível de detalhe
- 50 jogadores (você + 49 bots), tempestade com 7 fases (~15 min de partida)
- Carregamento por blocos de 250 m (relevo) e 125 m (construções), com versão leve à distância
- Personagem do jogador: **Ghost** (provisório, feito de primitivas até chegar o modelo final)
- Gráficos Baixo / Médio / Alto / Ultra; o mapa antigo (Ilha da Coroa) continua em Configurações → Mapa
- O mapa é gerado offline: `godot --headless --path . --script res://tools/yamato/gerar_yamato.gd -- tudo`

## O que tem na v0.1
- Solo: você contra 19 bots, numa ilha com 5 vilas
- Nave → salto → queda livre → paraquedas automático a 60 m
- Tempestade com 6 fases e dano crescente
- 6 armas: Faísca AR, Vespa SMG, Trovão (escopeta), Agulha (sniper com luneta 4×), Rojão (pistola), Martelo (corpo a corpo)
- Tiro na cabeça, escudo, bandagem, kit médico e poção de escudo
- A coroa fica com quem tem mais abates
- Controles de toque (joystick flutuante, dois botões de tiro, mira, pular, agachar/deitar, recarregar, curar, trocar arma, ombro)
- Configurações: FPS 60/90/120, gráficos Baixo/Médio/Alto, escala 3D, sensibilidades e mira assistida
- Contador de FPS (opção nas configurações ou F3)

## PC (teclado e mouse)
WASD para mover, mouse para olhar, clique esquerdo atira, clique direito mira, Espaço pula, Shift corre, C desliza (correndo), Ctrl agacha, Z deita, R recarrega, E pega/troca, H cura, 1–4 trocam arma, V troca o ombro, G granada, B modo construir (no modo: 1 parede, 2 rampa, 3 piso, R troca o material, clique constrói), F3 mostra o FPS. Material de construção vem de golpear árvores, pedras e objetos com a picareta.

## Testes
```
godot --headless --path . res://tests/check_scripts.tscn
godot --headless --path . res://tests/smoke_match.tscn -- --autopilot --speed=4 --seconds=300
godot --path . res://tests/smoke_match.tscn -- --autopilot --stress
```
