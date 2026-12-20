class_name WeaponModels
extends RefCounted
## Modelos low-poly das armas, montados com caixas e cilindros (originais).

static func build(data: WeaponData) -> Node3D:
	var n := Node3D.new()
	var main := Toon.mat(data.color)
	var dark := Toon.mat(Color(0.18, 0.18, 0.24))
	var length := 0.55
	var body := Vector3(0.09, 0.12, 0.45)
	match data.kind:
		WeaponData.Kind.SMG:
			body = Vector3(0.09, 0.13, 0.34)
			length = 0.42
		WeaponData.Kind.SHOTGUN:
			body = Vector3(0.11, 0.12, 0.55)
			length = 0.7
		WeaponData.Kind.SNIPER:
			body = Vector3(0.08, 0.1, 0.75)
			length = 0.95
		WeaponData.Kind.PISTOL:
			body = Vector3(0.07, 0.11, 0.2)
			length = 0.24
		WeaponData.Kind.MELEE:
			var handle := CylinderMesh.new()
			handle.top_radius = 0.03
			handle.bottom_radius = 0.03
			handle.height = 0.6
			var h := Toon.mesh_instance(handle, dark, n, Vector3(0, 0, 0.25))
			h.rotation.x = PI * 0.5
			var head := BoxMesh.new()
			head.size = Vector3(0.18, 0.18, 0.3)
			Toon.mesh_instance(head, main, n, Vector3(0, 0, 0.55))
			var mz := Marker3D.new()
			mz.name = "Muzzle"
			mz.position = Vector3(0, 0, 0.6)
			n.add_child(mz)
			return n
	var b := BoxMesh.new()
	b.size = body
	Toon.mesh_instance(b, main, n, Vector3(0, 0.02, body.z * 0.5))
	var grip := BoxMesh.new()
	grip.size = Vector3(0.06, 0.14, 0.07)
	var g := Toon.mesh_instance(grip, dark, n, Vector3(0, -0.08, 0.04))
	g.rotation.x = 0.3
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.025
	barrel.bottom_radius = 0.025
	barrel.height = length - body.z + 0.1
	var bm := Toon.mesh_instance(barrel, dark, n, Vector3(0, 0.04, body.z + barrel.height * 0.5 - 0.05))
	bm.rotation.x = PI * 0.5
	if data.kind == WeaponData.Kind.SNIPER or data.kind == WeaponData.Kind.RIFLE:
		var scope := CylinderMesh.new()
		scope.top_radius = 0.035
		scope.bottom_radius = 0.035
		scope.height = 0.22
		var s := Toon.mesh_instance(scope, dark, n, Vector3(0, 0.12, body.z * 0.45))
		s.rotation.x = PI * 0.5
	if data.kind != WeaponData.Kind.PISTOL:
		var mag := BoxMesh.new()
		mag.size = Vector3(0.05, 0.16, 0.08)
		Toon.mesh_instance(mag, dark, n, Vector3(0, -0.1, body.z * 0.6))
	var mz2 := Marker3D.new()
	mz2.name = "Muzzle"
	mz2.position = Vector3(0, 0.04, length)
	n.add_child(mz2)
	return n
