class_name YamatoConstrucoes
extends Node3D
## Construções do Yamatō em ladrilhos de 125 m: versão leve de longe (caixas), versão
## completa perto (carregada em segundo plano). As colisões existem sempre (bots longe da
## câmera também precisam das paredes).
const L := preload("res://scripts/yamato/yamato_layout.gd")
const MK := preload("res://scripts/yamato/kit/materiais_kit.gd")
const TILE := 125.0
## Distância (m) para trocar para a versão completa, por qualidade (Baixo..Ultra).
const PERTO := [170.0, 240.0, 320.0, 420.0]
const LONGE := [900.0, 1300.0, 1800.0, 2400.0]

var quality := 1
var dir := ""
var loot_points: Array[Vector3] = []
var locais: Array[Node3D] = []
var municao := {}
var decor := {}
var carros := PackedFloat32Array()
var _tiles: Array = []
var _far := {}       # Vector2i -> MeshInstance3D
var _near := {}      # Vector2i -> MeshInstance3D
var _pend := {}      # caminho -> Vector2i
var _timer := 0.0

func setup(p_dir: String, p_quality: int) -> void:
	dir = p_dir
	quality = p_quality
	var d: Dictionary = FileAccess.open(dir + "construcoes.dat", FileAccess.READ).get_var()
	_tiles = d.tiles
	decor = d.decor
	carros = d.get("carros", PackedFloat32Array())
	for p in d.loot:
		loot_points.append(p)
	for t in d.far:
		var mi := MeshInstance3D.new()
		mi.mesh = MK.aplicar(load(dir + "construcoes/f_%02d_%02d.res" % [t.x, t.y]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = LONGE[quality]
		add_child(mi)
		_far[t] = mi
	_colisoes(d.colisoes)
	for registro in d.locais:
		var cena: Node3D = load("res://scenes/buildings/%s.tscn" % registro.tipo).instantiate()
		cena.position = registro.pos
		cena.rotation.y = registro.giro
		add_child(cena)
		cena.registrar(registro, LONGE[quality])
		locais.append(cena)
		for p: Vector3 in cena.loot:
			var mundo := cena.to_global(p)
			loot_points.append(mundo)
			# Nas salas, deixar a munição ao longo do corredor, longe da parede.
			municao[mundo] = cena.to_global(p + Vector3(0, 0, 0.75))

## Colisões das construções direto no servidor de física (sem nós): ~12 mil caixas
## viram poucos corpos estáticos. Bem mais rápido para carregar e mais leve na partida.
var _corpos: Array[RID] = []
var _formas := {}    # tamanho -> BoxShape3D (mantém as formas vivas)

func _colisoes(cols: Dictionary) -> void:
	var ps := PhysicsServer3D
	var espaco := get_world_3d().space
	for t in cols:
		var arr: PackedFloat32Array = cols[t]
		var corpo := ps.body_create()
		ps.body_set_mode(corpo, PhysicsServer3D.BODY_MODE_STATIC)
		ps.body_set_collision_layer(corpo, 1)
		ps.body_set_collision_mask(corpo, 0)
		for i in range(0, arr.size(), 15):
			var tam := Vector3(arr[i + 12], arr[i + 13], arr[i + 14])
			if tam.x < 0.05 or tam.y < 0.05 or tam.z < 0.05:
				continue
			var chave := tam.snapped(Vector3.ONE * 0.05)
			if not _formas.has(chave):
				var b := BoxShape3D.new()
				b.size = chave
				_formas[chave] = b
			var xf := Transform3D(Basis(Vector3(arr[i], arr[i + 1], arr[i + 2]), Vector3(arr[i + 3], arr[i + 4], arr[i + 5]),
				Vector3(arr[i + 6], arr[i + 7], arr[i + 8])), Vector3(arr[i + 9], arr[i + 10], arr[i + 11]))
			ps.body_add_shape(corpo, (_formas[chave] as Shape3D).get_rid(), xf)
		ps.body_set_space(corpo, espaco)
		_corpos.append(corpo)

func _exit_tree() -> void:
	for c in _corpos:
		PhysicsServer3D.free_rid(c)
	_corpos.clear()

func update_streaming(cam: Vector3, high: bool) -> void:
	# O mapa já limita a frequência. Atualizar inclusive no preload de um salto
	# de câmera, antes da cadência mais lenta dos ladrilhos.
	for cena in locais:
		cena.atualizar_visibilidade(cam, high, LONGE[quality])
	_timer -= get_process_delta_time()
	if _timer > 0.0:
		return
	_timer = 0.25
	var perto: float = PERTO[quality]
	for t in _tiles:
		var rect := Rect2(-L.MAP_SIZE * 0.5 + t.x * TILE, -L.MAP_SIZE * 0.5 + t.y * TILE, TILE, TILE)
		var p := Vector2(cam.x, cam.z)
		var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
		var d := p.distance_to(q)
		var quer := not high and d < perto
		if quer and not _near.has(t):
			var caminho := dir + "construcoes/n_%02d_%02d.res" % [t.x, t.y]
			if _pend.has(caminho):
				continue
			_pend[caminho] = t
			ResourceLoader.load_threaded_request(caminho, "", false)
		elif not quer and _near.has(t) and (high or d > perto + 60.0):
			_near[t].queue_free()
			_near.erase(t)
			if _far.has(t):
				_far[t].visible = true

func _poll(limite := 32) -> void:
	for caminho in _pend.keys():
		var st := ResourceLoader.load_threaded_get_status(caminho)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var t: Vector2i = _pend[caminho]
		_pend.erase(caminho)
		if st != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = MK.aplicar(ResourceLoader.load_threaded_get(caminho))
		add_child(mi)
		_near[t] = mi
		if _far.has(t):
			_far[t].visible = false
		limite -= 1
		if limite <= 0:
			break

func pending() -> bool:
	return not _pend.is_empty()
