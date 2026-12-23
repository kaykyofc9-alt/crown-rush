class_name CameraConfig
extends Resource
## Câmera em 3ª pessoa (orbital por cima do ombro, perto como nos BRs cartoon: o personagem
## ocupa a parte esquerda-central da tela). Valores de cada estado do personagem;
## os veículos usam PerfilCameraVeiculo. Distâncias em metros, ângulos em graus e
## "velocidades" de transição como taxa de 1 - exp(-v·dt) (independente do FPS:
## v = ln(10)/t leva ~90% do caminho em t segundos; 15 ≈ 0,15 s, 6 ≈ 0,4 s).

@export_group("Pivô e ombro")
## Altura do ponto que a câmera orbita (peito/ombro), acima dos pés.
@export var pivot_height := 1.6
@export var shoulder_offset := 0.55
@export var crouch_drop := 0.42
@export var prone_drop := 1.05
@export var slide_drop := 0.55

@export_group("Distância por estado")
## 0.10.4: ~17% mais perto (no celular o personagem parecia longe, ainda mais correndo).
@export var arm_length := 2.15
@export var arm_min := 1.7
@export var arm_max := 3.5
@export var sprint_length := 2.4
@export var crouch_length := 1.95
@export var prone_length := 1.9
@export var slide_length := 2.1
@export var air_length := 2.4
@export var dead_length := 4.5
@export var parachute_length := 4.5
@export var skydive_length := 4.5

@export_group("FOV")
@export var fov := 75.0
@export var fov_sprint := 78.0
@export var fov_slide := 78.0

@export_group("Mira por cima do ombro (ADS)")
## Mirando, a câmera chega perto e abre para o ombro direito (o personagem sai do centro
## e a mira fica livre ao lado da cabeça). Miras com ampliação usam fov_mira(zoom).
@export var aim_arm_length := 1.55
@export var aim_shoulder_offset := 0.72
@export var aim_drop := 0.1
@export var aim_fov := 55.0
## ~0,15 s para entrar/sair da mira.
@export var ads_speed := 15.0

@export_group("Transições")
## Troca de estado comum (correr, agachar, pular...): ~0,4 s.
@export var state_speed := 6.0
@export var fov_speed := 8.0
## Altura do pivô seguindo o personagem (degraus, agachar).
@export var pivot_speed := 14.0
## Veículo: entrar/sair (~0,3 s).
@export var vehicle_enter_speed := 8.0

@export_group("Limites e colisão")
## Olhar para cima até +70°, para baixo até -55°.
@export var pitch_min := -55.0
@export var pitch_max := 70.0
@export var collision_margin := 0.18
## Com obstáculo a câmera chega na hora; liberada, volta devagar (taxa).
@export var collision_return_speed := 3.5
## Câmera mais perto que isso do pivô: esconde o personagem (não enche a tela).
@export var hide_distance := 0.65

@export_group("Olho livre")
## Volta suave ao soltar o olho livre (taxa) e limite de giro para os lados.
@export var free_look_return := 7.0
@export var free_look_max_yaw := 165.0

@export_group("Nave")
@export var ship_orbit_distance := 32.0
