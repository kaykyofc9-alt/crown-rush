# Crown Rush

Battle royale 3D em terceira pessoa, estilo cartoon, para Android. Feito em **Godot 4.4** (renderizador Mobile).
Todo o conteúdo — modelos, sons, texturas e código — é original e gerado por código (primitivas e síntese de áudio).

## Baixar
Veja a aba **Releases**. O APK é arm64, assinado com chave de depuração (instalação manual: "permitir fontes desconhecidas").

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
WASD para mover, mouse para olhar, clique esquerdo atira, clique direito mira, Espaço pula, Shift corre, C agacha, Z deita, R recarrega, E pega/troca, H cura, 1–4 trocam arma, V troca o ombro, F3 mostra o FPS.

## Testes
```
godot --headless --path . res://tests/check_scripts.tscn
godot --headless --path . res://tests/smoke_match.tscn -- --autopilot --speed=4 --seconds=300
godot --path . res://tests/smoke_match.tscn -- --autopilot --stress
```
