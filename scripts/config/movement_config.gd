class_name MovementConfig
extends Resource
## Valores de movimento do personagem. Nenhum número de movimento fica no código.

@export_group("Velocidades (m/s)")
@export var walk_speed := 2.5
@export var run_speed := 4.0
@export var sprint_speed := 6.6
@export var crouch_mult := 0.5
@export var prone_mult := 0.2
@export var aim_mult := 0.7
@export var heal_mult := 0.5

@export_group("Deslizar (botão próprio, correndo)")
@export var slide_time := 1.6
## Multiplica a velocidade de corrida rápida no início do deslize.
@export var slide_boost := 1.12
## Velocidade no fim do deslize (m/s).
@export var slide_end_speed := 2.5
@export var slide_cooldown := 0.6
## Velocidade mínima (m/s) para conseguir deslizar.
@export var slide_min_speed := 3.2

@export_group("Aceleração (m/s²)")
@export var ground_accel := 60.0
@export var ground_decel := 80.0
## Gelo (lagos congelados): aceleração/freio bem baixos = escorrega e mantém o embalo.
@export var ice_accel := 7.0
@export var ice_decel := 1.6
## Lava na cratera do vulcão: dano por segundo.
@export var lava_dps := 30.0
@export var air_accel := 8.0

@export_group("Pulo e gravidade")
@export var gravity := 30.0
@export var jump_speed := 8.0
## Tempo máximo em que segurar o pulo mantém a subida (pulo variável).
@export var jump_hold_time := 0.12
@export var max_fall_speed := 20.0
@export var coyote_time := 0.1
@export var jump_buffer := 0.12

@export_group("Corpo")
@export var stand_height := 1.74
@export var crouch_height := 1.1
@export var prone_height := 0.6
@export var capsule_radius := 0.35
@export var max_slope_deg := 50.0
## Degrau mais alto que o personagem sobe andando (escadas, meio-fio, soleiras).
@export var step_height := 0.48
## Altura (do pé) acima da qual o acerto conta como cabeça, por postura.
@export var head_line_stand := 1.45
@export var head_line_crouch := 0.88
@export var head_line_prone := 0.42

@export_group("Queda")
@export var fall_damage_min_height := 8.0
@export var fall_damage_per_meter := 6.0
## Queda a partir desta altura (m): o personagem cai rolando.
@export var roll_min_height := 6.0
## Ritmo do rolamento (1 = velocidade original da animação).
@export var roll_speed := 1.15

@export_group("Salto do balão")
## Velocidade horizontal planando (analógico para frente) — dá para escolher onde cair.
@export var skydive_speed := 19.0
## Velocidade terminal (m/s) de barriga para baixo e mergulhando de cabeça.
@export var skydive_fall := 16.0
@export var skydive_dive_fall := 38.0
## Aceleração até a velocidade terminal (gravidade com arrasto).
@export var skydive_accel := 9.8
## Agilidade para mudar de direção no ar (m/s²).
@export var skydive_steer := 9.0

@export_group("Planador")
## Nome mantido para a mensagem de salto do MatchController.
@export var parachute_open_height := 90.0
@export var glider_min_height := 12.0
@export var glider_cooldown := 0.6
@export var glider_deploy_time := 0.4
@export var glider_speed := 17.0
@export var glider_fast_speed := 21.0
@export var glider_brake_speed := 2.0
@export var glider_fall := 5.0
@export var glider_fast_fall := 6.5
@export var glider_brake_fall := 4.0
@export var glider_dive_speed := 28.0
@export var glider_dive_fall := 15.0
@export var glider_accel := 24.0
## Velocidade angular em radianos por segundo.
@export var glider_turn := 1.65
