# Levar o servidor para uma máquina alugada

Serve para Oracle, AWS, Google, Azure, qualquer VPS ou PC com Linux de 64 bits. Nada do código muda:
só o arquivo `.cfg` e o endereço digitado no jogo. **Roteiro ainda não executado num Linux de verdade.**

1. Crie a máquina (Ubuntu 22.04 ou mais novo, 2 núcleos, 4 GB) na região mais perto dos jogadores.
2. No firewall do provedor **e** no da máquina, abra as portas **UDP** 7350 (e 7351 para o 4x4):
   `sudo ufw allow 7350:7351/udp`. Não abra a 7399.
3. Crie o usuário e copie a pasta `game` para `/opt/crownrush/game`:
   `sudo useradd -r -m -d /opt/crownrush crownrush`
4. Baixe o Godot **4.4** para Linux (a mesma versão do jogo) em godotengine.org e deixe em
   `/opt/crownrush/godot` com permissão de execução.
5. Teste: `sudo -u crownrush /opt/crownrush/game/servidor/iniciar_servidor.sh nuvem.cfg`.
   A primeira vez demora, porque prepara os arquivos do jogo.
6. Funcionou: copie `servidor/crownrush.service` para `/etc/systemd/system/` e rode
   `sudo systemctl enable --now crownrush`. Ele volta sozinho se a máquina reiniciar.
7. Painel, a partir do seu PC: `ssh -L 7399:127.0.0.1:7399 usuario@maquina` e abra `http://127.0.0.1:7399`.
8. Atualizar o jogo: pare o serviço, troque a pasta `game` (guarde `servidor/dados`), ligue de novo.
   Jogo e servidor precisam da mesma versão; quem estiver com outra recebe um aviso.

Trocar de provedor é repetir estes passos na máquina nova e divulgar o endereço novo.
