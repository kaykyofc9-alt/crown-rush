class_name Carga
extends RefCounted
## Ponto único para carga em segundo plano e tarefas em thread, com um modo "sem threads".
## O Galaxy A16 (Mali-G57) fechava na sala de espera com dezenas de erros
## "Array::_ref !success" (corrida de referência entre threads) que nunca aparecem no PC.
## Sem threads (padrão no Android nesta fase de diagnóstico): carrega com load() e roda a
## tarefa na hora, com a mesma interface de ResourceLoader/WorkerThreadPool.
## No PC: "-- --sem-threads" força o modo para testar.
static var threads := not OS.has_feature("android") and not ("--sem-threads" in OS.get_cmdline_user_args())
static var _prontos := {}      # caminho -> recurso (modo sem threads)
static var _id := -1

static func pedir(caminho: String) -> Error:
	if threads:
		return ResourceLoader.load_threaded_request(caminho, "", false)
	_fila[caminho] = true
	return OK

## Sem threads: no máximo um load() por quadro (os outros ficam "em andamento").
static var _fila := {}
static var _quadro := -1

static func estado(caminho: String) -> ResourceLoader.ThreadLoadStatus:
	if threads:
		return ResourceLoader.load_threaded_get_status(caminho)
	if _prontos.has(caminho):
		return ResourceLoader.THREAD_LOAD_LOADED
	if not _fila.has(caminho):
		return ResourceLoader.THREAD_LOAD_FAILED
	if Engine.get_process_frames() == _quadro:
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	_quadro = Engine.get_process_frames()
	_fila.erase(caminho)
	var r := load(caminho)
	if r == null:
		return ResourceLoader.THREAD_LOAD_FAILED
	_prontos[caminho] = r
	return ResourceLoader.THREAD_LOAD_LOADED

static func pegar(caminho: String) -> Resource:
	if threads:
		return ResourceLoader.load_threaded_get(caminho)
	var r: Resource = _prontos.get(caminho)
	_prontos.erase(caminho)
	return r

## Tarefa: em thread ou na hora (id negativo = já concluída).
static func tarefa(f: Callable, nome: String) -> int:
	if threads:
		return WorkerThreadPool.add_task(f, false, nome)
	f.call()
	_id -= 1
	return _id

static func concluida(id: int) -> bool:
	return id < 0 or WorkerThreadPool.is_task_completed(id)

static func esperar(id: int) -> void:
	if id >= 0:
		WorkerThreadPool.wait_for_task_completion(id)
