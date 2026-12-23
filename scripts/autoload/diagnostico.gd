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
		int(OS.get_memory_info().get("physical", 0)) / 1048576])
	marca("config qualidade=%d escala=%.2f sombras=%s vegetacao=%d grama=%d arvores=V%d fps_lim=%d" % [Settings.quality,
		Settings.render_scale, Settings.sombras, Settings.vegetacao, Settings.grama, Settings.versao_arvores, Settings.fps_limit])

func _ler_anterior() -> void:
	if not FileAccess.file_exists(ATUAL):
		return
	var txt := FileAccess.get_file_as_string(ATUAL).strip_edges()
	var linhas := txt.split("\n")
	var ultima := linhas[linhas.size() - 1] if linhas.size() > 0 else ""
	if ultima.begins_with(FIM) or ultima.begins_with(PAUSA) or txt.is_empty():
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
		if "ERROR" in l or "WARNING" in l or "SCRIPT" in l or "at:" in l or "Vulkan" in l or "memory" in l.to_lower():
			out.append(l.strip_edges().left(160))
	return "\n".join(out.slice(maxi(out.size() - 14, 0)))

func marca(t: String) -> void:
	if _arq == null:
		return
	_arq.store_line("%7.1f %s" % [Time.get_ticks_msec() / 1000.0, t])
	_arq.flush()

func mudar_fase(f: String) -> void:
	fase = f
	marca("fase " + f)

func _process(delta: float) -> void:
	_t += delta
	if _t < 1.0:
		return
	_t = 0.0
	marca("%s fps=%d mem=%dMB vram=%dMB draw=%d prim=%dk nos=%d" % [fase, Engine.get_frames_per_second(),
		int(OS.get_static_memory_usage()) / 1048576,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		get_tree().get_node_count()])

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
