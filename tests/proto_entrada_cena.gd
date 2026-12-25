extends Node
## Grava o protótipo no lobby, sem a interface. Uso: godot --write-movie x.avi --fixed-fps 60 ...
var m: Node
var e: ProtoEntradaBenny
var t := -1.0
var _cam0: Vector3
var _n := 0

func _ready() -> void:
	Perfil.personagem = "benny"
	m = load("res://scenes/main_menu.tscn").instantiate()
	add_child(m)
	for l in get_tree().root.find_children("*", "TelaCarregando", true, false):
		l.queue_free()
	await get_tree().create_timer(3.0).timeout
	for c in m.get_children():
		if c is CanvasLayer and c.layer >= 0:
			c.visible = false
	m.set_process(false)
	m._palco.position.x = 0.0
	m.personagem.rotation.y = 0.0
	_cam0 = m._cam.position
	e = ProtoEntradaBenny.new()
	m._palco.add_child(e)
	e.preparar(m.personagem)
	t = 0.0
	print("PROTO inicio_quadro=", Engine.get_process_frames())

func _process(delta: float) -> void:
	if t < 0.0:
		return
	e.avancar(t, delta)
	# câmera: aproxima devagar enquanto ele sai e treme no pouso
	var tremor := maxf(0.0, 1.0 - absf(t - ProtoEntradaBenny.POUSA - 0.08) / 0.28) * 0.018
	var recuo := 1.0 - smoothstep(2.0, 5.2, t)
	m._cam.position = _cam0 + Vector3(sin(t * 0.5) * 0.10 * recuo + sin(t * 71.0) * tremor, 0.10 * recuo + sin(t * 57.0) * tremor, 0.75 * recuo)
	m._cam.look_at(Vector3(0, lerpf(0.86, 0.95, recuo), 0), Vector3.UP)
	t += delta
	if t > ProtoEntradaBenny.FIM:
		get_tree().quit()
