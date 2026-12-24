# Trilha sonora oficial

| Arquivo | Música | Uso |
|---|---|---|
| `lobby.ogg` | Wings of the Crown | lobby, menus e sala de espera, em loop |
| `vitoria.ogg` | Crown of Victory | só na vitória da partida, uma vez, sem loop |

Origem: músicas originais entregues pelo dono do projeto em 24/12/2026 (WAV 48 kHz, guardados
fora do repositório, em `audio_musicas/`). Se foram feitas com uma ferramenta de IA, guardar
aqui o comprovante do plano que dá direito de uso comercial antes da Steam e da Play Store.

Conversão: `tools/audio/preparar_musicas.py` (Vorbis q6). No lobby, o final é misturado com o
começo para o loop não ter buraco (`loop_offset` = 4,71 s no `.import`).
