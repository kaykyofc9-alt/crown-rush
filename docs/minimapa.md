# Minimapa, mapa grande e marcações

- **Carta**: `maps/yamato/minimapa.png` (2048, comprimida: 5,3 MB) e `minimapa_4k.png` (só Ultra). Feitas fora do
  jogo por `tools/yamato/gerar_minimapa.sh`: o mapa real é fotografado de cima (`capturar_mapa.gd`) e pintado
  (`desenhar_minimapa.py`). Rodar de novo quando construções, estradas ou relevo mudarem; `minimapa_versao.txt` guarda
  o hash dos dados usados.
- **Coordenadas**: `scripts/world/cartografia.gd` (mundo ↔ mapa ↔ tela, reversível; limites vêm do mapa).
- **Desenho**: `scripts/ui/mapa/vista_mapa.gd` (camadas), `minimapa.gd`, `mapa_grande.gd`; a zona é o shader `carta.gdshader`.
- **Marcações**: `scripts/world/marcacoes.gd` (uma por jogador, visível à equipe, `pacote`/`receber` para a rede).
- **Nomes**: `YamatoLayout.POIS` + `DISTRITOS` + construções com nome (aparecem com zoom).
- **Testes**: `tests/teste_mapa.tscn` (com `-- --casas=<casas.png da captura>` confere telhado por telhado) e `tests/foto_mapa.tscn`.
