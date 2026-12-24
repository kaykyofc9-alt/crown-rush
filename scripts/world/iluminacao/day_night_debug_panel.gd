class_name DayNightDebugPanel
extends CanvasLayer
## Painel de teste do dia e noite (F8). Só é criado em versão de desenvolvimento.
var _g: DayNightCycleManager
var _l: Label
var _caixa: PanelContainer

func setup(g: DayNightCycleManager) -> void:
	_g = g
	layer = 90
	_caixa = Tema.painel(10)
	_caixa.position = Vector2(12, 90)
	_caixa.visible = false
	add_child(_caixa)
	var v := VBoxContainer.new()
	_caixa.add_child(v)
	_l = Tema.rotulo("", 18)
	v.add_child(_l)
	for linha in [
			[["-1 h", func() -> void: _g.definir_hora(_g.current_hour - 1.0)], ["+1 h", func() -> void: _g.definir_hora(_g.current_hour + 1.0)], ["Pausar", func() -> void: _g.pausar(not _g.pausado())]],
			[["1x", func() -> void: _g.definir_velocidade(1.0)], ["10x", func() -> void: _g.definir_velocidade(10.0)], ["60x", func() -> void: _g.definir_velocidade(60.0)]],
			[["06h", func() -> void: _g.definir_hora(6.2)], ["12h", func() -> void: _g.definir_hora(12.0)], ["18h", func() -> void: _g.definir_hora(17.9)], ["00h", func() -> void: _g.definir_hora(0.0)]]]:
		var h := HBoxContainer.new()
		v.add_child(h)
		for b in linha:
			var bt := Button.new()
			bt.text = b[0]
			bt.focus_mode = Control.FOCUS_NONE
			bt.pressed.connect(b[1])
			h.add_child(bt)
	var t := Timer.new()
	t.wait_time = 0.25
	t.autostart = true
	t.timeout.connect(func() -> void:
		if _caixa.visible:
			_l.text = "%02d:%02d  %s%s" % [int(_g.current_hour), int(fmod(_g.current_hour, 1.0) * 60.0), _g.nome_fase(), "  (parado)" if _g.pausado() else ""])
	add_child(t)

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F8:
		_caixa.visible = not _caixa.visible
