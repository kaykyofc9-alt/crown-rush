class_name YamatoGrama
extends Node3D
## Grama e vegetação rasteira do Yamatō: chunks de 40 m em volta da câmera, um MultiMesh
## por tipo de tufo em cada chunk (poucas chamadas, recorte por AABB do chunk).
##  - Distribuição calculada em thread (GramaGerador), envio à GPU limitado por quadro.
##  - LOD 0 perto (tufo completo), LOD 1 (malha simples, 40% dos tufos), LOD 2 (malha
##    simples, 18% dos tufos, só as manchas e touceiras se leem de longe); no fim do
##    alcance o shader afunda os tufos; além disso a cor do terreno faz o papel da grama.
##  - Qualidade (Baixo..Ultra) muda densidade, alcance, vento e interação sem reiniciar.
##  - Qualidade adaptativa opcional: com FPS baixo sustentado reduz alcance e densidade.
## Só visual e local: não tem colisão nem vai pela rede.
const L := preload("res://scripts/yamato/yamato_layout.gd")
const D := preload("res://scripts/yamato/grama/grama_dados.gd")
const Malhas := preload("res://scripts/yamato/grama/grama_malhas.gd")
const Gerador := preload("res://scripts/yamato/grama/grama_gerador.gd")
const CHUNKS := int(L.MAP_SIZE / D.CHUNK)

var quality := 1
var _dados := {}
var _mat: ShaderMaterial
var _chunks := {}        # Vector2i -> {"no": Node3D, "mmis": {tipo: MultiMeshInstance3D}, "qtd": {tipo: int}, "lod": int}
var _tarefas := {}       # Vector2i -> [id da tarefa, resultado (Array de 1)]
var _prontos: Array = [] # [chunk, resultado]
var _cam := Vector3.ZERO
var _alto := false
var fator := 1.0         # qualidade adaptativa (1 = total)
var _t_baixo := 0.0
var _t_alto := 0.0
var auto := true
## Teste A/B de desempenho: "-- --sem-grama" na linha de comando não gera nada.
var desligada := "--sem-grama" in OS.get_cmdline_user_args()
var alvo_fps := 60.0

func setup(map: YamatoMap, p_quality: int) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var n := L.GRID + 1
	_dados = {
		"h": map._h, "n": n,
		"splat": FileAccess.get_file_as_bytes("res://maps/yamato/splat.bin"),
		"estrada": FileAccess.get_file_as_bytes("res://maps/yamato/estrada_mascara.bin"),
		"rio": FileAccess.get_file_as_bytes("res://maps/yamato/rio_nivel.bin").to_float32_array(),
		"mascara": _mascara(),
		"aneis": [],
		"ruido": _bytes(map._ruido, 256),
		"bioma": _bytes(map._mat_terreno.get_shader_parameter("bioma_chao"), 512),
	}
	for id in D.SUSUKI_POIS:
		var poi: Dictionary = L.POIS[id]
		_dados.aneis.append([L.px(poi.px), float(poi.r) + D.SUSUKI_ANEL.x, float(poi.r) + D.SUSUKI_ANEL.y])
	L.pesos_bioma(0.0, 0.0)   # cria o ruído dos biomas aqui (as threads só leem)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://scripts/yamato/grama/grama.gdshader")
	aplicar_qualidade(p_quality)

static func _mascara() -> PackedByteArray:
	var caminho := "res://maps/yamato/grama_mascara.bin"
	if not FileAccess.file_exists(caminho):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(caminho).decompress(3000 * 3000 / 8, FileAccess.COMPRESSION_ZSTD)

static func _bytes(tex: Texture2D, lado: int) -> PackedByteArray:
	if tex == null:
		return PackedByteArray()
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != lado:
		img.resize(lado, lado)
	return img.get_data()

## Troca a qualidade na hora. A densidade gerada muda: os chunks são refeitos aos poucos.
func aplicar_qualidade(q: int) -> void:
	var mudou_dens := q != quality and not _chunks.is_empty()
	quality = clampi(q, 0, 3)
	_mat.set_shader_parameter("vento", D.VENTO[quality])
	_mat.set_shader_parameter("empurrar", 1.0 if D.INTERACAO[quality] else 0.0)
	_atualizar_alcance()
	if mudou_dens:
		limpar()

