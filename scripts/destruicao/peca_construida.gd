class_name PecaConstruida
extends DestructiblePiece
## Peça levantada por um personagem: nasce com parte da vida e "cresce" até a vida total
## (madeira rápido, metal devagar), com uma animação curta de subir.

var dono: Actor
var _cresce := 0.0
var _tempo := 1.0
static var _todas: Array[PecaConstruida] = []

func _ready() -> void:
	super._ready()
	_tempo = DestruicaoDados.TEMPO_CONSTRUCAO[material_type]
	hp = max_hp * DestruicaoDados.VIDA_INICIAL
	_cresce = 0.0
	add_to_group("construida")
	_todas.append(self)
	# limite de peças no mapa: a mais antiga some (desempenho no celular)
	while _todas.size() > DestruicaoDados.MAX_PECAS_CONSTRUIDAS:
		var velha: PecaConstruida = _todas.pop_front()
		if is_instance_valid(velha) and not velha.destruida:
			velha.destroy()
	if visual:
		visual.scale = Vector3(1, 0.05, 1)
		var tw := create_tween()
		tw.tween_property(visual, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _exit_tree() -> void:
	_todas.erase(self)
	super._exit_tree()

func _process(delta: float) -> void:
	if destruida or _cresce >= 1.0:
		set_process(false)
		return
	var antes := _cresce
	_cresce = minf(_cresce + delta / _tempo, 1.0)
	hp = minf(hp + max_hp * (1.0 - DestruicaoDados.VIDA_INICIAL) * (_cresce - antes), max_hp)

static func total() -> int:
	return _todas.size()
