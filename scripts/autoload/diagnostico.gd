extends Node
## Diagnóstico de crash no celular (sem cabo nem PC por perto).
## Grava a cada segundo um registro curto em user://diag_atual.txt (fase, FPS, memória, draw calls).
## Se o jogo fechar sem passar por uma saída normal, na próxima abertura o registro vira
## user://diag_crash.txt e o menu mostra as últimas linhas (com o log do motor) para copiar.
const ATUAL := "user://diag_atual.txt"
const CRASH := "user://diag_crash.txt"
const FIM := "== FIM_LIMPO"
const PAUSA := "== PAUSADO"

var fase := "menu"
## Texto do último crash (vazio = a sessão anterior terminou bem). O menu mostra uma vez.
var crash_texto := ""
var _arq: FileAccess
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ler_anterior()
	_arq = FileAccess.open(ATUAL, FileAccess.WRITE)
	marca("inicio v%s %s | %s | %s | ram %d MB" % [ProjectSettings.get_setting("application/config/version", "?"),
		OS.get_name(), OS.get_model_name(), RenderingServer.get_video_adapter_name(),
		_proc_kb("/proc/meminfo", "MemTotal:") / 1024])
	marca("config qualidade=%d escala=%.2f sombras=%s vegetacao=%d grama=%d arvores=V%d fps_lim=%d threads=%s" % [Settings.quality,
		Settings.render_scale, Settings.sombras, Settings.vegetacao, Settings.grama, Settings.versao_arvores, Settings.fps_limit, Carga.threads])

func _ler_anterior() -> void:
	if not FileAccess.file_exists(ATUAL):
		return
	var txt := FileAccess.get_file_as_string(ATUAL).strip_edges()
	var linhas := txt.split("\n")
	var ultima := linhas[linhas.size() - 1] if linhas.size() > 0 else ""
	# cada linha começa com a hora: a marca fica no fim dela
	if ultima.ends_with(FIM) or ultima.ends_with(PAUSA) or txt.is_empty():
		return
	var motor := _log_motor_anterior()
	var ini := maxi(linhas.size() - 30, 0)
	crash_texto = "\n".join(linhas.slice(ini)) + ("\n--- motor ---\n" + motor if motor != "" else "")
	var f := FileAccess.open(CRASH, FileAccess.WRITE)
	if f:
		f.store_string(txt + "\n--- motor ---\n" + motor)

## Erros e avisos do log do motor da sessão anterior (o Godot renomeia o log ao abrir).
func _log_motor_anterior() -> String:
	var d := DirAccess.open("user://logs")
	if d == null:
		return ""
	var nomes: Array = []
	for n in d.get_files():
		if n.begins_with("godot") and n != "godot.log":
			nomes.append(n)
	if nomes.is_empty():
		return ""
	nomes.sort()
	var linhas := FileAccess.get_file_as_string("user://logs/" + str(nomes[-1])).split("\n")
	var out: PackedStringArray = []
	for l in linhas:
		var marca_diag := l.begins_with("[diag]") and not " fps=" in l
		if marca_diag or "ERROR" in l or "WARNING" in l or "SCRIPT" in l or "at:" in l or "Vulkan" in l or "memory" in l.to_lower():
			out.append(l.strip_edges().left(160))
	# erros repetidos viram uma linha só (com a contagem)
	var curto: PackedStringArray = []
	var rep := 0
	for i in out.size():
		if i > 1 and out[i] == out[i - 2] and not out[i].begins_with("[diag]"):
			rep += 1
			continue
		if rep > 0:
			curto.append("   (repetiu %dx)" % (rep / 2))
			rep = 0
		curto.append(out[i])
	if rep > 0:
		curto.append("   (repetiu %dx)" % (rep / 2))
	return "\n".join(curto.slice(maxi(curto.size() - 24, 0)))

