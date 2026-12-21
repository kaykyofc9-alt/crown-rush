class_name GhostRig
extends Node3D
## Animação procedural do Ghost sobre o esqueleto próprio (22 ossos, ver tools/ghost).
## Nada de clipes prontos: cada quadro calcula quadril, coluna, cabeça e IK de dois ossos
## para braços e pernas. O IK alinha o plano da junta (cotovelo/joelho) com o plano de
## repouso, então os segmentos giram como peças rígidas: sem torção e sem "borracha".
## Espaço do personagem: olha para +Z, esquerda = +X, pés em y = 0.

const CENA_JOGADOR := "res://assets/ghost/ghost_jogador.scn"
const CENA_BOT := "res://assets/ghost/ghost_bot.scn"

const HIPS := 0
const SPINE := 1
const SPINE1 := 2
const SPINE2 := 3
const NECK := 4
const HEAD := 5
const L_SH := 6
const L_ARM := 7
const L_FORE := 8
const L_HAND := 9
const R_SH := 10
const R_ARM := 11
const R_FORE := 12
const R_HAND := 13
const L_UP := 14
const L_LEG := 15
const L_FOOT := 16
const L_TOE := 17
const R_UP := 18
const R_LEG := 19
const R_FOOT := 20
const R_TOE := 21

# cor de referência da roupa (skin padrão) para a troca de cor
const BASE_HSV := Vector3(0.758, 0.71, 0.62)

static var _cenas := {}
static var _mats := {}
static var _shader: Shader

var skel: Skeleton3D
var corpo: MeshInstance3D
var _pai := PackedInt32Array()
var _off: Array[Vector3] = []     # origem de repouso de cada osso (relativa ao pai)
var G: Array[Transform3D] = []    # transformações globais (espaço do personagem) do quadro

# ---------------------------------------------------------------- entradas (CharacterVisual preenche)
var speed := 0.0
var vel_local := Vector3.ZERO     # velocidade no espaço do personagem (+Z = frente)
var on_floor := true
var vel_y := 0.0
var state := 3                    # Actor.State
var stance := 0                   # Actor.Stance
var pitch := 0.0                  # olhar para cima > 0
var aiming := false
var alive := true
var arma := -1                    # WeaponData.Kind ou -1
var sliding := false
var usando := ""                  # cura/escudo em uso
var recarga := -1.0               # 0..1 durante a recarga
var lobby := false                # pose relaxada do lobby

var _recuo := 0.0
var _golpe := 0.0                 # corpo a corpo (0..1)
var _queda := 0.0                 # agachamento de aterrissagem
var _fase := 0.0
var _t := 0.0
var _ar := 0.0                    # tempo no ar
var _emote := ""
var _emote_t := 0.0
var _morte := 0.0

# alvos suavizados
var _hp := Vector3(0, 0.97, 0)
var _hq := Quaternion.IDENTITY
var _coluna := Vector3.ZERO       # inclinação (x), torção (y), lado (z)
var _cabeca := Vector3.ZERO
var _pe := [Vector3(0.15, 0.135, 0), Vector3(-0.15, 0.135, 0)]
var _mao := [Vector3(0.2, 1.0, 0), Vector3(-0.2, 1.0, 0)]
var _arma_xf := Transform3D.IDENTITY
var _arma_vis := 1.0
var _corpo_rot := 0.0             # rotação do corpo inteiro (deitado/queda livre)
var _corpo_vira := 0.0            # 0 = de bruços, 1 = de costas (morte)

var arma_global := Transform3D.IDENTITY   # para o CharacterVisual posicionar a arma
var arma_visivel := true

func montar(bot: bool, cor_roupa: Color, padrao: bool) -> void:
	var caminho := CENA_BOT if bot else CENA_JOGADOR
	if not _cenas.has(caminho):
		_cenas[caminho] = load(caminho)
	var cena: Node3D = (_cenas[caminho] as PackedScene).instantiate()
	add_child(cena)
	skel = cena.get_node("Esqueleto")
	corpo = skel.get_node("Corpo")
	corpo.material_override = _material(bot, cor_roupa, padrao)
	_pai.resize(skel.get_bone_count())
	_off.resize(skel.get_bone_count())
	G.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		_pai[i] = skel.get_bone_parent(i)
		_off[i] = skel.get_bone_rest(i).origin
	_hp = _off[HIPS]

static func _material(bot: bool, cor: Color, padrao: bool) -> ShaderMaterial:
	var chave := "%s|%s|%s" % [bot, cor.to_html(), padrao]
	if _mats.has(chave):
		return _mats[chave]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
