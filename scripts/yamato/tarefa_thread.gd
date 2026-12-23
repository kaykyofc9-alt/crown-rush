class_name TarefaThread
extends RefCounted
## Tarefa para o WorkerThreadPool sem lambda nem Array compartilhado: a thread recebe
## cópias próprias dos dados e grava o resultado num campo deste objeto. A thread principal
## só lê `resultado` depois de wait_for_task_completion.
## (No celular apareciam erros "Condition !success at Array::_ref" ao gerar a grama com um
## lambda que escrevia num Array capturado: sinal de corrida de referência entre threads.)
var _f: Callable
var _args: Array
var resultado = null

func _init(f: Callable, args: Array) -> void:
	_f = f
	_args = args

func rodar() -> void:
	resultado = _f.callv(_args)