## Lê um valor em kB de /proc (Android/Linux). 0 se não der.
static func _proc_kb(arquivo: String, chave: String) -> int:
	var f := FileAccess.open(arquivo, FileAccess.READ)
	if f == null:
		return 0
	while not f.eof_reached():
		var l := f.get_line()
		if l.begins_with(chave):
			return int(l.substr(chave.length()).strip_edges().split(" ")[0])
	return 0

## "eco" = também no log do motor. A linha de cada segundo vai sem eco: só o print custava ~12 ms no
## PC (e a releitura do log mais um tanto): o jogo engasgava ~28 ms a cada segundo.
func marca(t: String, eco := true) -> void:
	if _arq == null:
		return
	var linha := "%7.1f %s" % [Time.get_ticks_msec() / 1000.0, t]
	_arq.store_line(linha)
	_arq.flush()
	if eco:
		print("[diag]" + linha)   # aparece no log do motor junto dos erros (para saber quando foi)

## Últimas linhas do registro desta sessão (para copiar pelas Configurações).
func texto_atual(linhas := 60) -> String:
	var txt := FileAccess.get_file_as_string(ATUAL).strip_edges()
	var ls := txt.split("\n")
	return "\n".join(ls.slice(maxi(ls.size() - linhas, 0)))

func mudar_fase(f: String) -> void:
	fase = f
	marca("fase " + f)

func _process(delta: float) -> void:
	_t += delta
	if _t < 1.0:
		return
	_t = 0.0
	# os erros do motor só são contados fora da partida; o log inteiro entra no relatório de crash
	var erros := _erros_novos() if fase == "menu" else 0
	# memória real do processo (VmRSS) e o que o sistema ainda tem livre (MemAvailable)
	marca("%s fps=%d mem=%dMB livre=%dMB vram=%dMB draw=%d prim=%dk nos=%d" % [fase, Engine.get_frames_per_second(),
		_proc_kb("/proc/self/status", "VmRSS:") / 1024, _proc_kb("/proc/meminfo", "MemAvailable:") / 1024,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		get_tree().get_node_count()] + _camera_txt() + (" ERROS_MOTOR+%d" % erros if erros > 0 else ""), false)

## Estado da câmera de jogo: estado, distância real até o alvo, lateral, FOV e tela.
func _camera_txt() -> String:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.get_parent() == null or cam.get_parent().get_parent() == null:
		return ""
	var rig := cam.get_parent().get_parent()
	if rig.get("estado") == null:
		return ""
	var alvo = rig.get("target")
	var d := -1.0
	if alvo is Node3D and is_instance_valid(alvo):
		d = cam.global_position.distance_to((alvo as Node3D).global_position + Vector3.UP * 1.6)
	var vp := get_viewport().get_visible_rect().size
	return " cam=%d d=%.2f pos=(%.2f,%.2f) fov=%.0f tela=%dx%d estado_ator=%s" % [int(rig.get("estado")), d,
		cam.position.x, cam.position.z, cam.fov, vp.x, vp.y, str(alvo.get("state")) if alvo is Object and is_instance_valid(alvo) else "-"]

## Erros do motor desde a última leitura: lê só o que foi acrescentado ao log atual.
var _log_pos := 0
func _erros_novos() -> int:
	var f := FileAccess.open("user://logs/godot.log", FileAccess.READ)
	if f == null:
		return 0
	var tam := f.get_length()
	if tam < _log_pos:
		_log_pos = 0
	if tam == _log_pos:
		return 0
	f.seek(_log_pos)
	var txt := f.get_buffer(mini(tam - _log_pos, 262144)).get_string_from_utf8()
	_log_pos = tam
	return txt.count("ERROR:")

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_PREDELETE:
			marca(FIM)
		NOTIFICATION_APPLICATION_PAUSED:
			marca(PAUSA)
		NOTIFICATION_APPLICATION_RESUMED:
			marca("== voltou")
		NOTIFICATION_OS_MEMORY_WARNING:
			marca("!! AVISO DE MEMÓRIA BAIXA do sistema")