uniform sampler2D cor : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relevo : hint_normal, filter_linear_mipmap, repeat_disable;
uniform bool usa_relevo = false;
uniform bool troca = false;
uniform vec3 base_hsv = vec3(0.758, 0.71, 0.62);
uniform vec3 alvo_hsv = vec3(0.758, 0.71, 0.62);

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}
void fragment() {
	vec3 c = texture(cor, UV).rgb;
	if (troca) {
		vec3 s = pow(c, vec3(1.0 / 2.2));
		vec3 h = rgb2hsv(s);
		float dh = abs(fract(h.x - base_hsv.x + 0.5) - 0.5);
		float m = (1.0 - smoothstep(0.07, 0.13, dh)) * smoothstep(0.1, 0.22, h.y);
		vec3 n = vec3(fract(h.x + alvo_hsv.x - base_hsv.x),
			clamp(h.y * alvo_hsv.y / base_hsv.y, 0.0, 1.0),
			clamp(h.z * alvo_hsv.z / base_hsv.z, 0.0, 1.0));
		c = mix(c, pow(hsv2rgb(n), vec3(2.2)), m);
	}
	ALBEDO = c;
	ROUGHNESS = 0.82;
	RIM = 0.18;
	RIM_TINT = 0.5;
	if (usa_relevo) {
		NORMAL_MAP = texture(relevo, UV).rgb;
	}
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("cor", load("res://assets/ghost/ghost_cor_bot.jpg" if bot else "res://assets/ghost/ghost_cor.jpg"))
	if not bot and ResourceLoader.exists("res://assets/ghost/ghost_relevo.jpg"):
		m.set_shader_parameter("relevo", load("res://assets/ghost/ghost_relevo.jpg"))
		m.set_shader_parameter("usa_relevo", true)
	m.set_shader_parameter("troca", not padrao)
	m.set_shader_parameter("base_hsv", BASE_HSV)
	m.set_shader_parameter("alvo_hsv", Vector3(cor.h, cor.s, cor.v))
	_mats[chave] = m
	return m

func coice() -> void:
	if arma == WeaponData.Kind.MELEE:
		_golpe = 1.0
	else:
		_recuo = 1.0

func aterrissar() -> void:
	_queda = 1.0

func emote(nome: String) -> void:
	_emote = nome
	_emote_t = 0.0

# ---------------------------------------------------------------- quadro
func atualizar(dt: float) -> void:
	if skel == null:
		return
	_t += dt
	_recuo = move_toward(_recuo, 0.0, dt * 9.0)
	_golpe = move_toward(_golpe, 0.0, dt * 2.4)
	_queda = move_toward(_queda, 0.0, dt * 4.0)
	_ar = 0.0 if on_floor else _ar + dt
	_morte = move_toward(_morte, 0.0 if alive else 1.0, dt * 2.2)
	if _emote != "":
		_emote_t += dt
		if _emote_t > 3.2 or speed > 0.5 or not lobby:
			_emote = ""
	var mov := clampf(speed / 7.0, 0.0, 1.0)
	var freq := 1.0 + 0.2 * speed
	if speed > 0.15 and on_floor and not sliding:
		_fase = fmod(_fase + dt * freq, 1.0)

	# --- alvos da pose ---------------------------------------------------
	var hp := Vector3(0, 0.955, 0)            # quadril
	var hrot := Vector3.ZERO                  # inclinação, guinada, rolagem do quadril
	var deit := 0.0                           # 0 em pé, 1 deitado de bruços
	var vira := 0.0
	var col := Vector3.ZERO
	var cab := Vector3(-pitch * 0.3, 0, 0)
	var pe_e := Vector3(0.13, 0.135, 0.0)
	var pe_d := Vector3(-0.13, 0.135, 0.0)
	var polo_perna := Vector3(0, 0, 1)
	var maos_livres := true
	var arma_vis := arma >= 0
	var md := Vector3(vel_local.x, 0, vel_local.z) / maxf(speed, 0.01)
	if md.length() > 1.0:
		md = md.normalized()
	var apoio := lerpf(0.56, 0.38, mov)       # fração do ciclo com o pé no chão (corrida tem voo)
	var passo := minf(speed * apoio / maxf(freq, 0.1), 0.9)
	var levanta := 0.07 + 0.12 * mov
	var lp := Vector3.ZERO
	var rp := Vector3.ZERO

	if not alive:
		vira = 1.0
		deit = _morte
		hp = Vector3(0, lerpf(0.955, 0.16, _morte), lerpf(0.0, -0.35, _morte))
		pe_e = Vector3(0.2, 0.135, 0.0)
		pe_d = Vector3(-0.22, 0.135, 0.05)
		arma_vis = false
	elif state == Actor.State.SKYDIVE:
		deit = 0.85
		hp = Vector3(0, 0.95, 0)
		arma_vis = false
	elif state == Actor.State.PARACHUTE:
		hp = Vector3(0, 0.95, 0)
		pe_e = Vector3(0.14, 0.2, 0.12)
		pe_d = Vector3(-0.13, 0.17, 0.04)
		arma_vis = false
	elif sliding:
		hp = Vector3(0, 0.4, -0.05)
		hrot = Vector3(-0.25, 0.2, 0)
		col = Vector3(-0.15, -0.25, 0)
		pe_e = Vector3(0.12, 0.13, 0.62)
		pe_d = Vector3(-0.2, 0.09, 0.1)
		polo_perna = Vector3(-0.3, 1.0, 0.3)
	elif stance == Actor.Stance.PRONE:
		deit = 1.0
		hp = Vector3(0, 0.95, 0)
	else:
		var agach := stance == Actor.Stance.CROUCH
		var bob := absf(sin(_fase * TAU)) * (0.025 + 0.03 * mov)
		hp.y = (0.66 if agach else 0.955 - 0.03 * mov) - bob
		col.x = (0.32 if agach else 0.0) + 0.22 * mov * (1.0 if arma < 0 or not aiming else 0.3)
		hrot.y = sin(_fase * TAU) * 0.12 * mov
		col.y = -hrot.y * 0.8
		if agach:
			passo *= 0.8
			levanta *= 0.7
		# passada: cada pé alterna apoio (desliza para trás) e balanço (arco para frente)
		lp = _passada(_fase, md, passo, levanta, apoio)
		rp = _passada(fmod(_fase + 0.5, 1.0), md, passo, levanta, apoio)
		# voo da corrida: o quadril sobe quando nenhum pé apoia
		hp.y += 0.03 * mov * clampf(minf(lp.y, rp.y) / 0.05, 0.0, 1.0)
		var largura := 0.12 if speed > 0.5 else 0.14
		pe_e = Vector3(largura, 0.135, 0.0) + lp
		pe_d = Vector3(-largura, 0.135, 0.0) + rp
		if agach:
			pe_e += Vector3(0.03, 0, 0.12)
			pe_d += Vector3(-0.02, 0, -0.12)
		if lobby and speed < 0.2:
			# relaxado: peso na perna direita, quadril caído, joelho esquerdo solto
			var resp := sin(_t * 1.6)
			hp += Vector3(-0.05, -0.02 + resp * 0.004, 0)
			hrot = Vector3(0.0, 0.12, 0.1)
			col = Vector3(0.03 + resp * 0.012, -0.08, -0.12)
			pe_e = Vector3(0.19, 0.135, 0.1)
			pe_d = Vector3(-0.09, 0.135, -0.03)
			cab = Vector3(0.05 + sin(_t * 0.37) * 0.04, sin(_t * 0.23) * 0.25, 0.06)
		# pulo e queda: pernas encolhidas na subida, esticadas para aterrissar
		if not on_floor:
			var subindo := clampf(vel_y / 6.0, -1.0, 1.0)
			var enc := clampf(0.4 + subindo * 0.6, 0.0, 1.0) * clampf(_ar * 6.0, 0.0, 1.0)
			pe_e = Vector3(0.14, 0.135 + 0.35 * enc, 0.12 * enc)
			pe_d = Vector3(-0.14, 0.135 + 0.12 * enc, -0.18 * enc)
			hp.y = 0.955 - 0.02
			col.x += 0.1 * enc
		hp.y -= _queda * 0.18
		col.x += _queda * 0.2

	# lobby: emotes
	var emote_maos := []
	if _emote != "":
		emote_maos = _pose_emote(hp, col, cab)

	# --- suavização -------------------------------------------------------
	var k := 1.0 - exp(-dt * 16.0)
	var kp := 1.0 - exp(-dt * 26.0)
	_hp = _hp.lerp(hp, k)
	_corpo_rot = lerpf(_corpo_rot, deit, 1.0 - exp(-dt * 7.0))
	_corpo_vira = vira
	_coluna = _coluna.lerp(col, k)
	_cabeca = _cabeca.lerp(cab, k)
	_arma_vis = arma_vis
	var hq_alvo := Quaternion.from_euler(hrot)
	_hq = _hq.slerp(hq_alvo, k)

	# --- quadril e coluna (FK) -------------------------------------------
	var giro := Basis(Vector3.RIGHT, _corpo_rot * PI * 0.5 * (-1.0 if _corpo_vira > 0.5 else 1.0))
	var hip_b := giro * Basis(_hq)
	var hip_pos := _hp
	var deitado := _corpo_rot > 0.02
	if deitado:
		# deitado: o quadril desce até perto do chão e o corpo se estende para frente
		var alt := 0.2 if state != Actor.State.SKYDIVE and alive else 0.95
		if not alive:
			alt = 0.16
		hip_pos = Vector3(_hp.x, lerpf(_hp.y, alt, _corpo_rot), _hp.z)
	G[HIPS] = Transform3D(hip_b, hip_pos)
	_pose(HIPS, G[HIPS].basis)
	skel.set_bone_pose_position(HIPS, hip_pos)
	var resp2 := sin(_t * 1.8) * 0.012
	var c := _coluna
	var ex := 0.0
	if state == Actor.State.SKYDIVE:
		c = Vector3(-0.35 + sin(_t * 2.0) * 0.04, 0, sin(_t * 1.3) * 0.05)
	elif stance == Actor.Stance.PRONE and alive and state == Actor.State.GROUND:
		c = Vector3(-0.18, 0, 0)
		ex = 0.0
	var aim_pitch := 0.0
	if arma >= 0 and arma_vis and state == Actor.State.GROUND and alive and not deitado:
		aim_pitch = -pitch * 0.75
	_fk(SPINE, Basis.from_euler(Vector3(c.x * 0.35 + aim_pitch * 0.33 + resp2, c.y * 0.3, c.z * 0.35)))
	_fk(SPINE1, Basis.from_euler(Vector3(c.x * 0.35 + aim_pitch * 0.33, c.y * 0.35, c.z * 0.35)))
	var torcao := 0.0
	if arma >= 0 and arma_vis and arma != WeaponData.Kind.PISTOL and arma != WeaponData.Kind.MELEE and not deitado and state == Actor.State.GROUND and alive:
		torcao = -0.42
	_fk(SPINE2, Basis.from_euler(Vector3(c.x * 0.3 + aim_pitch * 0.34 + ex, c.y * 0.35 + torcao, c.z * 0.3)))
	var cabeca := _cabeca
	if deitado and alive:
		cabeca = Vector3(-0.9 * _corpo_rot - pitch * 0.3, 0, 0)
	_fk(NECK, Basis.from_euler(Vector3(cabeca.x * 0.4, cabeca.y * 0.4 - torcao * 0.5, cabeca.z * 0.4)))
	_fk(HEAD, Basis.from_euler(Vector3(cabeca.x * 0.6, cabeca.y * 0.6 - torcao * 0.5, cabeca.z * 0.6)))

	# --- arma e alvos das mãos -------------------------------------------
	var alvo_e := Vector3.ZERO
	var alvo_d := Vector3.ZERO
	var polo_e := Vector3.ZERO
	var polo_d := Vector3.ZERO
	var ombro_e := G[SPINE2] * (_off[L_SH] + _off[L_ARM])
	var ombro_d := G[SPINE2] * (_off[R_SH] + _off[R_ARM])
	var mira := Transform3D(G[SPINE2].basis * Basis(Vector3.UP, -torcao), G[SPINE2].origin)
	arma_visivel = arma_vis and usando == ""
	if emote_maos.size() == 4:
		alvo_e = emote_maos[0]
		alvo_d = emote_maos[1]
		polo_e = emote_maos[2]
		polo_d = emote_maos[3]
		arma_visivel = false
	elif not alive:
		alvo_e = G[HIPS] * Vector3(0.55, 0.45, 0.05)
		alvo_d = G[HIPS] * Vector3(-0.5, 0.55, -0.05)
		polo_e = G[HIPS] * Vector3(0.4, 0.4, -0.5)
		polo_d = G[HIPS] * Vector3(-0.4, 0.4, -0.5)
	elif state == Actor.State.SKYDIVE:
		var bal := sin(_t * 2.2) * 0.04
		alvo_e = G[SPINE2] * Vector3(0.5, 0.18 + bal, -0.05)
		alvo_d = G[SPINE2] * Vector3(-0.5, 0.18 - bal, -0.05)
		polo_e = G[SPINE2] * Vector3(0.3, -0.2, -0.4)
		polo_d = G[SPINE2] * Vector3(-0.3, -0.2, -0.4)
	elif state == Actor.State.PARACHUTE:
		alvo_e = G[SPINE2] * Vector3(0.2, 0.5, 0.06)
		alvo_d = G[SPINE2] * Vector3(-0.2, 0.5, 0.06)
		polo_e = G[SPINE2] * Vector3(0.6, 0.1, -0.2)
		polo_d = G[SPINE2] * Vector3(-0.6, 0.1, -0.2)
	elif usando != "":
		var bal2 := sin(_t * 5.0) * 0.015
		alvo_e = G[SPINE2] * Vector3(0.04, -0.12 + bal2, 0.27)
		alvo_d = G[SPINE2] * Vector3(-0.05, -0.1 - bal2, 0.28)
		polo_e = G[SPINE2] * Vector3(0.5, -0.4, -0.2)
		polo_d = G[SPINE2] * Vector3(-0.5, -0.4, -0.2)
		_cabeca.x = lerpf(_cabeca.x, 0.35, k)
	elif arma >= 0 and arma_vis:
		maos_livres = false
		var ax := _arma_pose(mira, deitado)
		_arma_xf = ax if _arma_xf == Transform3D.IDENTITY else _arma_xf.interpolate_with(ax, kp)
		var fg := _empunhadura_frontal()
		alvo_d = _arma_xf * Vector3(0.0, -0.06, -0.075)
		alvo_e = _arma_xf * fg
		if recarga >= 0.0 and arma != WeaponData.Kind.MELEE:
			alvo_e = _mao_recarga(fg)
		polo_d = ombro_d + G[SPINE2].basis * Vector3(-0.35, -0.45, -0.15)
		polo_e = ombro_e + G[SPINE2].basis * Vector3(0.25, -0.5, 0.0)
		if deitado:
			polo_d = ombro_d + G[SPINE2].basis * Vector3(-0.3, 0.0, 0.5)
			polo_e = ombro_e + G[SPINE2].basis * Vector3(0.3, 0.0, 0.5)
		elif arma == WeaponData.Kind.MELEE and _golpe <= 0.0:
			# picareta no ombro com uma mão; a outra fica solta
			alvo_e = ombro_e + G[HIPS].basis * Vector3(0.07, -0.4, 0.05)
			polo_e = ombro_e + G[HIPS].basis * Vector3(0.1, 0, -0.5)
	else:
		# braços soltos balançando ao contrário das pernas
		var frente := md.normalized() if md.length() > 0.1 else Vector3.BACK
		var bal_e := -lp.dot(frente) * 0.55
		var bal_d := -rp.dot(frente) * 0.55
		var dobra := 0.05 + 0.18 * mov
		alvo_e = ombro_e + G[HIPS].basis * Vector3(0.07, -0.41 + dobra * 0.35 + absf(bal_e) * 0.2, 0.03 + bal_e + dobra * 0.4)
		alvo_d = ombro_d + G[HIPS].basis * Vector3(-0.07, -0.41 + dobra * 0.35 + absf(bal_d) * 0.2, 0.03 + bal_d + dobra * 0.4)
		if lobby and _emote == "":
			alvo_e = ombro_e + G[HIPS].basis * Vector3(0.035, -0.39, 0.08)
			alvo_d = ombro_d + G[HIPS].basis * Vector3(-0.02, -0.385, 0.1)
		if stance == Actor.Stance.PRONE:
			alvo_e = G[SPINE2] * Vector3(0.22, 0.35, 0.05)
			alvo_d = G[SPINE2] * Vector3(-0.22, 0.35, 0.05)
		polo_e = ombro_e + G[HIPS].basis * Vector3(0.1, 0, -0.5)
		polo_d = ombro_d + G[HIPS].basis * Vector3(-0.1, 0, -0.5)
	_mao[0] = alvo_e if _mao[0] == Vector3.ZERO else (_mao[0] as Vector3).lerp(alvo_e, kp)
	_mao[1] = alvo_d if _mao[1] == Vector3.ZERO else (_mao[1] as Vector3).lerp(alvo_d, kp)
	if not maos_livres:
		_mao[0] = alvo_e
		_mao[1] = alvo_d

	# clavículas: sobem um pouco com o braço erguido
	for lado in [0, 1]:
		var sh := L_SH if lado == 0 else R_SH
		var ombro: Vector3 = ombro_e if lado == 0 else ombro_d
		var ergue := clampf(((_mao[lado] as Vector3) - ombro).dot(G[SPINE2].basis.y) / 0.4, 0.0, 1.0)
		var s := 1.0 if lado == 0 else -1.0
		_fk(sh, Basis(Vector3.BACK, s * ergue * 0.3))

	# --- pernas (IK) -------------------------------------------------------
	if deitado:
		var pe := _pes_deitado()
		pe_e = pe[0]
		pe_d = pe[1]
		polo_perna = G[HIPS].basis * Vector3(0, 0, 1)
		_pe[0] = pe_e
		_pe[1] = pe_d
	else:
		_pe[0] = (_pe[0] as Vector3).lerp(pe_e, kp)
		_pe[1] = (_pe[1] as Vector3).lerp(pe_d, kp)
	var pj := G[HIPS].basis * polo_perna
	_ik(L_UP, L_LEG, L_FOOT, _pe[0], G[HIPS] * _off[L_UP] + pj, Vector3(1, 0, 0))
	_ik(R_UP, R_LEG, R_FOOT, _pe[1], G[HIPS] * _off[R_UP] + pj, Vector3(1, 0, 0))
	for lado in [0, 1]:
		var f := L_FOOT if lado == 0 else R_FOOT
		var pe_b: Basis
		if deitado:
			pe_b = G[f - 1].basis * Basis(Vector3.RIGHT, 0.5 * _corpo_rot)
		else:
			var lev := clampf(((_pe[lado] as Vector3).y - 0.135) / 0.15, 0.0, 1.0)
			pe_b = Basis(Vector3.UP, hrot.y * 0.5) * Basis(Vector3.RIGHT, lev * 0.35)
			if not on_floor:
				pe_b = G[f - 1].basis * Basis(Vector3.RIGHT, -0.2)
		_global(f, pe_b)
		_fk(f + 1, Basis())

	# --- braços (IK) -------------------------------------------------------
	_ik(L_ARM, L_FORE, L_HAND, _mao[0], polo_e, Vector3(0, -1, 0))
	_ik(R_ARM, R_FORE, R_HAND, _mao[1], polo_d, Vector3(0, 1, 0))
	_global(L_HAND, G[L_FORE].basis)
	_global(R_HAND, G[R_FORE].basis)
	if not maos_livres:
		# mão direita segue a arma (empunhadura) — dobra o punho, não o antebraço
		var dedos := _arma_xf.basis * Vector3(0, -0.45, 1.0)
		_global(R_HAND, _alinhar(G[R_FORE].basis, Vector3(-1, 0, 0), dedos, 0.5))
	arma_global = _arma_xf

# ---------------------------------------------------------------- partes da pose
## Deslocamento do pé ao longo da passada: fase 0..apoio no chão (desliza para trás na
## mesma velocidade do corpo, sem patinar), depois balanço em arco para a frente.
static func _passada(f: float, md: Vector3, passo: float, levanta: float, apoio: float) -> Vector3:
	if md.length() < 0.05 or passo < 0.01:
		return Vector3.ZERO
	if f < apoio:
		var t := f / apoio
		return md * passo * (0.5 - t)
	var t2 := (f - apoio) / (1.0 - apoio)
	var s := -0.5 + (t2 * t2 * (3.0 - 2.0 * t2))
	return md * passo * s + Vector3(0, sin(t2 * PI) * levanta, 0)

func _pes_deitado() -> Array:
	var hb := G[HIPS]
	if state == Actor.State.SKYDIVE:
		var b := sin(_t * 1.7) * 0.05
		return [hb * Vector3(0.24, -0.66, -0.22 + b), hb * Vector3(-0.24, -0.66, -0.22 - b)]
	if not alive:
		return [hb * Vector3(0.16, -0.74, 0.05), hb * Vector3(-0.2, -0.73, 0.02)]
	# rastejando: joelhos sobem para os lados alternadamente
	var mov := clampf(speed / 1.5, 0.0, 1.0)
	var f := sin(_fase * TAU * 0.5 + 0.3) * mov
	var e := hb * Vector3(0.17 + maxf(f, 0.0) * 0.12, -0.72 + maxf(f, 0.0) * 0.3, 0.05)
	var d := hb * Vector3(-0.17 - maxf(-f, 0.0) * 0.12, -0.72 + maxf(-f, 0.0) * 0.3, 0.05)
	return [e, d]

## Onde a arma fica (espaço do personagem), conforme o tipo, mira, corrida e deitado.
func _arma_pose(mira: Transform3D, deitado: bool) -> Transform3D:
	var corrida := clampf((speed - 6.0) / 1.5, 0.0, 1.0) if not aiming else 0.0
	var pos := Vector3(-0.1, 0.0, 0.16)
	var rot := Basis.from_euler(Vector3(0.12 - pitch * 0.25, 0, 0))
	match arma:
		WeaponData.Kind.PISTOL:
			pos = Vector3(-0.02, 0.0, 0.36)
			if aiming:
				pos = Vector3(-0.02, 0.13, 0.4)
		WeaponData.Kind.MELEE:
			# picareta apoiada no ombro; golpe em arco quando ataca
			var g := _golpe
			var arco := 0.0
			if g > 0.0:
				var t := 1.0 - g
				if t < 0.25:
					arco = -1.2 * (t / 0.25)
				elif t < 0.5:
					arco = -1.2 + 3.0 * ((t - 0.25) / 0.25)
				else:
					arco = 1.8 * (1.0 - (t - 0.5) / 0.5)
			pos = Vector3(-0.13, -0.06, 0.16) if g <= 0.0 else Vector3(-0.08, -0.02, 0.24)
			rot = Basis.from_euler(Vector3((-1.95 if g <= 0.0 else -1.1) + arco, 0.25, 0.0))
			return mira * Transform3D(rot, pos)
		_:
			if aiming:
				pos = Vector3(-0.07, 0.165, 0.2)
				rot = Basis.from_euler(Vector3(-pitch * 0.25, 0, 0))
	if deitado:
		pos = Vector3(-0.08, 0.32, 0.0)
		rot = Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_euler(Vector3(-pitch * 0.4, 0, 0))
		return mira * Transform3D(rot, pos)
	# corrida: arma baixa atravessada no peito
	if corrida > 0.0:
		var b2 := Basis.from_euler(Vector3(0.28, 0.7, 0.7))
		rot = rot.slerp(b2, corrida)
		pos = pos.lerp(Vector3(-0.04, -0.12, 0.18), corrida)
	# recuo: arma volta e sobe
	pos += Vector3(0, 0.015, -0.05) * _recuo
	rot = rot * Basis(Vector3.RIGHT, -0.08 * _recuo)
	if recarga >= 0.0:
		var r := sin(clampf(recarga, 0.0, 1.0) * PI)
		rot = rot * Basis(Vector3.BACK, 0.35 * r) * Basis(Vector3.RIGHT, 0.2 * r)
		pos += Vector3(0.03, -0.05, 0) * r
	return mira * Transform3D(rot, pos)

func _empunhadura_frontal() -> Vector3:
	match arma:
		WeaponData.Kind.PISTOL:
			return Vector3(0.045, -0.085, -0.05)
		WeaponData.Kind.SMG:
			return Vector3(0.035, -0.085, 0.12)
		WeaponData.Kind.SHOTGUN, WeaponData.Kind.SNIPER:
			return Vector3(0.035, -0.07, 0.21)
		WeaponData.Kind.MELEE:
			return Vector3(0.0, -0.05, -0.1)
	return Vector3(0.035, -0.075, 0.17)

## Mão esquerda na recarga: vai ao carregador, puxa para baixo, volta e encaixa.
func _mao_recarga(fg: Vector3) -> Vector3:
	var r := clampf(recarga, 0.0, 1.0)
	var carreg := Vector3(0.03, -0.12, 0.16)
	var fora := Vector3(0.12, -0.38, 0.05)
	var p: Vector3
	if r < 0.2:
		p = fg.lerp(carreg, r / 0.2)
	elif r < 0.45:
		p = carreg.lerp(fora, (r - 0.2) / 0.25)
	elif r < 0.7:
		p = fora.lerp(carreg, (r - 0.45) / 0.25)
	elif r < 0.85:
		p = carreg + Vector3(0, 0.03 * sin((r - 0.7) / 0.15 * PI), 0)
	else:
		p = carreg.lerp(fg, (r - 0.85) / 0.15)
	return _arma_xf * p

## Emotes do lobby: devolve [mão esq, mão dir, polo esq, polo dir].
func _pose_emote(hp: Vector3, col: Vector3, cab: Vector3) -> Array:
	var t := _emote_t
	var sp := _off[HIPS] + Vector3(0, 0.35, 0)
	var oe := Vector3(0.18, 1.41, -0.03)
	var od := Vector3(-0.18, 1.41, -0.03)
	match _emote:
		"emote_acenar":
			var a := sin(t * 9.0) * 0.12
			return [oe + Vector3(0.06, -0.41, 0.04), od + Vector3(-0.25 + a, 0.3, 0.08), oe + Vector3(0.2, -0.2, -0.5), od + Vector3(-0.5, -0.3, -0.1)]
		"emote_vitoria":
			var p := absf(sin(t * 4.0)) * 0.05
			return [oe + Vector3(0.12, 0.4 + p, 0.05), od + Vector3(-0.12, 0.4 + p, 0.05), oe + Vector3(0.6, 0.1, -0.2), od + Vector3(-0.6, 0.1, -0.2)]
		"emote_saudacao":
			return [oe + Vector3(0.06, -0.41, 0.04), Vector3(-0.07, 1.66, 0.12), oe + Vector3(0.2, -0.2, -0.5), od + Vector3(-0.5, 0.0, 0.1)]
		"emote_danca":
			var s := sin(t * 6.0)
			_hp.x = s * 0.06
			return [oe + Vector3(0.2, -0.1 + s * 0.15, 0.25), od + Vector3(-0.2, -0.1 - s * 0.15, 0.25), oe + Vector3(0.5, -0.4, -0.2), od + Vector3(-0.5, -0.4, -0.2)]
	return []

# ---------------------------------------------------------------- utilitários do esqueleto
func _pose(i: int, global_b: Basis) -> void:
	var local := global_b if _pai[i] < 0 else G[_pai[i]].basis.inverse() * global_b
	skel.set_bone_pose_rotation(i, local.get_rotation_quaternion())

## FK: rotação local relativa ao pai, posição de repouso.
func _fk(i: int, local: Basis) -> void:
	var p := G[_pai[i]]
	G[i] = Transform3D(p.basis * local, p * _off[i])
	skel.set_bone_pose_rotation(i, local.get_rotation_quaternion())

func _fk_pos(i: int) -> void:
	var p := G[_pai[i]]
	G[i] = Transform3D(p.basis, p * _off[i])

## Define a rotação GLOBAL de um osso (posição vem do pai).
func _global(i: int, b: Basis) -> void:
	var p := G[_pai[i]]
	G[i] = Transform3D(b.orthonormalized(), p * _off[i])
	_pose(i, G[i].basis)

static func _quadro(d: Vector3, n: Vector3) -> Basis:
	var nn := (n - d * d.dot(n)).normalized()
	return Basis(d, nn, d.cross(nn))

## Gira a base "b" para que o eixo "eixo" (no repouso) se aproxime de "dir" (peso 0..1).
static func _alinhar(b: Basis, eixo: Vector3, dir: Vector3, peso: float) -> Basis:
	var z := (b * eixo).normalized()
	var alvo := z.slerp(dir.normalized(), peso)
	var giro := z.cross(alvo)
	if giro.length() < 1e-4:
		return b
	return Basis(giro.normalized(), z.angle_to(alvo)) * b

## IK de dois ossos com polo. n0 = eixo da junta em repouso (direção de cross(osso1, osso2)
## quando a junta dobra para o lado natural). Os dois segmentos mantêm o comprimento.
func _ik(a: int, b: int, c: int, alvo: Vector3, polo: Vector3, n0: Vector3) -> void:
	_fk_pos(a)
	var r := G[a].origin
	var l1 := _off[b].length()
	var l2 := _off[c].length()
	var v := alvo - r
	var dist := clampf(v.length(), 0.02, (l1 + l2) * 0.999)
	var u := v.normalized() if v.length() > 1e-4 else Vector3.DOWN
	var w := (polo - r) - u * u.dot(polo - r)
	if w.length() < 1e-4:
		w = u.cross(Vector3.RIGHT if absf(u.x) < 0.9 else Vector3.UP)
	w = w.normalized()
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var j := r + (u * cos_a + w * sin_a) * l1
	var e := r + u * dist
	var n := w.cross(u).normalized()
	var d1 := (j - r).normalized()
	var d2 := (e - j).normalized()
	var r1 := _off[b].normalized()
	var r2 := _off[c].normalized()
	var b1 := _quadro(d1, n) * _quadro(r1, n0).transposed()
	var b2 := _quadro(d2, n) * _quadro(r2, n0).transposed()
	G[a] = Transform3D(b1, r)
	_pose(a, b1)
	G[b] = Transform3D(b2, j)
	_pose(b, b2)
