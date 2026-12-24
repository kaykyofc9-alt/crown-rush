class_name AimAssistDebug
extends Control
## Painel de desenvolvimento da assistência de mira (--debug-mira). Não existe na versão
## publicada: mostraria informação que o jogador não pode ter.

var _pc: PlayerController

static func ligar(pc: PlayerController, onde: Node) -> void:
	if not OS.is_debug_build() or not "--debug-mira" in OS.get_cmdline_user_args():
		return
	var camada := CanvasLayer.new()
	camada.layer = 90
	var d := AimAssistDebug.new()
	d._pc = pc
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	camada.add_child(d)
	onde.add_child(camada)

func _process(_d: float) -> void:
	queue_redraw()

func _draw() -> void:
	var a := _pc.assist
	var cam := _pc.rig.camera
	var c := size * 0.5
	var w := _pc.actor.inventory.held()
	var p: AimAssistProfile = AimAssistController.CFG.perfil(w.data.kind) if w else null
	if p != null and p.angulo_aquisicao > 0.0:
		var raio := tan(deg_to_rad(p.angulo_aquisicao)) / tan(deg_to_rad(cam.fov * 0.5)) * size.y * 0.5
		draw_arc(c, raio, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 1.0)
	var alvo := a.seletor.alvo
	if alvo != null:
		var q := cam.unproject_position(alvo.ponto_peito())
		draw_circle(q, 5.0, Color(0.2, 1.0, 0.4))
		draw_line(c, q, Color(0.2, 1.0, 0.4, 0.6), 1.0)
	var linhas := ["alvo: %s%s" % [alvo.display_name if alvo else "-", " (à vista)" if a.seletor.visivel else ""], "força %.2f   correção %.3f°" % [a.forca, a.correcao.length()],
		"sensibilidade %.2f / %.2f" % [a.resistencia.x, a.resistencia.y], "puxada %.2f° / %.2f°  solto %.0f%%%s" % [a.puxada.intencao, a.puxada.arrasto, a.puxada.fator * 100.0, "  NA CABEÇA" if a.na_cabeca else ""],
		"fuga %.0f%%   %d us" % [a.puxada.fuga * 100.0, a.custo_us]]
	draw_rect(Rect2(16, 150, 330, 112), Color(0, 0, 0, 0.55))
	for i in linhas.size():
		draw_string(ThemeDB.fallback_font, Vector2(26, 172 + i * 20), linhas[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
