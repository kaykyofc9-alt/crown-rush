# Jogar pela internet com o Playit.gg

O túnel leva os jogadores até o seu PC sem mexer no roteador. O programa já está instalado neste PC.

1. Abra o Playit e entre na sua conta pelo link que ele mostrar.
2. No site, na parte **Tunnels**, escolha este computador e crie um túnel personalizado **UDP**
   (*Custom UDP*): endereço local `127.0.0.1`, porta local `7350`.
3. Para o 4x4, crie outro túnel UDP com porta local `7351`.
4. Copie o endereço que o Playit der, **com a porta** se ele mostrar uma.
5. Ligue o servidor: `servidor/painel.bat --br playit.cfg`.
6. Cada jogador digita o endereço do passo 4 em **ONLINE**. É o mesmo formato: `nome-ou-ip:porta`.

Cuidados:

- **Nunca** crie túnel para a porta 7399 (o painel).
- Não publique a chave secreta do Playit nem a coloque no projeto.
- Com o túnel, todos chegam como `127.0.0.1`: não dá para bloquear alguém pelo IP.
- O túnel dá uma volta por um servidor do Playit, então o ping sobe. Compare com o Wi-Fi de casa.

Segundo a página do plano pago do Playit (24/12/2026), ele passa de 4 para 16 portas, o que indica 4 no grátis;
escolher a região é do plano pago. Não achei nas páginas públicas limite de velocidade nem o passo a
passo do UDP, então os nomes dos botões podem ser um pouco diferentes.