func _raio() -> float:
	return D.RAIO[quality] * fator

func _atualizar_alcance() -> void:
	if _mat == null:            # servidor: sem grama
		return
	_mat.set_shader_parameter("alcance", _raio())

func limpar() -> void:
	for c in _chunks.keys():
		_chunks[c].no.queue_free()
	_chunks.clear()
	_prontos.clear()

func update_streaming(cam: Vector3, high: bool) -> void:
	_cam = cam
	_alto = high or desligada
	if _alto:
		if not _chunks.is_empty():
			limpar()
		return
	var raio := _raio()
	var c0 := Vector2i(floori((cam.x - raio + L.MAP_SIZE * 0.5) / D.CHUNK), floori((cam.z - raio + L.MAP_SIZE * 0.5) / D.CHUNK))
	var c1 := Vector2i(floori((cam.x + raio + L.MAP_SIZE * 0.5) / D.CHUNK), floori((cam.z + raio + L.MAP_SIZE * 0.5) / D.CHUNK))
	var p := Vector2(cam.x, cam.z)
	var quer: Array[Vector2i] = []
	for cz in range(maxi(c0.y, 0), mini(c1.y, CHUNKS - 1) + 1):
		for cx in range(maxi(c0.x, 0), mini(c1.x, CHUNKS - 1) + 1):
			if _dist(Vector2i(cx, cz), p) < raio:
				quer.append(Vector2i(cx, cz))
	# fora do raio (com folga): sai
	for c in _chunks.keys():
		var d := _dist(c, p)
		if d > raio + D.CHUNK * 0.5:
			_chunks[c].no.queue_free()
			_chunks.erase(c)
		else:
			_lod(c, d)
	# pedir os que faltam, do mais perto para o mais longe (até 4 threads ao mesmo tempo)
	quer.sort_custom(func(a, b): return _dist(a, p) < _dist(b, p))
	var dens: float = D.DENSIDADE[quality]
	for c in quer:
		if _tarefas.size() >= (4 if Carga.threads else 1):
			break
		if _chunks.has(c) or _tarefas.has(c) or _na_fila(c):
			continue
		var tarefa := TarefaThread.new(Gerador.gerar, [_dados_thread(), c, dens])
		var id := Carga.tarefa(tarefa.rodar, "grama")
		_tarefas[c] = [id, tarefa]

## Cópia rasa do dicionário por tarefa: os Packed*Array são copiados só na escrita (aqui
## ninguém escreve) e os anéis (Array de Arrays) ganham cópia profunda própria.
func _dados_thread() -> Dictionary:
	var d := _dados.duplicate(false)
	d.aneis = (_dados.aneis as Array).duplicate(true)
	return d

func _na_fila(c: Vector2i) -> bool:
	for r in _prontos:
		if r[0] == c:
			return true
	return false

func _dist(c: Vector2i, p: Vector2) -> float:
	var r := Rect2(-L.MAP_SIZE * 0.5 + c.x * D.CHUNK, -L.MAP_SIZE * 0.5 + c.y * D.CHUNK, D.CHUNK, D.CHUNK)
	return p.distance_to(Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y)))

func _process(delta: float) -> void:
	# tarefas concluídas -> fila; a fila sobe para a GPU aos poucos
	for c in _tarefas.keys():
		var t: Array = _tarefas[c]
		if Carga.concluida(t[0]):
			Carga.esperar(t[0])
			_tarefas.erase(c)
			if not _alto:
				_prontos.append([c, (t[1] as TarefaThread).resultado])
	var feitos := 0
	while not _prontos.is_empty() and feitos < D.MONTAR_POR_QUADRO:
		var r: Array = _prontos.pop_front()
		if not _chunks.has(r[0]) and _dist(r[0], Vector2(_cam.x, _cam.z)) < _raio() + D.CHUNK * 0.5:
			_montar(r[0], r[1])
			feitos += 1
	# interação com o personagem local
	if D.INTERACAO[quality]:
		var cam := get_viewport().get_camera_3d()
		if cam and cam.get("target") is Node3D:
			_mat.set_shader_parameter("jogador", (cam.get("target") as Node3D).global_position)
		elif cam and cam.get_parent() and cam.get_parent().get("target") is Node3D:
			_mat.set_shader_parameter("jogador", (cam.get_parent().get("target") as Node3D).global_position)
	_adaptar(delta)

