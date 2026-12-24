class_name ActorInput
extends RefCounted
## Intenção de um personagem num frame. O jogador (teclado/toque) e os bots
## preenchem este mesmo objeto; a lógica do Actor só lê daqui.
## Isso separa entrada de lógica (pronto para rede no futuro).

var move := Vector2.ZERO        # x = direita, y = frente (-1..1)
var sprint := false
var jump_pressed := false
var jump_held := false
var crouch_pressed := false
var prone_pressed := false
var slide_pressed := false
var fire := false
var fire_pressed := false
var aim := false
var reload_pressed := false
var heal_pressed := false
var interact_pressed := false
var dive := false
var switch_to := -2             # -2 = nada, -1 = corpo a corpo, 0..2 = slot
var cycle_weapon := false
var exit_ship := false
var mergulhar := false          # segurado: desce nadando
var drone_pressed := false      # pulso: usa o drone direto (sem escolher a casa dele)
var escudo := 0                 # pulso: 1..3 = alternar esse escudo, -1 = alternar o último
var aim_origin := Vector3.ZERO  # origem do raio de mira (câmera ou olhos)
var aim_dir := Vector3.FORWARD

## Limpa os eventos de "um frame só" depois que a física os consumiu.
func clear_pulses() -> void:
	jump_pressed = false
	crouch_pressed = false
	prone_pressed = false
	slide_pressed = false
	fire_pressed = false
	reload_pressed = false
	heal_pressed = false
	interact_pressed = false
	switch_to = -2
	cycle_weapon = false
	exit_ship = false
	drone_pressed = false
	escudo = 0
