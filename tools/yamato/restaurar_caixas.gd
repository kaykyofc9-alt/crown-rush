extends SceneTree
## Recupera as caixas de colisão das construções (paredes, peitoris, rampas das escadas) que
## tools/yamato/corrigir_mapa.gd apagou sem querer em 22/12 (gravava numa cópia do vetor).
## Usa o construcoes.dat antigo (do Git) e descarta só as caixas de objetos que saíram do mapa
## depois: as que estão onde a malha antiga tinha triângulos que a atual não tem mais.
## Uso: godot --headless --path . --script res://tools/yamato/restaurar_caixas.gd -- <pasta antiga> [--seco]
##   <pasta antiga>: construcoes.dat com as caixas e maps/yamato/construcoes/n_*.res de antes.
const DIR := "res://maps/yamato/"
const CEL := 2.0
var saiu := {}     # célula -> centros de triângulos que não existem mais
var ficou := {}    # célula -> centros de triângulos que continuam (só nos ladrilhos mudados)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var velho: Dictionary = FileAccess.open(args[0] + "/construcoes.dat", FileAccess.READ).get_var()
	var pasta := args[0] + "/maps/yamato/construcoes/"
	for arq in DirAccess.get_files_at(pasta):
		var agora := {}
		if ResourceLoader.exists(DIR + "construcoes/" + arq):
			for c: Vector3 in _centros(load(DIR + "construcoes/" + arq)):
				agora[Vector3i((c * 50.0).round())] = true
				_por(ficou, c)
		var n := 0
		for c: Vector3 in _centros(ResourceLoader.load(pasta + arq, "", ResourceLoader.CACHE_MODE_IGNORE)):
			if not _tem(agora, c):
				_por(saiu, c)
				n += 1
		if n > 0:
			print("  %s: %d triângulos a menos" % [arq, n])
	var novos := {}
	var total := 0
	var fora := 0
	for t in velho.colisoes:
		var a: PackedFloat32Array = velho.colisoes[t]
		var out := PackedFloat32Array()
		for i in range(0, a.size(), 15):
			total += 1
			var xf := Transform3D(Basis(Vector3(a[i], a[i + 1], a[i + 2]), Vector3(a[i + 3], a[i + 4], a[i + 5]), Vector3(a[i + 6], a[i + 7], a[i + 8])),
				Vector3(a[i + 9], a[i + 10], a[i + 11]))
			if _removida(xf, Vector3(a[i + 12], a[i + 13], a[i + 14])):
				fora += 1
			else:
				out.append_array(a.slice(i, i + 15))
		novos[t] = out
	print("CAIXAS antigas=%d fora=%d restauradas=%d" % [total, fora, total - fora])
	if not "--seco" in args:
		var d: Dictionary = FileAccess.open(DIR + "construcoes.dat", FileAccess.READ).get_var()
		d.colisoes = novos
		var f := FileAccess.open(DIR + "construcoes.dat", FileAccess.WRITE)
		f.store_var(d)
		f.close()
	quit()

func _centros(m: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array()
		if a[Mesh.ARRAY_INDEX] != null:
			idx = a[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			for i in range(0, v.size() - 2, 3):
				out.append((v[i] + v[i + 1] + v[i + 2]) / 3.0)
		else:
			for i in range(0, idx.size(), 3):
				out.append((v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0)
	return out

func _tem(tab: Dictionary, c: Vector3) -> bool:
	var k := Vector3i((c * 50.0).round())
	for x in [0, -1, 1]:
		for y in [0, -1, 1]:
			for z in [0, -1, 1]:
				if tab.has(k + Vector3i(x, y, z)):
					return true
	return false

func _por(g: Dictionary, c: Vector3) -> void:
	var k := Vector3i((c / CEL).floor())
	if not g.has(k):
		g[k] = []
	(g[k] as Array).append(c)

func _conta(g: Dictionary, xf: Transform3D, tam: Vector3, folga: float) -> int:
	var ab := (xf * AABB(-tam * 0.5, tam)).grow(folga)
	var inv := xf.affine_inverse()
	var m := tam * 0.5 + Vector3.ONE * folga
	var a := Vector3i((ab.position / CEL).floor())
	var b := Vector3i((ab.end / CEL).floor())
	var n := 0
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for z in range(a.z, b.z + 1):
				for c: Vector3 in g.get(Vector3i(x, y, z), []):
					var l := (inv * c).abs()
					if l.x <= m.x and l.y <= m.y and l.z <= m.z:
						n += 1
	return n

func _removida(xf: Transform3D, tam: Vector3) -> bool:
	for folga: float in [0.08, 1.0]:
		var s := _conta(saiu, xf, tam, folga)
		var f := _conta(ficou, xf, tam, folga)
		if s + f > 0:
			return s > f
	return false