func _montar(c: Vector2i, r: Dictionary) -> void:
	var no := Node3D.new()
	no.name = "Grama_%d_%d" % [c.x, c.y]
	add_child(no)
	var info := {"no": no, "mmis": {}, "qtd": {}, "lod": -1}
	var y: Vector2 = r.y
	var o := Vector3(-L.MAP_SIZE * 0.5 + c.x * D.CHUNK, 0, -L.MAP_SIZE * 0.5 + c.y * D.CHUNK)
	for tipo in r:
		if typeof(tipo) != TYPE_INT:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Malhas.malha(tipo, 0)
		mm.instance_count = r[tipo][1]
		mm.buffer = r[tipo][0]
		# AABB do chunk com folga para o vento e a altura dos tufos
		mm.custom_aabb = AABB(Vector3(o.x - 1.0, y.x - 0.5, o.z - 1.0), Vector3(D.CHUNK + 2.0, y.y - y.x + 2.2, D.CHUNK + 2.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		no.add_child(mmi)
		info.mmis[tipo] = mmi
		info.qtd[tipo] = r[tipo][1]
	_chunks[c] = info
	_lod(c, _dist(c, Vector2(_cam.x, _cam.z)))

func _lod(c: Vector2i, d: float) -> void:
	var info: Dictionary = _chunks[c]
	var r := _raio()
	var lod := 0 if d < r * D.LOD0_FRAC[quality] else (1 if d < r * D.LOD2_FRAC else 2)
	var dens: float = fator * [1.0, D.LOD1_DENS, D.LOD2_DENS][lod]
	if info.lod == lod and is_equal_approx(info.get("dens", -1.0), dens):
		return
	info.lod = lod
	info.dens = dens
	for tipo in info.mmis:
		var mm: MultiMesh = info.mmis[tipo].multimesh
		mm.mesh = Malhas.malha(tipo, mini(lod, 1))
		mm.visible_instance_count = maxi(1, int(info.qtd[tipo] * dens))

## Qualidade adaptativa com histerese: só ajusta depois de segundos de FPS baixo/sobrando.
func _adaptar(delta: float) -> void:
	if not auto:
		if fator != 1.0:
			fator = 1.0
			_atualizar_alcance()
		return
	var fps := Engine.get_frames_per_second()
	if fps < alvo_fps * 0.85:
		_t_baixo += delta
		_t_alto = 0.0
	elif fps > alvo_fps * 0.97:
		_t_alto += delta
		_t_baixo = 0.0
	else:
		_t_baixo = 0.0
		_t_alto = 0.0
	if _t_baixo > D.ADAPT_BAIXA_S and fator > D.ADAPT_MIN:
		fator = maxf(D.ADAPT_MIN, fator - D.ADAPT_PASSO)
		_t_baixo = 0.0
		_atualizar_alcance()
		_relod()
	elif _t_alto > D.ADAPT_SOBE_S and fator < 1.0:
		fator = minf(1.0, fator + D.ADAPT_PASSO * 0.5)
		_t_alto = 0.0
		_atualizar_alcance()
		_relod()

func _relod() -> void:
	var p := Vector2(_cam.x, _cam.z)
	for c in _chunks:
		_lod(c, _dist(c, p))

## Números para teste e para o modo debug.
func estatisticas() -> Dictionary:
	var inst := 0
	var tris := 0
	var chamadas := 0
	for c in _chunks:
		var info: Dictionary = _chunks[c]
		for tipo in info.mmis:
			var mm: MultiMesh = info.mmis[tipo].multimesh
			inst += mm.visible_instance_count
			tris += mm.visible_instance_count * mm.mesh.get_faces().size() / 3
			chamadas += 1
	return {"chunks": _chunks.size(), "instancias": inst, "triangulos": tris, "chamadas": chamadas, "fator": fator, "pendentes": _tarefas.size() + _prontos.size()}
