# Multiplayer do Crown Rush

O servidor decide tudo (movimento, tiro, dano, itens, bots, tempestade, resultado). O celular ou PC
só manda os comandos e mostra a partida. Sem servidor, o jogo solo continua igual.

## Ligar em casa

1. Abra `servidor/painel.bat`. O painel abre no navegador (`http://127.0.0.1:7399`), só neste PC.
2. Clique em **Ligar** no Battle Royale ou no 4x4.
3. No jogo: **JOGAR**. Ele procura o servidor na rede de casa e depois nos endereços de
   `config/servidores.json` (lidos da página do projeto: trocar o endereço não exige APK novo).
   Achou outra pessoa em 20 s: partida online. Senão: partida com bots. O 4x4 ainda entra só por
   **ONLINE** → endereço. Battle Royale usa a porta 27185 e 4x4 a 27186.
4. Para desligar: botão **Desligar** ou feche a janela do painel.

Sem painel: `servidor/iniciar_servidor.bat [arquivo.cfg]` e `servidor/parar_servidor.bat`.

## Configurações (`servidor/*.cfg`)

| Arquivo | Uso |
|---|---|
| `local.cfg` | rede de casa |
| `playit.cfg` | atrás do túnel do Playit.gg |
| `nuvem.cfg` | máquina alugada (produção) |
| `desenvolvimento.cfg` | teste rápido, só neste PC |
| `4x4.cfg` | dois times de quatro, por rodadas |

Qualquer valor também entra pela linha de comando: `--porta=7400 --participantes=30`. O painel guarda
os ajustes dele em `servidor/dados/` (fora do git).

## Como funciona

- Simulação a 60 passos/s; 20 fotos do mundo por segundo para cada pessoa, em UDP (ENet).
- Quem está perto é atualizado sempre; longe, menos vezes (`raio_perto`, `raio_medio`).
- O próprio personagem responde na hora (previsão) e é corrigido se o servidor discordar.
- O tiro considera o que a pessoa via, até `compensacao_ms`.
- Caiu a conexão: o lugar fica guardado `tempo_reconexao` segundos.
- Cada sala é um processo: se uma cair, a outra continua e o painel reabre a que caiu.
- Mensagens inválidas, grandes ou em excesso são recusadas; insistiu, é desconectado.

## Limites medidos neste PC (2 núcleos, 3,8 GB), 24/12/2026

Jogadores **simulados no mesmo PC**, que também gastavam processador. Não prova o mesmo número de celulares.

| Teste | Passos/s | Fotos/s | Envio total |
|---|---|---|---|
| Battle Royale, 30 simulados | 60 | 20 | 190–250 kB/s |
| Battle Royale, 50 simulados | 60 | 20 | 380–540 kB/s |
| 50 simulados brigando no mesmo lugar | ~50–60 | 19–20 | ~1,1 MB/s (9 Mbps) |
| BR (20 simulados + 30 bots) e 4x4 (8) juntos | 60 e 60 | 20 e 20 | ~230 kB/s |

- Memória por sala: ~310 MB alocados pelo jogo.
- **Uso sugerido neste PC:** uma sala de Battle Royale com até 20 pessoas e uma de 4x4, sem jogar nem abrir
  programa pesado no mesmo PC. Mais que isso precisa ser confirmado com celulares de verdade.
- **50 pessoas de verdade:** máquina alugada com 2 núcleos rápidos dedicados, 4 GB e 20 Mbps ou mais de
  envio, perto dos jogadores. É uma estimativa a partir das medidas acima.

## Ainda não verificado

- Celular de verdade, rede móvel e túnel do Playit (precisam do aparelho e da sua conta).
- O servidor em Linux (os arquivos estão prontos, mas não há Linux aqui para rodar).
- Muitas pessoas reais ao mesmo tempo.

## Testar

- `tests/cliente_rede.tscn -- --autopilot --conectar=ip:porta --tempo=60 [--fotos=pasta] [--cair=20]`
- `tests/carga_rede.tscn -- --n=20 --tempo=60 --conectar=ip:porta`
- `python tools/rede/rede_ruim.py <porta> <porta do servidor> <ms> <variação> <perda %> <segundos>`: imita internet ruim.
