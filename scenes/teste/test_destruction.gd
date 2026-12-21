extends Node3D
## Cena de teste da destruição (TestDestruction.tscn): chão estático + torre de blocos.
## PC: arraste com o botão direito para girar a câmera, roda do mouse = zoom,
##     clique esquerdo = golpe de picareta onde o mouse aponta (com ponto fraco),
##     1 / 2 = destrói a base da coluna A / B, R = recomeça.
## Celular: arraste para girar, toque = golpe.

const DANO := 55.0
@onready var cam: Camera3D = $Camera3D
@onready var info: Label = $UI/Info
var ponto_fraco: PontoFraco
var _yaw := 0.6
var _pitch := -0.35
var _dist := 22.0
var _arrastando := false
var _moveu := 0.0

func _ready() -> void:
	ponto_fraco = PontoFraco.new()
	add_child(ponto_fraco)
	BuildingGridManager.collapse_started.connect(func(n: int) -> void:
		print("DESMORONOU em cadeia: %d peças" % n))
	_atualizar_cam()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_arrastando = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(_dist - 1.5, 6.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(_dist + 1.5, 45.0)
		elif e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			golpear(e.position)
	elif e is InputEventMouseMotion and _arrastando:
		_girar(e.relative)
	elif e is InputEventScreenDrag:
		_moveu += e.relative.length()
		_girar(e.relative)
	elif e is InputEventScreenTouch:
		if e.pressed:
			_moveu = 0.0
		elif _moveu < 12.0:
			golpear(e.position)
	elif e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_1:
				_destruir(Vector3i(0, 0, 0))
			KEY_2:
				_destruir(Vector3i(3, 0, 0))
			KEY_R:
				get_tree().reload_current_scene()

func _girar(rel: Vector2) -> void:
	_yaw -= rel.x * 0.006
	_pitch = clampf(_pitch - rel.y * 0.006, -1.3, 0.2)
	_atualizar_cam()

func _atualizar_cam() -> void:
	var alvo := Vector3(3.5, 4.0, 2.0)
	cam.position = alvo + Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch) * Vector3(0, 0, _dist)
	cam.look_at(alvo)

func _destruir(c: Vector3i) -> void:
	var p := BuildingGridManager.get_piece(c)
	if p:
		p.destroy()

## Golpe de picareta pelo ponto da tela (mesma lógica do jogo: ponto fraco dobra o dano).
func golpear(tela: Vector2) -> void:
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + d * 200.0))
	if hit.is_empty() or not (hit.collider is DestructiblePiece):
		return
	var pc := hit.collider as DestructiblePiece
	var critico := ponto_fraco.golpe(pc, -1, hit.position, hit.normal, space)
	var feito := pc.take_damage(DANO, critico)
	print("golpe: %s %s dano=%.0f vida=%.0f/%.0f%s" % [pc.nome(), pc.grid_coordinates, feito, maxf(pc.hp, 0.0), pc.max_hp, "  PONTO FRACO!" if critico else ""])
	if pc.destruida:
		ponto_fraco.esconder()

func _process(_delta: float) -> void:
	var m := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(m)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + cam.project_ray_normal(m) * 200.0))
	var alvo := ""
	if hit and hit.collider is DestructiblePiece:
		var pc := hit.collider as DestructiblePiece
		alvo = "\nMirando: %s %s  vida %d/%d" % [pc.nome(), pc.grid_coordinates, ceili(maxf(pc.hp, 0.0)), roundi(pc.max_hp)]
	info.text = "Peças na grade: %d%s\nClique = picareta · 1/2 = base da coluna A/B · R = recomeçar · botão direito = girar" % [BuildingGridManager.total_pecas(), alvo]
