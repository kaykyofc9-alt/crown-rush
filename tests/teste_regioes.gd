extends Node3D
## Carrega, descarrega e recarrega o Porto de Aomori em cada qualidade gráfica e confere, com
## raios de física e pelas malhas na tela, que não há nada no céu nem peça fora do ladrilho.
## Uso: godot --headless --path . res://tests/teste_regioes.tscn
const AQUI := Vector3(-824, 6, -700)       ## lado de Aomori onde as casas antigas flutuavam
const LONGE := Vector3(700, 40, 700)
const TETO := 18.0                         ## acima disto só havia casa flutuando nesta área
var falhas := 0

func _ok(c: bool, t: String) -> void:
	falhas += 0 if c else 1
	print(("OK    " if c else "FALHA ") + t)

func _ready() -> void:
	for q in 4:
		var mapa := YamatoMap.new()
		add_child(mapa)
		mapa.build(load("res://config/match_yamato.tres"), 77, q)
		for volta in 2:
			for onde in [AQUI, LONGE, AQUI]:
				mapa.preload_around(onde)
				for k in 90:
					mapa.update_streaming(onde)
					await get_tree().physics_frame
			var ceu := 0
			var chao := 0
			var esp := get_world_3d().direct_space_state
			for x in range(-900, -740, 4):
				for z in range(-770, -630, 4):
					var r := PhysicsRayQueryParameters3D.create(Vector3(x, 120, z), Vector3(x, -20, z), 1)
					var h := esp.intersect_ray(r)
					if h.is_empty():
						continue
					chao += 1
					if h.position.y > maxf(TETO, mapa.height_at(x, z) + 14.0):
						ceu += 1
			var fora := 0
			var malhas := 0
			for mi: MeshInstance3D in mapa.find_children("*", "MeshInstance3D", true, false):
				if mi.mesh == null or not String(mi.mesh.resource_path).contains("/construcoes/"):
					continue
				malhas += 1
				var n := mi.mesh.resource_path.get_file().get_basename().split("_")
				var o := Vector2(int(n[1]), int(n[2])) * 125.0 - Vector2.ONE * 1500.0
				var ab := mi.mesh.get_aabb()
				if ab.size.length() > 0.0 and not Rect2(o, Vector2.ONE * 125.0).grow(150.0).encloses(Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z)):
					fora += 1
			_ok(chao > 1000 and ceu == 0, "qualidade %d volta %d: %d raios no chão, %d batem no céu" % [q, volta + 1, chao, ceu])
			_ok(malhas > 100 and fora == 0, "qualidade %d volta %d: %d malhas, %d fora do ladrilho" % [q, volta + 1, malhas, fora])
		mapa.queue_free()
		await get_tree().process_frame
	print("REGIOES_FIM falhas=%d" % falhas)
	get_tree().quit(1 if falhas else 0)
