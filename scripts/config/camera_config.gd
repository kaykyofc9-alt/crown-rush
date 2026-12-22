class_name CameraConfig
extends Resource
## Câmera em 3ª pessoa (valores por cima do ombro).

@export var pivot_height := 1.75
@export var crouch_drop := 0.5
@export var prone_drop := 1.1
@export var shoulder_offset := 0.75
@export var arm_length := 2.6
@export var aim_arm_length := 0.95
## Mirando, a câmera chega perto e fica por cima do ombro direito (o personagem
## sai do centro e a mira fica livre ao lado da cabeça).
@export var aim_shoulder_offset := 0.62
@export var aim_drop := 0.14
@export var fov := 75.0
@export var fov_sprint := 80.0
@export var aim_fov := 55.0
@export var collision_margin := 0.15
@export var pitch_min := -70.0
@export var pitch_max := 70.0
@export var arm_lerp := 12.0
@export var fov_lerp := 10.0
@export var ship_orbit_distance := 32.0
