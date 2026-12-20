class_name DropShip
extends Node3D
## Dirigível-balão que cruza a ilha. Os personagens saltam dele.

signal finished

var start_point := Vector3.ZERO
var end_point := Vector3.ZERO
var speed := 32.0
var progress := 0.0       # 0..1
var running := false
var _length := 1.0
var _prop: Node3D

func setup(from: Vector3, to: Vector3, p_speed: float) -> void:
	start_point = from
	end_point = to
	speed = p_speed
	_length = from.distance_to(to)
	global_position = from
	look_at(to, Vector3.UP)
	_build()
	running = true

func _build() -> void:
	var env := SphereMesh.new()
	env.radius = 6.0
	env.height = 12.0
	var e := Toon.mesh_instance(env, Toon.mat(Color(1.0, 0.79, 0.24)), self, Vector3(0, 6, 0))
	e.scale = Vector3(1.0, 0.8, 1.7)
	var stripe := SphereMesh.new()
	stripe.radius = 6.05
	stripe.height = 3.0
	var s := Toon.mesh_instance(stripe, Toon.mat(Color(0.64, 0.3, 1.0)), self, Vector3(0, 6, 0))
	s.scale = Vector3(1.0, 0.8, 1.7)
	var basket := BoxMesh.new()
	basket.size = Vector3(3.0, 1.6, 5.0)
	Toon.mesh_instance(basket, Toon.mat(Color(0.75, 0.5, 0.3)), self, Vector3(0, -1.5, 0))
	var fin := PrismMesh.new()
	fin.size = Vector3(0.4, 3.0, 3.0)
	Toon.mesh_instance(fin, Toon.mat(Color(1, 0.54, 0.17)), self, Vector3(0, 8.0, 9.0))
	_prop = Node3D.new()
	_prop.position = Vector3(0, -1.0, 3.2)
	add_child(_prop)
	var blade := BoxMesh.new()
	blade.size = Vector3(3.2, 0.25, 0.08)
	Toon.mesh_instance(blade, Toon.mat(Color(0.3, 0.3, 0.38)), _prop)

func drop_position() -> Vector3:
	return global_position + Vector3(0, -4.0, 0)

func _process(delta: float) -> void:
	if _prop:
		_prop.rotation.z += delta * 25.0
	if not running:
		return
	progress = minf(progress + speed * delta / _length, 1.0)
	global_position = start_point.lerp(end_point, progress)
	if progress >= 1.0:
		running = false
		finished.emit()
		var tw := create_tween()
		tw.tween_property(self, "global_position", end_point + (end_point - start_point).normalized() * 250.0, 8.0)
		tw.tween_callback(queue_free)
