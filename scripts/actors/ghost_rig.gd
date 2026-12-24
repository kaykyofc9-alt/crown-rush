class_name GhostRig
extends Node3D
## Animação procedural do Ghost sobre o esqueleto próprio (22 ossos, ver tools/ghost).
## Nada de clipes prontos: cada quadro calcula quadril, coluna, cabeça e IK de dois ossos
## para braços e pernas. O IK alinha o plano da junta (cotovelo/joelho) com o plano de
## repouso, então os segmentos giram como peças rígidas: sem torção e sem "borracha".
## Espaço do personagem: olha para +Z, esquerda = +X, pés em y = 0.

const CENA_JOGADOR := "res://assets/ghost/ghost_jogador.scn"
const CENA_BOT := "res://assets/ghost/ghost_bot.scn"
## Personagens com o mesmo esqueleto (Mixamo, 65 ossos): [cena jogador, cena bot,
## cor, cor dos bots, relevo, troca de cor da roupa].
const PERSONAGENS := {
	"ghost": ["res://assets/ghost/ghost_jogador.scn", "res://assets/ghost/ghost_bot.scn",
		"res://assets/ghost/ghost_cor.jpg", "res://assets/ghost/ghost_cor_bot.jpg", "res://assets/ghost/ghost_relevo.jpg", true],
	"feminina": ["res://assets/feminina/feminina_jogador.scn", "res://assets/feminina/feminina_bot.scn",
		"res://assets/feminina/feminina_cor.jpg", "res://assets/feminina/feminina_cor_bot.jpg", "res://assets/feminina/feminina_relevo.jpg", false],
	"aurora": ["res://assets/aurora/aurora_jogador.scn", "res://assets/aurora/aurora_bot.scn",
		"res://assets/aurora/aurora_cor.jpg", "res://assets/aurora/aurora_cor_bot.jpg", "res://assets/aurora/aurora_relevo.jpg", false],
	"benny": ["res://assets/benny/benny_jogador.scn", "res://assets/benny/benny_bot.scn",
		"res://assets/benny/benny_cor.jpg", "res://assets/benny/benny_cor_bot.jpg", "res://assets/benny/benny_relevo.jpg", false],
}
var personagem := "ghost"

const PALMA := 0.075  # distância do pulso ao centro da palma em metros
const BARRA := Vector3(0, 1.63, 0.63)
const OMBRO_ARMA := Vector3(0, 0.165, 0)   # altura do ombro no peito: apoio da arma na mira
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
var mergulho := 0.0               # queda livre: 0 de barriga, 1 de cabeça para baixo
var _rolagem := 0.0
var on_floor := true
var vel_y := 0.0
var state := 3                    # Actor.State
var stance := 0                   # Actor.Stance
var pitch := 0.0                  # olhar para cima > 0
var aiming := false
var alive := true
var arma := -1                    # WeaponData.Kind ou -1
var sliding := false
## Na água: 0 = não nada, 1 = na superfície, 2 = mergulhado.
var nado := 0
var _w_nada := 0.0          # 0 = boiando em pé, 1 = braçadas
var _nado_ang := 0.0        # o corpo vira para onde nada (de lado, de costas)
var _nado_inc := 0.0        # mergulhando: aponta para baixo/cima
var dirigindo := false           # sentado ao volante (Buggy)
var volante := 0.0                # -1..1 esterço (mãos giram o volante)
var vault := -1.0                 # pulo de obstáculo 0..1 (negativo = não)
var vault_mao := Vector3.ZERO     # onde as mãos apoiam (espaço do personagem)
## Rolamento de queda alta: tempo no clipe "rolar" (s; negativo = não) e direção (radianos em
## volta de Y, 0 = para a frente do corpo).
var rolar := -1.0
var rolar_ang := 0.0
## Pendurado no drone: 0 = não, 1 = mão na alça; drone_mao = alça (espaço do personagem).
var drone := 0.0
var drone_mao := Vector3.ZERO
var _drone_ar := false
var _rolando := false
var _mx_ant := []                 # pose congelada na troca de clipe (some aos poucos)
var _mx_ant_quadril := Vector3.ZERO
var _w_ant := 0.0
var _v_ant := 1.0
var vault_subir := false          # sobe em cima em vez de passar por cima
var vault_escalada := false       # borda alta: agarra, fica pendurado e puxa o corpo
var _vault_apoio := 0.0
var segurando := ""               # item selecionado, sem iniciar o uso
var usando := ""                  # cura/escudo em uso
var recarga := -1.0               # 0..1 durante a recarga
var lobby := false                # pose relaxada do lobby

var _recuo := 0.0
var _giro_porte := 0.0   # giro do tronco do clipe no porte, passado para as mãos/arma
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

# ---------------------------------------------------------------- camada Mixamo
## Clipes do Mixamo (baixados pelo usuário) convertidos para este esqueleto por
## tools/mixamo/converter_mixamo.gd. Entram por cima da animação procedural: quadril,
## pernas e tronco em pé; braços só com as mãos livres. Armas, deslize, pulo de obstáculo,
## queda livre, planador, deitado e morte continuam procedurais.
## Backup da versão só procedural: tag git "animacoes-procedurais".
const MIXAMO_ATIVO := true
const JUMP_V := 8.0               # velocidade do pulo (MovementConfig.jump_speed), guia o clipe no ar
# picareta presa na mão direita (porte numa mão): cabo pelo punho fechado, ao longo do polegar
const PASTA_MIXAMO := "res://assets/ghost/mixamo/"
static var _clipes := {}
var _w_mx := 0.0                  # peso da camada Mixamo (0..1, suavizado)
var _w_mx_bracos := 0.0           # peso nos braços (só mãos livres)
var _mx: Array = []               # 22 rotações globais (Quaternion) do quadro
var _mx_tmp: Array = []
var _mx_quadril := Vector3(0, 0.97, 0)
var _mx_fase := 0.0               # fase normalizada da locomoção (0..1)
var _mx_t := 0.0                  # tempo dos clipes parados
var _mx_fase_d := 0.0             # fase do rastejar (deitado)
var _mx_morte_t := 0.0            # tempo desde a morte (clipe de morte toca uma vez)
var _mx_morte_nome := "morte"
var _w_pulo_frente := 0.0         # pulo de passada (andando/correndo) x pulo parado
var _mx_ar := 0.0                 # peso do clipe de queda (no ar)
# Porte da arma pelo clipe Mixamo (rifle/pistola): a arma fica presa na mão direita do clipe
# e a esquerda vai à empunhadura. Some ao mirar, atirar ou recarregar (volta a pose de tiro).
var _w_porte := 0.0
# Atirando em movimento com arma longa: o porte da corrida leva a arma atravessada no peito;
# ao atirar ela sobe ao ombro e aponta para a frente enquanto as pernas seguem correndo.
var _tiro_mov := false
var _w_tiro := 0.0                # peso da pose de tiro em movimento (0..1)
static var _calib := {}           # personagem+tipo de arma -> arma relativa à mão direita
static var _nomes := {}           # prefixo -> {nome base -> clipe usado}
var _calib_tipo := -99            # cache por instância (sem montar a chave a cada quadro)
var _calib_xf := Transform3D.IDENTITY
var _nm_tipo := -99
var _nm_tab := {}
var _reacao := 0.0                # tempo desde o último tiro levado (reação no tronco)
var _arremesso := -1.0            # tempo do arremesso de granada (<0 = parado)
var arma_visivel := true

func montar(bot: bool, cor_roupa: Color, padrao: bool) -> void:
	if not PERSONAGENS.has(personagem) or not ResourceLoader.exists(PERSONAGENS[personagem][0]):
		personagem = "ghost"
	var dados: Array = PERSONAGENS[personagem]
	var caminho: String = dados[1] if bot else dados[0]
	if not _cenas.has(caminho):
		_cenas[caminho] = load(caminho)
	var cena: Node3D = (_cenas[caminho] as PackedScene).instantiate()
	add_child(cena)
	skel = cena.get_node("Esqueleto")
	corpo = skel.get_node("Corpo")
	corpo.material_override = _material(bot, cor_roupa, padrao or not dados[5], dados)
	_pai.resize(skel.get_bone_count())
	_off.resize(skel.get_bone_count())
	G.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		_pai[i] = skel.get_bone_parent(i)
		_off[i] = skel.get_bone_rest(i).origin
	_hp = _off[HIPS]
	_fechar_maos()

## Mãos fechadas: dobra as três falanges de cada dedo (esqueleto do Mixamo, ossos depois
## do índice 21). O eixo de dobra é perpendicular ao dedo e à normal da palma (pose T com
## palmas para baixo), então o mesmo cálculo serve para as duas mãos. Feito uma vez só:
## o rig não mexe nesses ossos, que seguem a mão.
func _fechar_maos() -> void:
	const DOBRA := [1.05, 1.35, 0.9]
	const POLEGAR := [0.25, 0.45, 0.4]
	for i in range(R_TOE + 1, skel.get_bone_count()):
		var nm := skel.get_bone_name(i)
		if not nm.contains("Hand"):
			continue
		var seg := int(nm.right(1))
		if seg < 1 or seg > 3 or i + 1 >= skel.get_bone_count():
			continue
		var dir := _off[i + 1]
		if dir.length() < 0.001:
			continue
		var eixo := dir.normalized().cross(Vector3.DOWN)
		if eixo.length() < 0.01:
			continue
		var ang: float = (POLEGAR if nm.contains("Thumb") else DOBRA)[seg - 1]
		skel.set_bone_pose_rotation(i, Quaternion(eixo.normalized(), ang))

static func _material(bot: bool, cor: Color, padrao: bool, dados: Array) -> ShaderMaterial:
	var chave := "%s|%s|%s|%s" % [dados[0], bot, cor.to_html(), padrao]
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
	m.set_shader_parameter("cor", load(dados[3] if bot else dados[2]))
	if not bot and ResourceLoader.exists(dados[4]):
		m.set_shader_parameter("relevo", load(dados[4]))
		m.set_shader_parameter("usa_relevo", true)
	m.set_shader_parameter("troca", not padrao)
	m.set_shader_parameter("base_hsv", BASE_HSV)
	m.set_shader_parameter("alvo_hsv", Vector3(cor.h, cor.s, cor.v))
	_mats[chave] = m
	return m

var _fogo := 0.0                  # >0 logo depois de atirar (SMG passa a usar as duas mãos)
var _lado := 0.0                  # 0..1 arma segurada de lado (pulo / pouso)
var _vel_ant := Vector3.ZERO
var _acc := Vector3.ZERO          # aceleração suavizada (inclina o corpo)
# molas (posição + velocidade): dão continuidade e um leve "balanço" ao movimento
var _hp_v := Vector3.ZERO
var _col_v := Vector3.ZERO
var _cab_v := Vector3.ZERO
var _mao_v := [Vector3.ZERO, Vector3.ZERO]
var _kit: Node3D
var _lata: Node3D

func coice() -> void:
	if arma == WeaponData.Kind.MELEE:
		_golpe = 1.0
	else:
		_recuo = 1.0
		_fogo = 0.8

func aterrissar() -> void:
	_queda = 1.0

## Levou tiro: o tronco e a cabeça "recebem" o impacto (clipe Mixamo por cima).
func atingido() -> void:
	if _reacao > 0.25:
		_reacao = 0.0

## Arremesso de granada (braço direito e tronco do clipe Mixamo).
func arremessar() -> void:
	_arremesso = 0.0

func emote(nome: String) -> void:
	_emote = nome
	_emote_t = 0.0

## Mola amortecida (frequência em Hz, amortecimento < 1 = leve ultrapassagem). Subpassos
## mantêm estável mesmo quando a pose é atualizada com pouca frequência (bots longe).
static func _mola(x: Vector3, v: Vector3, alvo: Vector3, f: float, z: float, dt: float) -> Array:
	var w := TAU * f
	var n := maxi(1, ceili(dt / 0.012))
	var h := dt / n
	for i in n:
		v += (w * w * (alvo - x) - 2.0 * z * w * v) * h
		x += v * h
	return [x, v]

func _uma_mao() -> bool:
	if arma == WeaponData.Kind.PISTOL:
		return true
	return arma == WeaponData.Kind.SMG and not aiming and _fogo <= 0.0 and recarga < 0.0

# ---------------------------------------------------------------- quadro
func atualizar(dt: float) -> void:
	if skel == null:
		return
	dt = minf(dt, 0.1)
	# rolando ou pendurado no drone a arma vai para as costas (some): corpo de mãos livres
	var arma_mao := arma
	if rolar >= 0.0 or drone > 0.0 or nado > 0:
		arma = -1
	_atualizar(dt)
	arma = arma_mao

func _atualizar(dt: float) -> void:
	_t += dt
	_drone_ar = drone > 0.0 and not on_floor and alive
	_recuo = move_toward(_recuo, 0.0, dt * 9.0)
	_golpe = move_toward(_golpe, 0.0, dt * 2.4) if arma == WeaponData.Kind.MELEE else 0.0
	_queda = move_toward(_queda, 0.0, dt * 3.2)
	_fogo -= dt
	_ar = 0.0 if on_floor else _ar + dt
	_morte = move_toward(_morte, 0.0 if alive else 1.0, dt * 2.2)
	if _emote != "":
		_emote_t += dt
		if _emote_t > 3.2 or speed > 0.5 or not lobby:
			_emote = ""
	var acc := (vel_local - _vel_ant) / maxf(dt, 0.001)
	_vel_ant = vel_local
	_acc = _acc.lerp(acc.limit_length(30.0), 1.0 - exp(-dt * 5.0))
	var mov := clampf(speed / 7.0, 0.0, 1.0)
	var freq := 1.0 + 0.2 * speed
	if speed > 0.15 and on_floor and not sliding:
		_fase = fmod(_fase + dt * freq, 1.0)
	var uma_mao := _uma_mao()
	_tiro_mov = _fogo > 0.0 and arma >= 0 and arma != WeaponData.Kind.MELEE and arma != WeaponData.Kind.PISTOL \
		and alive and not aiming and recarga < 0.0 and state == Actor.State.GROUND and stance == Actor.Stance.STAND \
		and not sliding and not dirigindo and vault < 0.0 and speed > (2.0 if _tiro_mov else 3.0)
	_w_tiro = move_toward(_w_tiro, 1.0 if _tiro_mov else 0.0, dt * (14.0 if _tiro_mov else 5.0))
	var no_ar := clampf((_ar - 0.06) * 7.0, 0.0, 1.0) if (not on_floor and state == Actor.State.GROUND) else 0.0
	var lado_alvo := maxf(no_ar, _queda) if (not aiming and _fogo <= 0.0 and arma >= 0 and arma != WeaponData.Kind.MELEE) else 0.0
	_lado = lerpf(_lado, lado_alvo, 1.0 - exp(-dt * 11.0))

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
	var arma_vis := arma >= 0
	var md := Vector3(vel_local.x, 0, vel_local.z) / maxf(speed, 0.01)
	if md.length() > 1.0:
		md = md.normalized()
	var apoio := lerpf(0.56, 0.38, mov)       # fração do ciclo com o pé no chão (corrida tem voo)
	var passo := minf(speed * apoio / maxf(freq, 0.1), 0.95)
	var levanta := 0.08 + 0.16 * mov
	var lp := Vector3.ZERO
	var rp := Vector3.ZERO
	var gole := 0.0
	var golpe := _golpe_pose()

	if not alive:
		vira = 1.0
		deit = _morte
		hp = Vector3(0, lerpf(0.955, 0.16, _morte), lerpf(0.0, -0.35, _morte))
		pe_e = Vector3(0.2, 0.135, 0.0)
		pe_d = Vector3(-0.22, 0.135, 0.05)
		arma_vis = false
	elif state == Actor.State.SKYDIVE:
		# de barriga (0,85) até de cabeça para baixo (1,55) no mergulho
		# planando para frente ("tracking"): inclina a cabeça para baixo, sem virar mergulho
		var plana := clampf(vel_local.z / 17.0, 0.0, 1.0) * (1.0 - mergulho)
		deit = 0.85 + mergulho * 0.7 + plana * 0.22
		hp = Vector3(0, 0.95, 0)
		arma_vis = false
	elif state == Actor.State.PARACHUTE:
		hp = Vector3(0, 0.95, 0)
		hrot.x = 0.46
		col.x = 0.09
		cab.x = -0.47 - pitch * 0.2
		var balanco := sin(_t * 2.3) * 0.035
		pe_e = Vector3(0.16, 0.43 + balanco, -0.62)
		pe_d = Vector3(-0.16, 0.47 - balanco, -0.59)
		arma_vis = false
	elif vault >= 0.0:
		# pulo de obstáculo: corre, planta as mãos no topo, passa encolhido de lado e pousa
		var u := vault
		if vault_escalada:
			# mãos na borda do agarrão (0,14) até o corpo passar por cima (0,9)
			_vault_apoio = smoothstep(0.1, 0.18, u) * (1.0 - smoothstep(0.84, 0.96, u))
		else:
			_vault_apoio = smoothstep(0.0, 0.22, u) * (1.0 - smoothstep(0.6, 0.78, u))
		var enc := smoothstep(0.1, 0.38, u) * (1.0 - smoothstep(0.68, 0.95, u))
		var pouso := smoothstep(0.75, 1.0, u)
		hp = Vector3(0.0, lerpf(0.92, 0.6, enc) - pouso * (1.0 - pouso) * 0.6, 0.0)
		col = Vector3(lerpf(0.2, 0.85, _vault_apoio) * (1.0 - pouso * 0.6), 0.0, 0.0)
		cab = Vector3(-0.35 * _vault_apoio, 0.0, 0.0)
		arma_vis = false
		if vault_subir:
			# sobe: joelho vai na borda, depois fica em pé em cima
			hrot = Vector3(0.3 * enc, 0.0, 0.0)
			pe_e = Vector3(0.14, 0.135 + 0.55 * enc, 0.28 * enc)
			pe_d = Vector3(-0.13, 0.135 + 0.18 * enc, -0.12 * enc)
			polo_perna = Vector3(0, 0.2, 1)
		else:
			# passagem de lado: pernas juntas encolhidas, quadril rola sobre as mãos
			hrot = Vector3(0.2 * enc, -0.35 * enc, 0.45 * enc)
			pe_e = Vector3(lerpf(0.13, -0.08, enc), 0.135 + 0.52 * enc, 0.22 * enc + 0.1 * pouso)
			pe_d = Vector3(lerpf(-0.13, -0.36, enc), 0.135 + 0.4 * enc, 0.05 * enc - 0.08 * pouso)
			polo_perna = Vector3(-0.5 * enc, 0.3, 1.0)
	elif dirigindo:
		# ao volante: sentado, costas no banco, pés à frente nos pedais
		hp = Vector3(0, 0.5, -0.1)
		hrot = Vector3(-0.2, 0.0, 0.0)
		col = Vector3(0.1, 0.0, -volante * 0.05)
		pe_e = Vector3(0.15, 0.1, 0.6)
		pe_d = Vector3(-0.15, 0.1, 0.6)
		polo_perna = Vector3(0, 1.0, 0.4)
		cab = Vector3(0.05, -volante * 0.15, 0)
	elif sliding:
		# deslize: sentado no chão com as DUAS pernas esticadas à frente (uma levemente
		# dobrada), tronco reclinado para trás e cabeça olhando para a frente
		var trem := sin(_t * 31.0) * 0.006          # vibração do atrito no chão
		hp = Vector3(0, 0.25 + trem, -0.16)
		hrot = Vector3(-0.42, 0.12, 0.04)
		col = Vector3(-0.05, -0.12, 0.05)
		pe_e = Vector3(0.12, 0.07, 0.72)
		pe_d = Vector3(-0.15, 0.09 + trem, 0.58)
		polo_perna = Vector3(0, 1.0, 0.25)
		cab = Vector3(0.38, 0.12, 0)
	elif _drone_ar:
		# pendurado pela mão direita: o corpo pende da alça e fica para trás com a velocidade;
		# pernas quase esticadas, pés cruzados (o esquerdo na frente)
		var inc := clampf(vel_local.z * 0.04, -0.14, 0.34)
		var lat := clampf(vel_local.x * 0.03, -0.2, 0.2)
		var pende := Basis(Vector3.BACK, -lat) * Basis(Vector3.RIGHT, inc)
		var bal := sin(_t * 2.1) * 0.02
		hp = drone_mao + pende * Vector3(0.1, -0.985, -0.01)
		hrot = Vector3(inc + bal, 0.16, -lat)
		col = Vector3(-0.1, -0.1, 0.05)
		cab = Vector3(-0.12 - inc * 0.6 - pitch * 0.25, 0.0, 0.0)
		pe_e = hp + pende * Vector3(-0.1, -0.77, 0.05 + bal)
		pe_d = hp + pende * Vector3(0.09, -0.73, -0.1 + bal)
		arma_vis = false
	elif stance == Actor.Stance.PRONE:
		deit = 1.0
		hp = Vector3(0, 0.95, 0)
	else:
		var agach := stance == Actor.Stance.CROUCH
		var bob := absf(sin(_fase * TAU)) * (0.025 + 0.035 * mov)
		hp.y = (0.64 if agach else 0.955 - 0.04 * mov) - bob
		# corre inclinado para a frente (mais sem arma, como nos jogos de ação)
		col.x = (0.3 if agach else 0.0) + (0.2 + (0.14 if arma < 0 else 0.0)) * mov * (1.0 if not aiming else 0.3)
		hrot.y = sin(_fase * TAU) * (0.1 + 0.08 * mov) * minf(speed, 1.0)
		col.y = -hrot.y * 1.1
		hrot.z = sin(_fase * TAU) * 0.04 * minf(speed, 1.0)
		col.z = -hrot.z * 0.8
		# inércia: inclina na direção da aceleração e para dentro das curvas
		col.x += clampf(_acc.z * 0.014, -0.16, 0.18)
		col.z += clampf(-_acc.x * 0.012 - vel_local.x * 0.012, -0.18, 0.18)
		if agach:
			passo *= 0.8
			levanta *= 0.7
		# passada: cada pé alterna apoio (desliza para trás) e balanço (arco para frente)
		lp = _passada(_fase, md, passo, levanta, apoio)
		rp = _passada(fmod(_fase + 0.5, 1.0), md, passo, levanta, apoio)
		hp.y += 0.035 * mov * clampf(minf(lp.y, rp.y) / 0.05, 0.0, 1.0)
		var largura := 0.12 if speed > 0.5 else 0.14
		pe_e = Vector3(largura, 0.135, 0.0) + lp
		pe_d = Vector3(-largura, 0.135, 0.0) + rp
		if agach:
			pe_e += Vector3(0.03, 0, 0.14)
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
		# pulo: na subida o joelho da frente sobe e a perna de trás estica;
		# na descida as pernas se juntam e esticam para o pouso
		if not on_floor:
			var enc := clampf(_ar * 6.0, 0.0, 1.0)
			var d := clampf((2.0 - vel_y) / 10.0, 0.0, 1.0)
			pe_e = Vector3(0.13, 0.135 + lerpf(0.46, 0.1, d) * enc, lerpf(0.24, 0.1, d) * enc)
			pe_d = Vector3(-0.14, 0.135 + lerpf(0.22, 0.06, d) * enc, lerpf(-0.3, -0.06, d) * enc)
			hp.y = 0.95
			hrot.y = 0.12 * enc * (1.0 - d)
			col.x += lerpf(0.18, -0.04, d) * enc
		# pouso: amortece dobrando os joelhos e abrindo os pés
		hp.y -= _queda * 0.22
		col.x += _queda * 0.26
		pe_e.x += _queda * 0.04
		pe_d.x -= _queda * 0.04
		# picareta: tronco gira e inclina com o golpe; quadril afunda no impacto
		col.x += golpe[3]
		hp.y -= golpe[4]
		if usando == "shield":
			var ciclo := fmod(_t, 1.7) / 1.7
			gole = smoothstep(0.12, 0.32, ciclo) * (1.0 - smoothstep(0.72, 0.92, ciclo))
			cab.x = lerpf(0.15, -0.4, gole)
		elif usando != "":
			cab.x = 0.42
			col.x += 0.1

	# camada Mixamo: em pé no chão, fora dos estados especiais
	var agach_mx := stance == Actor.Stance.CROUCH
	if alive:
		_mx_morte_t = 0.0
	else:
		if _mx_morte_t == 0.0:
			_mx_morte_nome = "morte" if randf() < 0.5 else "morte_tras"
		_mx_morte_t += dt
	_reacao += dt
	if _arremesso >= 0.0:
		_arremesso += dt
		if _arremesso > 1.3:
			_arremesso = -1.0
	var no_ar_mx := state == Actor.State.GROUND and not on_floor and _ar > 0.06
	_mx_ar = move_toward(_mx_ar, 1.0 if no_ar_mx else 0.0, dt * (7.0 if no_ar_mx else 5.0))
	var quer_mx := MIXAMO_ATIVO and ((not alive and state != Actor.State.SKYDIVE and state != Actor.State.PARACHUTE)
		or (alive and state == Actor.State.GROUND and (on_floor or _ar < 0.12 or _mx_ar > 0.0 or rolar >= 0.0) and not _drone_ar \
		and not sliding and not dirigindo and (_emote == "" or _emote == "emote_vitoria")))
	if quer_mx:
		if (rolar >= 0.0) != _rolando:
			# entra e sai do rolamento a partir da pose em que está, sem estalo
			_rolando = rolar >= 0.0
			if _w_mx > 0.0 and not _mx.is_empty():
				_mx_ant = _mx.duplicate()
				_mx_ant_quadril = _mx_quadril
				_w_ant = 1.0
				_v_ant = 9.0 if _rolando else 4.5
		quer_mx = _mx_amostrar(dt, agach_mx, md)
		if _w_ant > 0.0 and quer_mx:
			var wa := smoothstep(0.0, 1.0, _w_ant)
			for i in 22:
				var qa: Quaternion = _mx[i]
				var qb: Quaternion = _mx_ant[i]
				_mx[i] = qa.slerp(-qb if qa.dot(qb) < 0.0 else qb, wa)
			_mx_quadril = _mx_quadril.lerp(_mx_ant_quadril, wa)
			_w_ant -= dt * _v_ant
	_w_mx = move_toward(_w_mx, 1.0 if quer_mx else 0.0, dt * ((14.0 if vault >= 0.0 else 5.0) if quer_mx else 9.0))

	# lobby: emotes
	var emote_maos := []
	if _emote != "":
		emote_maos = _pose_emote(hp, col, cab)

	# --- suavização (molas) -------------------------------------------------
	var m := _mola(_hp, _hp_v, hp, 4.2, 0.72, dt)
	_hp = m[0]
	_hp_v = m[1]
	m = _mola(_coluna, _col_v, col, 3.2, 0.55, dt)
	_coluna = m[0]
	_col_v = m[1]
	m = _mola(_cabeca, _cab_v, cab, 2.8, 0.6, dt)
	_cabeca = m[0]
	_cab_v = m[1]
	var kp := 1.0 - exp(-dt * 24.0)
	_corpo_rot = lerpf(_corpo_rot, deit, 1.0 - exp(-dt * 6.0))
	_corpo_vira = vira
	_arma_vis = arma_vis
	_hq = _hq.slerp(Quaternion.from_euler(hrot), 1.0 - exp(-dt * 14.0))

	# --- quadril e coluna (FK) -------------------------------------------
	var giro := Basis(Vector3.RIGHT, _corpo_rot * PI * 0.5 * (-1.0 if _corpo_vira > 0.5 else 1.0))
	# no ar o corpo inclina para o lado da curva (e balança de leve)
	var quer_rol := 0.0
	if state == Actor.State.SKYDIVE:
		quer_rol = clampf(vel_local.x * 0.045, -0.5, 0.5) + sin(_t * 1.1) * 0.04
	_rolagem = lerpf(_rolagem, quer_rol, 1.0 - exp(-dt * 3.0))
	if absf(_rolagem) > 0.001:
		giro = Basis(Vector3.BACK, _rolagem) * giro
	var hip_b := giro * Basis(_hq)
	var hip_pos := _hp
	var deitado := _corpo_rot > 0.02 and state != Actor.State.PARACHUTE
	var de_brucos := deitado and alive and state == Actor.State.GROUND
	if deitado:
		# deitado: o quadril desce até rente ao chão
		var alt := 0.15 if state != Actor.State.SKYDIVE else 0.95
		if not alive:
			alt = 0.16
		hip_pos = Vector3(_hp.x, lerpf(_hp.y, alt, _corpo_rot), _hp.z)
	if _w_mx > 0.001:
		var hm := _mx_quadril + Vector3(0, -_queda * 0.22 - (golpe[4] as float), 0)
		hip_pos = hip_pos.lerp(hm, _w_mx)
		hip_b = Basis(hip_b.get_rotation_quaternion().slerp(_mx[HIPS] as Quaternion, _w_mx))
	G[HIPS] = Transform3D(hip_b, hip_pos)
	_pose(HIPS, G[HIPS].basis)
	skel.set_bone_pose_position(HIPS, hip_pos)
	var resp2 := sin(_t * 1.8) * 0.012
	var c := _coluna
	if state == Actor.State.SKYDIVE:
		# arco de paraquedista (barriga) que se estica no mergulho; tremor do vento
		var tre := sin(_t * 23.0) * 0.012 * (0.4 + mergulho)
		c = Vector3(lerpf(-0.35, 0.05, mergulho) + sin(_t * 2.0) * 0.04 + tre, 0, sin(_t * 1.3) * 0.05)
	elif de_brucos:
		# de bruços: peito um pouco levantado, apoiado nos cotovelos
		var rast := sin(_fase * TAU * 0.5) * clampf(speed / 1.2, 0.0, 1.0)
		c = Vector3(-0.26 if arma >= 0 else -0.2, rast * 0.12, rast * 0.05)
	var aim_pitch := 0.0
	# o tronco só acompanha o olhar para cima/baixo mirando (ADS); atirando do quadril o
	# corpo fica na pose do clipe (em pé ou agachado), sem envergar
	if arma >= 0 and arma_vis and state == Actor.State.GROUND and alive and not deitado and not uma_mao and arma != WeaponData.Kind.MELEE and aiming:
		aim_pitch = -pitch * 0.75
	elif uma_mao and aiming and alive and not deitado:
		aim_pitch = -pitch * 0.6
	# atirando correndo: levanta um pouco o tronco inclinado da corrida e acompanha o olhar
	aim_pitch -= _w_tiro * (0.22 + pitch * 0.4)
	var torcao := 0.0
	if arma >= 0 and arma_vis and arma != WeaponData.Kind.PISTOL and arma != WeaponData.Kind.MELEE and not uma_mao and not deitado and state == Actor.State.GROUND and alive:
		torcao = -0.42 * (1.0 - _lado * 0.7) * (1.0 - _w_porte)
	var g_tor: float = golpe[2]
	# Com arma na mão o peito fica sempre de frente para a mira: os clipes de andar de lado
	# giram o tronco ~45° (o quadril até 84°) e a arma apontava para o lado enquanto a bala
	# saía para a frente. As pernas continuam de lado; a coluna desfaz o giro.
	_giro_porte = 0.0
	var trava_peito := arma >= 0 and arma_vis and state == Actor.State.GROUND and alive and not deitado and _w_mx > 0.001 and vault < 0.0
	_fk_mx(SPINE, Basis.from_euler(Vector3(c.x * 0.35 + aim_pitch * 0.33 + resp2, c.y * 0.3 + g_tor * 0.3, c.z * 0.35)),
		Basis.from_euler(Vector3(aim_pitch * 0.33 + (golpe[3] as float) * 0.35, g_tor * 0.3, 0)))
	_fk_mx(SPINE1, Basis.from_euler(Vector3(c.x * 0.35 + aim_pitch * 0.33, c.y * 0.35 + g_tor * 0.35, c.z * 0.35)),
		Basis.from_euler(Vector3(aim_pitch * 0.33 + (golpe[3] as float) * 0.35, g_tor * 0.35, 0)))
	_fk_mx(SPINE2, Basis.from_euler(Vector3(c.x * 0.3 + aim_pitch * 0.34 - _recuo * 0.04, c.y * 0.35 + torcao + g_tor * 0.35, c.z * 0.3)),
		Basis.from_euler(Vector3(aim_pitch * 0.34 - _recuo * 0.04 + (golpe[3] as float) * 0.3, torcao + g_tor * 0.35, 0)))
	# giro do peito que vem do clipe (some com a trava), repartido pela coluna
	var giro_clipe := 0.0
	if trava_peito:
		var zc := Basis(_mx[SPINE2] as Quaternion).z
		# peito sempre de frente (de costas para a câmera), também no porte do clipe: o giro
		# que o Mixamo dá ao tronco no porte é devolvido às mãos/arma (_giro_porte), não ao peito
		var giro_total := atan2(zc.x, zc.z) * _w_mx
		_giro_porte = giro_total * _w_porte
		giro_clipe = giro_total
		_girar_coluna(SPINE, -giro_clipe * 0.35)
		_girar_coluna(SPINE1, -giro_clipe * 0.7)
		_girar_coluna(SPINE2, -giro_clipe)
	var cabeca := _cabeca
	if deitado and alive:
		cabeca = Vector3(-0.55 * _corpo_rot - pitch * 0.3, 0, 0)
	_fk_mx(NECK, Basis.from_euler(Vector3(cabeca.x * 0.4, cabeca.y * 0.4 - (torcao + g_tor) * 0.5, cabeca.z * 0.4)),
		Basis.from_euler(Vector3(-pitch * 0.12, -(torcao + g_tor) * 0.5, 0)))
	_fk_mx(HEAD, Basis.from_euler(Vector3(cabeca.x * 0.6, cabeca.y * 0.6 - (torcao + g_tor) * 0.5, cabeca.z * 0.6)),
		Basis.from_euler(Vector3(-pitch * 0.18, -(torcao + g_tor) * 0.5, 0)))
	if trava_peito:
		_girar_coluna(NECK, -giro_clipe)
		_girar_coluna(HEAD, -giro_clipe)
	# com arma: cabeça reta, olhando para a frente (para onde a arma aponta), sem virar o
	# pescoço para o lado; o que sobra do giro do peito/clipe é desfeito no pescoço e na cabeça
	if arma >= 0 and arma_vis and alive and state == Actor.State.GROUND and not deitado and vault < 0.0 and _golpe <= 0.0:
		var hz := G[HEAD].basis.z
		var err := atan2(hz.x, hz.z) - deg_to_rad(8.0)   # leve giro natural para a esquerda
		_girar_coluna(NECK, -err * 0.5)
		_girar_coluna(HEAD, -err)

	# --- arma e alvos das mãos -------------------------------------------
	var alvo_e := Vector3.ZERO
	var alvo_d := Vector3.ZERO
	var polo_e := Vector3.ZERO
	var polo_d := Vector3.ZERO
	var palma_e := 0.0
	var palma_d := 0.0
	var livre_e := true
	var livre_d := true
	var ombro_e := G[SPINE2] * (_off[L_SH] + _off[L_ARM])
	var ombro_d := G[SPINE2] * (_off[R_SH] + _off[R_ARM])
	var mira := Transform3D(G[SPINE2].basis * Basis(Vector3.UP, -torcao), G[SPINE2].origin)
	var item := usando if usando != "" else segurando
	if not alive or state != Actor.State.GROUND or vault >= 0.0:
		item = ""
	arma_visivel = arma_vis and item == ""
	# picareta fora do golpe: segura como um fuzil, nas duas mãos (cabo no lugar do cano)
	var porte_ok := arma >= 0 and arma_vis and (arma != WeaponData.Kind.MELEE or _golpe <= 0.0) and item == "" and alive \
		and state == Actor.State.GROUND and not aiming and not _tiro_mov and recarga < 0.0 and not deitado \
		and (_fogo <= 0.0 or arma != WeaponData.Kind.PISTOL) \
		and not sliding and vault < 0.0 and emote_maos.is_empty() and (on_floor or arma != WeaponData.Kind.PISTOL)
	_w_porte = move_toward(_w_porte, _w_mx if porte_ok else 0.0, dt * (4.0 if porte_ok else 14.0))
	var solto := _bracos_soltos(lp, rp, md, mov, ombro_e, ombro_d)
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
	elif vault >= 0.0:
		# mãos plantadas no topo do obstáculo (ponto real), soltando na descida
		var m_e := vault_mao + Vector3(0.2, 0.0, 0.0)
		var m_d := vault_mao + Vector3(-0.2, 0.0, 0.0)
		alvo_e = solto[0].lerp(m_e, _vault_apoio)
		alvo_d = solto[1].lerp(m_d, _vault_apoio)
		polo_e = ombro_e + G[SPINE2].basis * Vector3(0.45, -0.1, -0.5)
		polo_d = ombro_d + G[SPINE2].basis * Vector3(-0.45, -0.1, -0.5)
		if _vault_apoio > 0.35:
			livre_e = false
			livre_d = false
		arma_visivel = false
	elif state == Actor.State.SKYDIVE:
		# de barriga: braços abertos em "W"; no mergulho, colados ao corpo apontando para trás
		var bal := sin(_t * 2.2) * 0.04
		var aberto_e := Vector3(0.55, 0.22 + bal, -0.02)
		var aberto_d := Vector3(-0.55, 0.22 - bal, -0.02)
		var colado_e := Vector3(0.2, -0.45, -0.1)
		var colado_d := Vector3(-0.2, -0.45, -0.1)
		# planando: braços abertos varridos para trás, como asas
		var asa := clampf(vel_local.z / 17.0, 0.0, 1.0) * (1.0 - mergulho)
		aberto_e = aberto_e.lerp(Vector3(0.5, -0.12, -0.12), asa)
		aberto_d = aberto_d.lerp(Vector3(-0.5, -0.12, -0.12), asa)
		alvo_e = G[SPINE2] * aberto_e.lerp(colado_e, mergulho)
		alvo_d = G[SPINE2] * aberto_d.lerp(colado_d, mergulho)
		polo_e = G[SPINE2] * Vector3(0.3, -0.2, -0.4).lerp(Vector3(0.5, 0.0, -0.2), mergulho)
		polo_d = G[SPINE2] * Vector3(-0.3, -0.2, -0.4).lerp(Vector3(-0.5, 0.0, -0.2), mergulho)
	elif state == Actor.State.PARACHUTE:
		# A barra passa pelas palmas, alguns centímetros além dos pulsos.
		alvo_e = BARRA + Vector3(0.32, -0.055, -0.04)
		alvo_d = BARRA + Vector3(-0.32, -0.055, -0.04)
		polo_e = ombro_e + Vector3(0.32, -0.48, 0.06)
		polo_d = ombro_d + Vector3(-0.32, -0.48, 0.06)
	elif drone > 0.0:
		# direita na alça do drone, esquerda descansando atrás das costas
		var pega := smoothstep(0.0, 1.0, drone)
		alvo_d = solto[1].lerp(drone_mao, pega)
		polo_d = ombro_d + G[SPINE2].basis * Vector3(-0.45, 0.05, 0.12)
		palma_d = PALMA * pega
		livre_d = false
		var costas := 1.0 if _drone_ar else 0.0
		alvo_e = (solto[0] as Vector3).lerp(G[SPINE] * Vector3(-0.03, 0.0, -0.2), costas)
		polo_e = (solto[2] as Vector3).lerp(ombro_e + G[SPINE2].basis * Vector3(0.55, -0.35, -0.3), costas)
	elif item == "shield":
		# energético: lata na mão direita, leva à boca em goles; a outra mão solta
		alvo_d = G[SPINE2] * Vector3(-0.16, -0.08, 0.29).lerp(Vector3(-0.03, 0.29, 0.15), gole)
		polo_d = G[SPINE2] * Vector3(-0.5, -0.45, -0.1)
		alvo_e = solto[0]
		polo_e = solto[2]
	elif usando != "":
		# kit médico: segura a caixa com a esquerda e aplica com a direita
		var ang := _t * 7.0
		alvo_e = G[SPINE2] * Vector3(0.07, -0.16, 0.3)
		alvo_d = G[SPINE2] * Vector3(-0.03 + sin(ang) * 0.05, -0.1 + cos(ang) * 0.03, 0.33)
		polo_e = G[SPINE2] * Vector3(0.5, -0.45, -0.2)
		polo_d = G[SPINE2] * Vector3(-0.5, -0.45, -0.2)
	elif item == "medkit":
		# Sustenta a caixa nas laterais, sem o movimento de aplicar o curativo.
		alvo_e = G[SPINE2] * Vector3(0.12, -0.15, 0.29)
		alvo_d = G[SPINE2] * Vector3(-0.12, -0.15, 0.29)
		polo_e = G[SPINE2] * Vector3(0.45, -0.5, -0.15)
		polo_d = G[SPINE2] * Vector3(-0.45, -0.5, -0.15)
	elif de_brucos and arma < 0:
		# de bruços sem arma: antebraços no chão; rastejando, as mãos se alternam
		var mv := clampf(speed / 1.2, 0.0, 1.0)
		var f := sin(_fase * TAU * 0.5) * mv
		alvo_e = G[SPINE2] * Vector3(0.2, 0.28 + maxf(f, 0.0) * 0.14, 0.24)
		alvo_d = G[SPINE2] * Vector3(-0.2, 0.28 + maxf(-f, 0.0) * 0.14, 0.24)
		polo_e = G[SPINE2] * Vector3(0.6, -0.1, 0.35)
		polo_d = G[SPINE2] * Vector3(-0.6, -0.1, 0.35)
	elif arma >= 0 and arma_vis:
		var alto := smoothstep(6.0, 7.5, speed) if uma_mao and not aiming and _fogo <= 0.0 and recarga < 0.0 and not sliding and not deitado else 0.0
		var mira_arma := mira
		var no_ombro := (aiming or _tiro_mov) and not deitado and arma != WeaponData.Kind.MELEE and arma != WeaponData.Kind.PISTOL
		# recarregando em pé/agachado: mesmo quadro nivelado da mira, para a arma ficar à frente
		# do ombro (no quadro do peito ela encostava no tronco e o braço direito entrava nele)
		var recarregando := recarga >= 0.0 and not deitado and arma != WeaponData.Kind.MELEE
		if recarregando:
			no_ombro = false
		if no_ombro or recarregando:
			# mirando: a arma aponta para onde a câmera olha (direção do personagem + pitch),
			# não para a inclinação do peito do clipe (agachado o peito vai para a frente e a
			# arma apontava para o chão)
			var fz := mira.basis.z
			# a altura do ombro acompanha o peito inclinado (senão a mão direita entra no tronco)
			mira_arma = Transform3D(Basis(Vector3.UP, atan2(fz.x, fz.z)) * Basis(Vector3.RIGHT, -pitch if no_ombro else 0.0),
				mira * OMBRO_ARMA)
		var ax := _arma_pose(mira_arma, deitado, golpe, alto)
		var braco_mx := []
		if _w_porte > 0.001:
			# arma presa na mão direita do clipe (rifle/pistola do Mixamo)
			braco_mx = _mx_bracos()
			if absf(_giro_porte) > 0.001:
				# peito desfez o giro do clipe: mãos e arma giram de volta em torno do peito,
				# para a arma continuar apontando para a frente
				var piv := G[SPINE2].origin
				var rg := Transform3D(Basis(Vector3.UP, _giro_porte), piv - Basis(Vector3.UP, _giro_porte) * piv)
				for k in braco_mx.size():
					braco_mx[k] = rg * braco_mx[k]
			var no_clipe := (braco_mx[3] as Transform3D) * _calib_arma()
			if _recuo > 0.0 or _fogo > 0.0:
				# atirando na pose do clipe: só o coice e uma tremidinha na arma e nos braços
				var tre := clampf(_fogo / 0.8, 0.0, 1.0)
				var j := Vector3(sin(_t * 61.0), sin(_t * 47.0 + 1.3), 0.0) * 0.006 * tre
				no_clipe = no_clipe * Transform3D(Basis(Vector3.RIGHT, -0.09 * _recuo) * Basis(Vector3.UP, j.x * 1.5),
					Vector3(j.x, 0.012 * _recuo + j.y, -0.045 * _recuo))
			ax = ax.interpolate_with(no_clipe, _w_porte)
		_arma_xf = ax if arma == WeaponData.Kind.MELEE or _arma_xf == Transform3D.IDENTITY else _arma_xf.interpolate_with(ax, kp)
		var fg := _empunhadura_frontal()
		livre_d = false
		alvo_d = _arma_xf * Vector3(0.0, -0.06, -0.075)
		polo_d = ombro_d + G[SPINE2].basis * Vector3(-0.35, -0.45, -0.15)
		if no_ombro or recarregando:
			# cotovelo direito aberto para fora e para baixo, longe das costelas
			polo_d = ombro_d + mira_arma.basis * Vector3(-0.6, -0.42, -0.12)
		if deitado:
			polo_d = ombro_d + G[SPINE2].basis * Vector3(-0.3, 0.0, 0.5)
		if arma == WeaponData.Kind.MELEE:
			# As palmas ficam sobre o mesmo eixo do cabo em todo o arco.
			livre_e = false
			palma_d = PALMA
			palma_e = PALMA
			alvo_d = _arma_xf.origin
			alvo_e = _arma_xf * Vector3(0, 0, 0.19)
			polo_e = ombro_e + mira.basis * Vector3(0.32, -0.46, 0.02)
			polo_d = ombro_d + mira.basis * Vector3(-0.42, -0.42, -0.15)
		elif uma_mao and recarga < 0.0 and not deitado:
			# pistola / SMG: uma mão só; a outra acompanha o passo
			alvo_e = solto[0]
			polo_e = solto[2]
			polo_d = ombro_d + G[SPINE2].basis * Vector3(-0.45, -0.4, -0.3)
			if alto > 0.0:
				palma_d = PALMA * alto
				alvo_d = alvo_d.lerp(_arma_xf * Vector3(0, -0.055, -0.01), alto)
				polo_d = polo_d.lerp(ombro_d + mira.basis * Vector3(-0.15, -0.5, -0.08), alto)
		else:
			livre_e = false
			# palma da mão esquerda no apoio do modelo (guarda-mão / telha / frente da SMG)
			var apoio_e := _apoio_mao_e()
			palma_e = PALMA
			if no_ombro:
				# arma longa no ombro: a mão recua pelo guarda-mão até onde o braço alcança
				var alcance := _off[L_FORE].length() + _off[L_HAND].length() + PALMA - 0.015
				for passo_m in 9:
					if apoio_e.z <= 0.2 or ombro_e.distance_to(_arma_xf * apoio_e) <= alcance:
						break
					apoio_e.z -= 0.02
			alvo_e = _arma_xf * apoio_e
			if recarga >= 0.0:
				alvo_e = _mao_recarga(apoio_e)
			polo_e = ombro_e + G[SPINE2].basis * Vector3(0.25, -0.5, 0.0)
			if recarregando:
				polo_e = ombro_e + mira_arma.basis * Vector3(0.45, -0.5, 0.0)
			if deitado:
				polo_e = ombro_e + G[SPINE2].basis * Vector3(0.3, 0.0, 0.5)
		if not braco_mx.is_empty():
			# cotovelos como no clipe; a mão esquerda vai à empunhadura quando o clipe a leva
			# perto da arma (rifle, pistola nas duas mãos) e segue o clipe quando solta (corrida)
			var w := _w_porte
			polo_d = polo_d.lerp(_polo_de(braco_mx[5], braco_mx[4], (braco_mx[3] as Transform3D).origin), w)
			var dois := _arma_xf * _apoio_mao_e()
			var me_c: Vector3 = (braco_mx[0] as Transform3D).origin
			var pega := 1.0 - smoothstep(0.14, 0.32, me_c.distance_to(_arma_xf * fg))
			alvo_e = alvo_e.lerp(me_c.lerp(dois, pega), w)
			palma_e = lerpf(palma_e, PALMA * pega, w)
			polo_e = polo_e.lerp(_polo_de(braco_mx[2], braco_mx[1], me_c), w)
			if w > 0.5:
				livre_e = false
	else:
		alvo_e = solto[0]
		alvo_d = solto[1]
		polo_e = solto[2]
		polo_d = solto[3]
	for lado in [0, 1]:
		var alvo: Vector3 = alvo_e if lado == 0 else alvo_d
		var livre: bool = livre_e if lado == 0 else livre_d
		if not livre or _mao[lado] == Vector3.ZERO:
			_mao[lado] = alvo
			_mao_v[lado] = Vector3.ZERO
		else:
			var mm := _mola(_mao[lado], _mao_v[lado], alvo, 3.6, 0.6, dt)
			_mao[lado] = mm[0]
			_mao_v[lado] = mm[1]

	# clavículas: sobem um pouco com o braço erguido
	for lado in [0, 1]:
		var sh := L_SH if lado == 0 else R_SH
		var ombro: Vector3 = ombro_e if lado == 0 else ombro_d
		var ergue := clampf(((_mao[lado] as Vector3) - ombro).dot(G[SPINE2].basis.y) / 0.4, 0.0, 1.0)
		var s := 1.0 if lado == 0 else -1.0
		_fk(sh, Basis(Vector3.BACK, s * ergue * 0.3))

	# --- pernas (IK) -------------------------------------------------------
	var pj_e := G[HIPS].basis * polo_perna
	var pj_d := pj_e
	if deitado:
		var pe := _pes_deitado()
		pe_e = pe[0]
		pe_d = pe[1]
		# deitado, o joelho dobra para fora (rastejar), nunca para cima
		pj_e = G[HIPS].basis * Vector3(0.7, 0.0, 0.7)
		pj_d = G[HIPS].basis * Vector3(-0.7, 0.0, 0.7)
		_pe[0] = pe_e
		_pe[1] = pe_d
	else:
		_pe[0] = (_pe[0] as Vector3).lerp(pe_e, kp)
		_pe[1] = (_pe[1] as Vector3).lerp(pe_d, kp)
	_ik(L_UP, L_LEG, L_FOOT, _pe[0], G[HIPS] * _off[L_UP] + pj_e, Vector3(1, 0, 0))
	_ik(R_UP, R_LEG, R_FOOT, _pe[1], G[HIPS] * _off[R_UP] + pj_d, Vector3(1, 0, 0))
	for lado in [0, 1]:
		var f := L_FOOT if lado == 0 else R_FOOT
		var pe_b: Basis
		if deitado:
			# peito do pé no chão: pé esticado na linha da perna
			pe_b = G[f - 1].basis * Basis(Vector3.RIGHT, 0.9 * _corpo_rot)
		else:
			var lev := clampf(((_pe[lado] as Vector3).y - 0.135) / 0.15, 0.0, 1.0)
			pe_b = Basis(Vector3.UP, _hq.get_euler().y * 0.5) * Basis(Vector3.RIGHT, lev * 0.45)
			if not on_floor:
				pe_b = G[f - 1].basis * Basis(Vector3.RIGHT, 0.7 if _drone_ar else -0.25)
		_global(f, pe_b)
		_fk(f + 1, Basis(Vector3.RIGHT, -0.3 * clampf(((_pe[lado] as Vector3).y - 0.135) / 0.1, 0.0, 1.0)) if not deitado else Basis())

	_mx_cadeia([L_UP, L_LEG, L_FOOT, L_TOE, R_UP, R_LEG, R_FOOT, R_TOE], _w_mx)

	# --- braços (IK) -------------------------------------------------------
	_ik(L_ARM, L_FORE, L_HAND, _mao[0], polo_e, Vector3(0, -1, 0), palma_e)
	_ik(R_ARM, R_FORE, R_HAND, _mao[1], polo_d, Vector3(0, 1, 0), palma_d)
	_global(L_HAND, G[L_FORE].basis)
	_global(R_HAND, G[R_FORE].basis)
	if not livre_d and arma_visivel and arma != WeaponData.Kind.MELEE:
		# mão direita segue a arma (empunhadura) — dobra o punho, não o antebraço
		var dedos := _arma_xf.basis * Vector3(0, -0.45, 1.0)
		_global(R_HAND, _alinhar(G[R_FORE].basis, Vector3(-1, 0, 0), dedos, 0.5 * (1.0 - palma_d / PALMA)))
	var maos_livres := item == "" and emote_maos.is_empty() and (arma < 0 or not arma_vis) and alive
	_w_mx_bracos = move_toward(_w_mx_bracos, _w_mx if maos_livres else 0.0, dt * 8.0)
	if (_emote == "emote_vitoria" or not alive) and _w_mx > 0.0:
		_w_mx_bracos = _w_mx
	# no vault os braços vêm do clipe; com a mão plantada no topo, metade fica no ponto real
	var w_vault_br := _w_mx * (1.0 - _vault_apoio * (0.92 if vault_escalada else 0.5)) if vault >= 0.0 else 0.0
	# (no vault/escalada o peso dos braços é o do vault: com a mão no apoio, o IK manda)
	var w_br := w_vault_br if vault >= 0.0 else _w_mx_bracos
	_mx_cadeia([L_SH, L_ARM, L_FORE, L_HAND], w_br)
	_mx_cadeia([R_SH, R_ARM, R_FORE, R_HAND], w_br * (1.0 - drone))
	_mx_sobrepor(dt)
	arma_global = _arma_xf
	_atualizar_props(item, gole)

## Braços do clipe pendurados no peito ATUAL (a coluna do jogo pode girar/inclinar o peito):
## [mão e, cotovelo e, ombro e, mão d, cotovelo d, ombro d] (mãos como Transform3D).
func _mx_bracos() -> Array:
	var d := G[SPINE2].basis * Basis(_mx[SPINE2] as Quaternion).inverse()
	var out := []
	for sh: int in [L_SH, R_SH]:
		var t := Transform3D(d * Basis(_mx[sh] as Quaternion), G[SPINE2] * _off[sh])
		var ta := Transform3D(d * Basis(_mx[sh + 1] as Quaternion), t * _off[sh + 1])
		var tf := Transform3D(d * Basis(_mx[sh + 2] as Quaternion), ta * _off[sh + 2])
		out.append(Transform3D(d * Basis(_mx[sh + 3] as Quaternion), tf * _off[sh + 3]))
		out.append(tf.origin)
		out.append(ta.origin)
	return out

## Polo do IK do braço: além do cotovelo, longe da linha ombro-pulso.
static func _polo_de(ombro: Vector3, cotovelo: Vector3, pulso: Vector3) -> Vector3:
	var fora := cotovelo - (ombro + pulso) * 0.5
	if fora.length() < 0.01:
		return cotovelo
	return cotovelo + fora.normalized() * 0.3

## Arma relativa à mão direita do clipe, medida no idle do pacote (duas mãos na arma):
## pulso direito na empunhadura e a linha pulso->pulso igual a empunhadura->guarda-mão.
func _calib_arma() -> Transform3D:
	if _calib_tipo == arma:
		return _calib_xf
	_calib_tipo = arma
	var chave := personagem + ":" + str(arma)
	if _calib.has(chave):
		_calib_xf = _calib[chave]
		return _calib_xf
	var c := _clipe("p_parado" if arma == WeaponData.Kind.PISTOL else "r_parado")
	var res := Transform3D.IDENTITY
	if c != null:
		var qs := []
		qs.resize(22)
		c.amostrar(0.0, qs)
		var t2 := Transform3D(Basis(qs[SPINE2] as Quaternion), Vector3.ZERO)
		var maos: Array[Transform3D] = []
		for sh: int in [L_SH, R_SH]:
			var t := Transform3D(Basis(qs[sh] as Quaternion), t2 * _off[sh])
			var ta := Transform3D(Basis(qs[sh + 1] as Quaternion), t * _off[sh + 1])
			var tf := Transform3D(Basis(qs[sh + 2] as Quaternion), ta * _off[sh + 2])
			maos.append(Transform3D(Basis(qs[sh + 3] as Quaternion), tf * _off[sh + 3]))
		# pulso direito: atrás/abaixo do punho da arma; na picareta, em volta do cabo
		var gr := Vector3(0.0, -0.02, -0.07) if arma == WeaponData.Kind.MELEE else Vector3(0.0, -0.06, -0.075)
		var v := (_empunhadura_frontal() - gr).normalized()
		var dw := (maos[0].origin - maos[1].origin).normalized()
		var b := _quadro(dw, t2.basis.y) * _quadro(v, Vector3.UP).transposed()
		res = maos[1].affine_inverse() * Transform3D(b, maos[1].origin - b * gr)
	_calib[chave] = res
	_calib_xf = res
	return res

## Velocidade para a frente (m/s) do clipe de rolar no tempo t: o corpo anda igual à animação.
static func rolar_vel(t: float) -> float:
	var c := _clipe("rolar")
	if c == null:
		return 0.0
	var q := clampi(int(t * c.fps), 0, c.quadros - 4)
	return maxf(c.vel.z + (c.quadril[q + 3].z - c.quadril[q].z) * c.fps / 3.0, 0.0)

static func _clipe(nome: String) -> ClipeMixamo:
	if not _clipes.has(nome):
		var c: ClipeMixamo = null
		if ResourceLoader.exists(PASTA_MIXAMO + nome + ".res"):
			c = load(PASTA_MIXAMO + nome + ".res") as ClipeMixamo
		_clipes[nome] = c
	return _clipes[nome]

## Soma um clipe (no tempo t) ao acumulado com peso w. "acc" guarda o peso já somado.
func _mx_somar(nome: String, t: float, w: float, acc: float, espelho := false) -> float:
	if w <= 0.001:
		return acc
	var c := _clipe(nome)
	if c == null:
		return acc
	var hq := _amostrar_esp(c, t, _mx_tmp) if espelho else c.amostrar(t, _mx_tmp)
	var total := acc + w
	var u := w / total
	if acc <= 0.0:
		for i in 22:
			_mx[i] = _mx_tmp[i]
		_mx_quadril = hq
	else:
		for i in 22:
			var a: Quaternion = _mx[i]
			var b: Quaternion = _mx_tmp[i]
			if a.dot(b) < 0.0:
				b = -b
			_mx[i] = a.slerp(b, u)
		_mx_quadril = _mx_quadril.lerp(hq, u)
	return total

## Pulo de obstáculo com clipes do Mixamo, guiados pela fase da trajetória (vault 0..1):
## passar por cima = "Vault Over Box" (impulso, mão no topo, corpo de lado, pouso);
## subir em cima = "Climbing Up Wall" (puxa o corpo) e termina na recuperação do vault.
func _mx_vault() -> bool:
	var u := clampf(vault, 0.0, 1.0)
	var acc := 0.0
	var cv := _clipe("vault")
	var ce := _clipe("escalar")
	var cp := _clipe("pendurado")
	if vault_escalada and ce != null and cp != null and cv != null:
		# Actor.escalada_curva: 0–0,2 salta e agarra ("Climbing Up Wall" até o agarrão),
		# 0,2–0,38 pendurado ("Hanging Idle"), 0,38–0,72 puxa (vai para o apoio do vault,
		# mãos presas na borda pelo IK), 0,72–1 passa por cima e fica em pé (fim do vault)
		var w_e := 1.0 - smoothstep(0.14, 0.24, u)
		var w_v := smoothstep(0.42, 0.7, u)
		var w_p := (1.0 - w_e) * (1.0 - w_v)
		acc = _mx_somar("escalar", lerpf(0.0, 0.8, minf(u / 0.2, 1.0)), w_e, 0.0)
		acc = _mx_somar("pendurado", maxf(u - 0.14, 0.0) * _vault_dur_s(), w_p, acc)
		var tv := lerpf(0.2, 0.3, smoothstep(0.42, 0.72, u))
		if u > 0.72:
			tv = lerpf(0.3, 0.5, smoothstep(0.72, 1.0, u))
		acc = _mx_somar("vault", tv * cv.duracao(), w_v, acc)
		# pendurado o quadril fica alto (pernas esticadas); passando por cima, encolhido
		var qy := lerpf(0.92, 1.0, smoothstep(0.1, 0.22, u))
		qy = lerpf(qy, 0.62, smoothstep(0.5, 0.8, u))
		qy = lerpf(qy, 0.88, smoothstep(0.88, 1.0, u))
		_mx_quadril = Vector3(0.0, qy, 0.0)
		return acc > 0.0
	if vault_subir and ce != null:
		var w2 := smoothstep(0.5, 0.72, u) if cv != null else 0.0
		acc = _mx_somar("escalar", lerpf(0.45, 0.95, minf(u / 0.6, 1.0)) * ce.duracao(), 1.0 - w2, 0.0)
		if cv != null:
			acc = _mx_somar("vault", lerpf(0.6, 0.85, smoothstep(0.5, 1.0, u)) * cv.duracao(), w2, acc)
	elif cv != null:
		# fases da trajetória (Actor.vault_curva): 0–0,25 até a borda, 0,25–0,55 por cima,
		# 0,55–1 descida e pouso; no clipe: 0,13 impulso, 0,21 mão no topo, 0,36 passou, 0,5 em pé
		var t := 0.0
		if u < 0.25:
			t = lerpf(0.13, 0.21, u / 0.25)
		elif u < 0.55:
			t = lerpf(0.21, 0.36, (u - 0.25) / 0.3)
		else:
			t = lerpf(0.36, 0.5, (u - 0.55) / 0.45)
		acc = _mx_somar("vault", t * cv.duracao(), 1.0, 0.0)
	# posição vem da trajetória (Actor.vault_curva): o quadril do clipe não anda nem sobe por
	# conta própria (o clipe tem o avanço concentrado no salto e deixaria o corpo adiantado)
	_mx_quadril = Vector3(0.0, minf(_mx_quadril.y, 0.85), 0.0)
	return acc > 0.0

## Duração aproximada da escalada (s), só para o ritmo do balanço pendurado.
func _vault_dur_s() -> float:
	return 1.1

## Prefixo do conjunto de clipes da arma na mão: "r_" rifle/SMG/escopeta/sniper,
## "p_" pistola, "" mãos livres (a picareta usa os de fuzil: segura nas duas mãos).
func _mx_pref() -> String:
	# sem arma, ou com a arma escondida (kit, poção, granada, emote): anima sem arma
	if arma < 0 or not arma_visivel:
		return ""
	if arma == WeaponData.Kind.PISTOL:
		return "p_"
	return "r_"

## Clipe usado para a ação "base" com a arma atual (cai no mais próximo que existir).
var nm_forcar := {}   # só para fotos/testes: nome base -> clipe
func _nm(base: String) -> String:
	if not nm_forcar.is_empty() and nm_forcar.has(base):
		return nm_forcar[base]
	var chave := arma * 2 + (1 if arma_visivel else 0)
	if _nm_tipo == chave and _nm_tab.has(base):
		return _nm_tab[base]
	var p := _mx_pref()
	if not _nomes.has(p):
		_nomes[p] = {}
	var tab: Dictionary = _nomes[p]
	_nm_tipo = chave
	_nm_tab = tab
	if tab.has(base):
		return tab[base]
	var nome := base
	if p == "m_":
		# picareta numa mão: corrida com arma na mão direita, o resto com as mãos livres
		if base == "correr":
			nome = "correr_picareta"
		elif base == "correr_rapido":
			# sprint: a corrida rápida sem arma; a picareta gira na mão (cabeça atrás do ombro)
			nome = "correr_rapido"
		elif base == "queda":
			nome = "pulo_correndo"
	elif p == "":
		if base == "queda":
			nome = "pulo_correndo"
	else:
		var cands := [p + base]
		# sprint com arma longa: "Sprint Forward" do Pro Rifle (passada longa, arma atravessada
		# no peito); a pegada da mão esquerda vem do IK no guarda-mão da arma
		if p == "p_":
			cands.append("p_" + base.replace("_rapido", ""))
		cands.append("r_" + base)
		for c: String in cands:
			if _clipe(c) != null:
				nome = c
				break
		if nome == base and base == "queda":
			nome = "pulo_correndo"
	tab[base] = nome
	return nome

var _mx_pernas := []
var _mx_esp := []
## Esquerda <-> direita (troca os lados dos braços e pernas).
const ESPELHO := [0, 1, 2, 3, 4, 5, 10, 11, 12, 13, 6, 7, 8, 9, 18, 19, 20, 21, 14, 15, 16, 17]
## Amostra o clipe espelhado (o repouso é identidade: espelhar em X é (x, -y, -z, w) com os
## lados trocados). Os braços continuam os do clipe original, só acompanhando o peito
## espelhado: a arma não troca de mão.
func _amostrar_esp(c: ClipeMixamo, t: float, out: Array) -> Vector3:
	if _mx_esp.is_empty():
		_mx_esp.resize(22)
	var hq := c.amostrar(t, _mx_esp)
	for i in 22:
		var q: Quaternion = _mx_esp[ESPELHO[i]]
		out[i] = Quaternion(q.x, -q.y, -q.z, q.w)
	# braços como no clipe original (espaço do personagem): a arma segue apontando à frente
	for i in range(L_SH, L_UP):
		out[i] = _mx_esp[i]
	return Vector3(-hq.x, hq.y, hq.z)
## Pernas (coxa, canela, pé, dedos dos dois lados) do pulo sem arma por cima do clipe atual.
func _mx_pernas_pulo() -> void:
	if _clipe("pulo_correndo") == null:
		return
	if _mx_pernas.is_empty():
		_mx_pernas.resize(22)
	var s := clampf((JUMP_V - vel_y) / (2.0 * JUMP_V), 0.0, 1.0)
	var w_frente := _w_pulo_frente if _clipe("pulo_frente") != null else 0.0
	var fx: Vector2 = PULO_FAIXA["pulo_correndo"]
	_clipe("pulo_correndo").amostrar(lerpf(fx.x, fx.y, s) * _clipe("pulo_correndo").duracao(), _mx_pernas)
	if w_frente > 0.001:
		var fy: Vector2 = PULO_FAIXA["pulo_frente"]
		_clipe("pulo_frente").amostrar(lerpf(fy.x, fy.y, s) * _clipe("pulo_frente").duracao(), _mx_tmp)
	for i in range(L_UP, 22):
		var q: Quaternion = _mx_pernas[i]
		if w_frente > 0.001:
			var b: Quaternion = _mx_tmp[i]
			if q.dot(b) < 0.0:
				b = -b
			q = q.slerp(b, w_frente)
		_mx[i] = q

## Trecho no ar de cada clipe de pulo (fração da duração: decolagem -> pouso).
const PULO_FAIXA := {
	"pulo_correndo": Vector2(0.27, 0.55),
	"pulo_frente": Vector2(0.08, 0.68),
}

## Nadando: braçadas (clipe Swimming) quando anda, boiando em pé (Treading Water) parado.
## Os dois são clipes do Mixamo; a altura e a inclinação vêm do estado na água.
const NADO_QUADRIL := 1.24      # deitado na superfície (a linha d'água fica em 1,44)
const BOIA_QUADRIL := 0.93
func _mx_nadar(dt: float, md: Vector3) -> bool:
	var vh := Vector2(vel_local.x, vel_local.z).length()
	var quer := smoothstep(0.5, 1.8, maxf(vh, absf(vel_y) * 0.8 if nado == 2 else 0.0)) if usando == "" and drone <= 0.0 else 0.0
	_w_nada = lerpf(_w_nada, quer, 1.0 - exp(-dt * 5.0))
	var alvo := atan2(md.x, md.z) if md.length() > 0.1 and vh > 0.5 and drone <= 0.0 else 0.0
	_nado_ang = lerp_angle(_nado_ang, alvo, 1.0 - exp(-dt * 6.0))
	var inc := clampf(-vel_y / 3.0, -1.0, 1.0) * lerpf(1.1, 0.55, clampf(vh / 3.0, 0.0, 1.0)) if nado == 2 else 0.0
	_nado_inc = lerpf(_nado_inc, inc, 1.0 - exp(-dt * 4.0))
	var cn := _clipe("nadar")
	_mx_fase = fposmod(_mx_fase + dt * lerpf(0.6, 1.35, clampf(vh / 5.5, 0.0, 1.0)) / cn.duracao(), 1.0)
	var acc := _mx_somar("boiar", _mx_t, 1.0 - _w_nada, 0.0)
	acc = _mx_somar("nadar", _mx_fase * cn.duracao(), _w_nada, acc)
	var balanco := sin(_mx_fase * TAU) * 0.03 * _w_nada
	_mx_quadril = Vector3(0.0, lerpf(BOIA_QUADRIL, NADO_QUADRIL, _w_nada) + balanco, 0.0)
	if absf(_nado_ang) > 0.01 or absf(_nado_inc) > 0.01:
		var g := Quaternion(Vector3.UP, _nado_ang) * Quaternion(Vector3.RIGHT, _nado_inc)
		for i in 22:
			_mx[i] = g * (_mx[i] as Quaternion)
	return acc > 0.0

## Monta a pose Mixamo do quadro conforme velocidade e direção. Devolve false se não há clipe.
func _mx_amostrar(dt: float, agach: bool, md: Vector3) -> bool:
	if _mx.is_empty():
		_mx.resize(22)
		_mx_tmp.resize(22)
	_mx_t += dt
	var acc := 0.0
	if _emote == "emote_vitoria" and _clipe("vitoria") != null:
		acc = _mx_somar("vitoria", _emote_t, 1.0, 0.0)
		return acc > 0.0
	if not alive:
		var cm := _clipe(_mx_morte_nome)
		if cm == null:
			return false
		acc = _mx_somar(_mx_morte_nome, minf(_mx_morte_t * 1.15, cm.duracao() - 0.02), 1.0, 0.0)
		return acc > 0.0
	if vault >= 0.0:
		return _mx_vault()
	if rolar >= 0.0 and _clipe("rolar") != null:
		acc = _mx_somar("rolar", rolar, 1.0, 0.0)
		# quem anda é o corpo (Actor usa rolar_vel): o quadril só sobe e desce
		_mx_quadril = Vector3(0.0, _mx_quadril.y, 0.0)
		if absf(rolar_ang) > 0.01:
			var gq := Quaternion(Vector3.UP, rolar_ang)
			for i in 22:
				_mx[i] = gq * (_mx[i] as Quaternion)
		return acc > 0.0
	if nado > 0 and _clipe("nadar") != null and _clipe("boiar") != null:
		return _mx_nadar(dt, md)
	if stance == Actor.Stance.PRONE:
		var cd := _clipe("deitado_frente")
		if cd != null and speed > 0.05:
			# avanço do clipe (0,22 m/s) casado com a velocidade de rastejar do jogo
			_mx_fase_d = fposmod(_mx_fase_d + dt * clampf(speed / 0.9, 0.3, 1.6) / cd.duracao(), 1.0)
		var wd := smoothstep(0.05, 0.4, speed)
		acc = _mx_somar("deitado", _mx_t, 1.0 - wd, 0.0)
		if cd != null:
			acc = _mx_somar("deitado_frente", _mx_fase_d * cd.duracao(), wd, acc)
		return acc > 0.0
	var nq := _nm("queda")
	# decide o tipo de pulo no chão (velocidade na decolagem) e mantém durante o voo
	if _mx_ar < 0.05:
		_w_pulo_frente = smoothstep(1.0, 2.6, speed)
	if _mx_ar > 0.0 and _clipe(nq) != null:
		if PULO_FAIXA.has(nq):
			# pulo do Mixamo guiado pela velocidade vertical (subida -> topo -> pernas abrindo
			# para o pouso): a faixa é o trecho do clipe entre sair do chão e tocar de novo.
			# Sem arma (ou com a picareta) e andando/correndo na decolagem: pulo de passada
			# para a frente; parado: o pulo encolhido.
			var s := clampf((JUMP_V - vel_y) / (2.0 * JUMP_V), 0.0, 1.0)
			var w_frente := _w_pulo_frente if nq == "pulo_correndo" and _clipe("pulo_frente") != null else 0.0
			for par: Array in [[nq, 1.0 - w_frente], ["pulo_frente", w_frente]]:
				if float(par[1]) > 0.001:
					var fx: Vector2 = PULO_FAIXA[par[0]]
					acc = _mx_somar(par[0], lerpf(fx.x, fx.y, s) * _clipe(par[0]).duracao(), _mx_ar * float(par[1]), acc)
		else:
			acc = _mx_somar(nq, _mx_t, _mx_ar, 0.0)
			# com arma: tronco e braços do pulo com arma, pernas do pulo sem arma (passada
			# para a frente andando/correndo, encolhido parado)
			_mx_pernas_pulo()
		# o clipe pula no lugar: a altura real vem da física, aqui o quadril fica fixo
		_mx_quadril.y = lerpf(_mx_quadril.y, 0.93, _mx_ar)
		if _mx_ar >= 0.999:
			return true
	if agach:
		var wa := smoothstep(0.1, 0.6, speed)
		acc = _mx_somar(_nm("agachado"), _mx_t, (1.0 - wa) * (1.0 - _mx_ar), acc)
		if wa > 0.001:
			var dd := md if md.length() > 0.1 else Vector3.BACK
			var wl := maxf(dd.x, 0.0)
			var wr := maxf(-dd.x, 0.0)
			var wf := maxf(dd.z, 0.0)
			var wb := maxf(-dd.z, 0.0)
			var sm := maxf(wf + wb + wl + wr, 0.001)
			_mx_fase = fposmod(_mx_fase + dt * speed / ((1.92 * (wf + wl + wr) + 1.3 * wb) / sm), 1.0)
			# de lado: o clipe da direita (corpo virado para onde anda) e, para a esquerda, ele
			# espelhado — o clipe da esquerda do pacote anda de costas para o movimento
			for par: Array in [[_nm("agachado_frente"), wf], [_nm("agachado_tras"), wb],
					["r_agachado_dir", wl, true], ["r_agachado_dir", wr]]:
				var c2 := _clipe(par[0])
				if c2 != null:
					var esp := par.size() > 2
					acc = _mx_somar(par[0], (_mx_fase + (0.5 if esp else 0.0)) * c2.duracao(), wa * (1.0 - _mx_ar) * float(par[1]) / sm, acc, esp)
		if _mx_pref() == "":
			_mx_bracos_livres(wa, 1.0 - _mx_ar)
		return acc > 0.0
	var spd := speed
	var ciclo_andar := 1.63
	var ciclo_correr := 2.95   # passada mais longa = pernas mais calmas na corrida
	var w_corre := smoothstep(2.6, 4.6, spd)
	var w_sprint := smoothstep(5.2, 6.6, spd) if _clipe(_nm("correr_rapido")) != null else 0.0
	# com arma (e com a picareta) a corrida para a frente é a corrida rápida, só mais lenta
	var armado := _mx_pref() != "" and _clipe(_nm("correr_rapido")) != null
	var dist_ciclo := lerpf(lerpf(ciclo_andar, ciclo_correr, w_corre), 3.4, w_sprint)
	if armado:
		dist_ciclo = lerpf(ciclo_andar, 3.7, w_corre)
	# de lado e para trás a passada dos clipes é mais curta que a da corrida para a frente
	# (medida pelo pé apoiado): com a passada certa as pernas não patinam
	var dl := absf(md.x)
	var dt_ := maxf(-md.z, 0.0)
	var dsoma := maxf(maxf(md.z, 0.0) + dl + dt_, 0.001)
	if dl + dt_ > 0.001:
		var pl := lerpf(ciclo_andar, 2.6, w_corre)
		var pt := lerpf(1.0, 1.9, w_corre)
		dist_ciclo = (dist_ciclo * maxf(md.z, 0.0) + pl * dl + pt * dt_) / dsoma
	if spd > 0.05:
		_mx_fase = fposmod(_mx_fase + dt * spd / dist_ciclo, 1.0)
	var w_parado := 1.0 - smoothstep(0.15, 0.9, spd)
	acc = _mx_somar(_nm("parado"), _mx_t, w_parado, acc)
	var w_mov := 1.0 - w_parado
	w_parado *= 1.0 - _mx_ar
	w_mov *= 1.0 - _mx_ar
	if w_mov > 0.001:
		var d := md if md.length() > 0.1 else Vector3.BACK
		var wf := maxf(d.z, 0.0)
		var wb := maxf(-d.z, 0.0)
		var wl := maxf(d.x, 0.0)
		var wr := maxf(-d.x, 0.0)
		var soma := maxf(wf + wb + wl + wr, 0.001)
		var w_rap := 1.0 if armado else w_sprint
		var lista := [
			[_nm("andar"), wf * (1.0 - w_corre)], [_nm("correr"), wf * w_corre * (1.0 - w_rap)],
			[_nm("correr_rapido"), wf * w_corre * w_rap],
			[_nm("andar_tras"), wb * (1.0 - w_corre)], [_nm("correr_tras"), wb * w_corre],
			[_nm("andar_esq"), wl * (1.0 - w_corre)], [_nm("andar_dir"), wr * (1.0 - w_corre)],
			[_nm("correr_esq"), wl * w_corre], [_nm("correr_dir"), wr * w_corre]]
		if armado:
			# com arma: o lado esquerdo é o direito espelhado (tronco e pernas para a esquerda)
			lista[5] = [_nm("andar_dir"), wl * (1.0 - w_corre), true]
			lista[7] = [_nm("correr_dir"), wl * w_corre, true]
		for par: Array in lista:
			var nome: String = par[0]
			var c := _clipe(nome)
			if c != null:
				var esp := par.size() > 2
				# espelhado, os pés trocam: meio ciclo adiante para pisar junto com os outros
				acc = _mx_somar(nome, (_mx_fase + (0.5 if esp else 0.0)) * c.duracao(), w_mov * float(par[1]) / soma, acc, esp)
		if armado and wl + wr > 0.001:
			# de lado com arma: tronco e braços do clipe com arma, pernas do andar de lado sem arma
			_mx_pernas_lado(wl, wr, w_mov * (wl + wr) / soma, w_corre)
	return acc > 0.0

## Pernas de andar/correr de lado sem arma por cima da pose atual (peso w; w_corre 0..1).
func _mx_pernas_lado(wl: float, wr: float, w: float, w_corre: float) -> void:
	if _mx_pernas.is_empty():
		_mx_pernas.resize(22)
	var acc := 0.0
	for par: Array in [["andar_esq", wl * (1.0 - w_corre)], ["andar_dir", wr * (1.0 - w_corre)],
			["correr_esq", wl * w_corre], ["correr_dir", wr * w_corre]]:
		var c := _clipe(par[0])
		var p: float = par[1]
		if c == null or p <= 0.001:
			continue
		c.amostrar(_mx_fase * c.duracao(), _mx_tmp)
		acc += p
		for i in range(L_UP, 22):
			var b: Quaternion = _mx_tmp[i]
			if acc > p:
				var q: Quaternion = _mx_pernas[i]
				if q.dot(b) < 0.0:
					b = -b
				b = q.slerp(b, p / acc)
			_mx_pernas[i] = b
	if acc <= 0.0:
		return
	for i in range(L_UP, 22):
		var a: Quaternion = _mx[i]
		var q: Quaternion = _mx_pernas[i]
		if a.dot(q) < 0.0:
			q = -q
		_mx[i] = a.slerp(q, w)

## Agachado sem arma: os clipes agachados são de quem segura um fuzil (as mãos ficavam no
## peito, com uma arma invisível). Os braços vêm do parado/andar, soltos ao lado do corpo,
## acompanhando o giro do peito. "wa" = andando (0..1); "w" = peso sobre a pose atual.
func _mx_bracos_livres(wa: float, w: float) -> void:
	var cp := _clipe("parado")
	var ca := _clipe("andar")
	if cp == null or ca == null or w <= 0.001:
		return
	if _mx_pernas.is_empty():
		_mx_pernas.resize(22)
	cp.amostrar(_mx_t, _mx_pernas)
	ca.amostrar(_mx_fase * ca.duracao(), _mx_tmp)
	var z := Basis(_mx[SPINE2] as Quaternion).z
	var giro := Quaternion(Vector3.UP, atan2(z.x, z.z))
	for i in range(L_SH, L_UP):
		var a: Quaternion = _mx_pernas[i]
		var b: Quaternion = _mx_tmp[i]
		if a.dot(b) < 0.0:
			b = -b
		var q := giro * a.slerp(b, wa)
		if i == L_SH or i == R_SH:
			# a clavícula segue o peito inclinado
			q = (_mx[i] as Quaternion)
		var o: Quaternion = _mx[i]
		if o.dot(q) < 0.0:
			q = -q
		_mx[i] = o.slerp(q, w)

## FK com a camada Mixamo: mistura a rotação local procedural com a do clipe (+ ajuste "extra").
func _fk_mx(i: int, local_proc: Basis, extra: Basis) -> void:
	if _w_mx <= 0.001:
		_fk(i, local_proc)
		return
	var lm := (G[_pai[i]].basis.inverse() * Basis(_mx[i] as Quaternion)) * extra
	var q := local_proc.get_rotation_quaternion().slerp(lm.get_rotation_quaternion(), _w_mx)
	_fk(i, Basis(q))

## Clipes curtos por cima da pose: reação a tiro (tronco/cabeça) e arremesso (braço direito).
func _mx_sobrepor(_dt: float) -> void:
	if not alive or _mx.is_empty() or state != Actor.State.GROUND:
		return
	if _reacao < 0.55 and _clipe("atingido") != null:
		var w := sin(clampf(_reacao / 0.55, 0.0, 1.0) * PI) * 0.45
		_clipe("atingido").amostrar(0.15 + _reacao, _mx_tmp)
		for i: int in [SPINE1, SPINE2, NECK, HEAD]:
			var q := G[i].basis.get_rotation_quaternion().slerp(_mx_tmp[i] as Quaternion, w)
			_global(i, Basis(q))
	if _arremesso >= 0.0 and _clipe("granada") != null:
		var w2 := smoothstep(0.0, 0.15, _arremesso) * (1.0 - smoothstep(1.0, 1.3, _arremesso))
		_clipe("granada").amostrar(1.2 + _arremesso, _mx_tmp)
		for i: int in [SPINE2, R_SH, R_ARM, R_FORE, R_HAND]:
			var q := G[i].basis.get_rotation_quaternion().slerp(_mx_tmp[i] as Quaternion, w2)
			_global(i, Basis(q))

## Sobrescreve uma cadeia de ossos (globais) com o clipe, com peso w.
func _mx_cadeia(ossos: Array, w: float) -> void:
	if w <= 0.001:
		return
	for i: int in ossos:
		var q := G[i].basis.get_rotation_quaternion().slerp(_mx[i] as Quaternion, w)
		_global(i, Basis(q))

## Braços soltos: balançam ao contrário das pernas; correndo, cotovelos dobrados
## "bombeando"; no ar, abrem para os lados. Devolve [mão e, mão d, polo e, polo d].
func _bracos_soltos(lp: Vector3, rp: Vector3, md: Vector3, mov: float, ombro_e: Vector3, ombro_d: Vector3) -> Array:
	var hb := G[HIPS].basis
	var frente := md.normalized() if md.length() > 0.1 else Vector3.BACK
	var out := []
	var no_ar := clampf((_ar - 0.05) * 5.0, 0.0, 1.0) if state == Actor.State.GROUND else 0.0
	for lado in [0, 1]:
		var s := 1.0 if lado == 0 else -1.0
		var ombro: Vector3 = ombro_e if lado == 0 else ombro_d
		var pe: Vector3 = lp if lado == 0 else rp
		var bal := clampf(-pe.dot(frente) / 0.4, -1.0, 1.0)
		var dobra := mov * mov
		var a := Vector3(s * 0.07, -0.41 + dobra * 0.1 + maxf(bal, 0.0) * 0.1 * dobra, 0.03 + bal * (0.1 + 0.2 * mov) + dobra * 0.04)
		if speed > 6.0 and (arma < 0 or _uma_mao()):
			var corrida := Vector3(s * 0.055, -0.235 + bal * 0.12, 0.055 + bal * 0.22)
			a = a.lerp(corrida, smoothstep(6.0, 7.5, speed))
		if lobby and _emote == "" and speed < 0.2:
			a = Vector3(0.035, -0.39, 0.08) if lado == 0 else Vector3(-0.02, -0.385, 0.1)
		if sliding and lado == 0:
			a = Vector3(0.3, -0.34, -0.25)        # mão esquerda raspando o chão
		if dirigindo:
			# mãos no volante (10 e 2 horas), giram com o esterço
			a = Vector3(-s * 0.04, -0.16 + s * volante * 0.07, 0.4)
		if no_ar > 0.0:
			var sobe := clampf(vel_y / 8.0, -1.0, 1.0)
			a = a.lerp(Vector3(s * 0.25, 0.0 + (1.0 - sobe) * 0.07 + s * sin(_ar * 7.0) * 0.03, 0.12 - s * 0.03), no_ar)
		if _queda > 0.0:
			a = a.lerp(Vector3(s * 0.3, -0.3, 0.2), _queda * 0.7)
		out.append(ombro + hb * a)
	for lado in [0, 1]:
		var s := 1.0 if lado == 0 else -1.0
		var ombro: Vector3 = ombro_e if lado == 0 else ombro_d
		out.append(ombro + hb * Vector3(s * (0.1 + 0.45 * no_ar), -0.05 - 0.45 * no_ar, -0.5 + 0.2 * no_ar))
	return out

## Mostra o item selecionado ou aquele que a IA está usando.
func _atualizar_props(item: String, gole: float) -> void:
	var kit := item == "medkit" or item == "bandage"
	var lata := item == "shield"
	if (kit or lata) and _kit == null:
		_criar_props()
	if _kit == null:
		return
	_kit.visible = kit
	_lata.visible = lata
	if kit:
		var centro := G[L_HAND].origin + G[SPINE2].basis * Vector3(-0.05, 0.01, 0.06)
		if usando == "":
			centro = G[L_HAND].origin.lerp(G[R_HAND].origin, 0.5) + G[SPINE2].basis.z * 0.055
		_kit.transform = Transform3D(G[SPINE2].basis, centro)
	if lata:
		var b := G[SPINE2].basis * Basis(Vector3.RIGHT, 1.45 * gole)
		_lata.transform = Transform3D(b, G[R_HAND].origin + G[SPINE2].basis * Vector3(0.01, 0.03, 0.05))

## Os mesmos modelos do chão, no tamanho da mão.
func _criar_props() -> void:
	_kit = Node3D.new()
	_lata = Node3D.new()
	for par: Array in [[_kit, "kit", 0.42], [_lata, "capsula", 0.46]]:
		skel.add_child(par[0])
		var mi := MeshInstance3D.new()
		mi.mesh = LootPickup.malha_pronta(par[1])
		mi.material_override = LootPickup.material_realista()
		mi.scale = Vector3.ONE * float(par[2])
		mi.position.y = -0.33 * float(par[2])   # os modelos têm o centro a 0,33 m do chão
		(par[0] as Node3D).add_child(mi)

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
	# o pé sobe cedo (calcanhar para trás) e desce já esticando para a frente
	var alto := sin(pow(t2, 0.8) * PI)
	return md * passo * s + Vector3(0, alto * levanta, 0) - md * alto * levanta * 0.35

func _pes_deitado() -> Array:
	var hb := G[HIPS]
	if state == Actor.State.SKYDIVE:
		# de barriga: joelhos dobrados e pernas abertas; mergulho: pernas juntas e esticadas
		var b := sin(_t * 1.7) * 0.05
		var ab := lerpf(0.24, 0.1, mergulho)
		var y := lerpf(-0.66, -0.86, mergulho)
		var z := lerpf(-0.22, -0.04, mergulho)
		return [hb * Vector3(ab, y, z + b), hb * Vector3(-ab, y, z - b)]
	if not alive:
		return [hb * Vector3(0.16, -0.74, 0.05), hb * Vector3(-0.2, -0.73, 0.02)]
	# de bruços: pernas esticadas para trás, um pouco abertas, rentes ao chão;
	# rastejando, um joelho de cada vez puxa para o lado
	var mov := clampf(speed / 1.2, 0.0, 1.0)
	var f := sin(_fase * TAU * 0.5) * mov
	var e := hb * Vector3(0.2 + maxf(f, 0.0) * 0.2, -0.8 + maxf(f, 0.0) * 0.3, -0.02)
	var d := hb * Vector3(-0.2 - maxf(-f, 0.0) * 0.2, -0.8 + maxf(-f, 0.0) * 0.3, -0.02)
	return [e, d]

## Golpe da picareta em quadros-chave: [posição, rotação, torção do tronco, inclinação, descida].
## Prepara atrás do ombro direito, desce em diagonal até a frente-esquerda e volta.
const GUARDA_POS := Vector3(-0.135, -0.16, 0.305)
const GUARDA_ROT := Vector3(-0.64, 1.35, -0.32)
const _GOLPE := [
	[0.0, GUARDA_POS, GUARDA_ROT, 0.0, 0.0, 0.0],
	[0.18, Vector3(-0.075, 0.185, 0.34), Vector3(-2.16, 0.76, 0.0), -0.52, -0.1, 0.0],
	[0.28, Vector3(-0.035, 0.135, 0.28), Vector3(-1.04, 0.08, 0.0), -0.12, 0.08, 0.02],
	[0.38, Vector3(0.025, -0.035, 0.225), Vector3(0.14, 0.1, 0.0), 0.28, 0.3, 0.08],
	[0.54, Vector3(0.035, -0.115, 0.195), Vector3(0.43, 0.2, 0.0), 0.42, 0.32, 0.07],
	[1.0, GUARDA_POS, GUARDA_ROT, 0.0, 0.0, 0.0],
]

func _golpe_pose() -> Array:
	if _golpe <= 0.0 or arma != WeaponData.Kind.MELEE:
		return [Vector3.ZERO, Quaternion.IDENTITY, 0.0, 0.0, 0.0]
	var t := 1.0 - _golpe
	for i in _GOLPE.size() - 1:
		var a: Array = _GOLPE[i]
		var b: Array = _GOLPE[i + 1]
		if t <= b[0]:
			var u := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			# Acelera saindo do ombro e passa pelo meio do arco sem frear.
			if i == 1:
				u *= u
			elif i == 2:
				u = 1.0 - (1.0 - u) * (1.0 - u)
			else:
				u = smoothstep(0.0, 1.0, u)
			var qa := Quaternion.from_euler(a[2])
			var qb := Quaternion.from_euler(b[2])
			return [(a[1] as Vector3).lerp(b[1], u), qa.slerp(qb, u), lerpf(a[3], b[3], u), lerpf(a[4], b[4], u), lerpf(a[5], b[5], u)]
	return [Vector3.ZERO, Quaternion.IDENTITY, 0.0, 0.0, 0.0]

## Onde a arma fica (espaço do personagem), conforme o tipo, mira, corrida e deitado.
func _arma_pose(mira: Transform3D, deitado: bool, golpe: Array, alto: float) -> Transform3D:
	var corrida := clampf((speed - 6.0) / 1.5, 0.0, 1.0) if not aiming and not _tiro_mov else 0.0
	var pos := Vector3(-0.1, 0.0, 0.16)
	var rot := Basis.from_euler(Vector3(0.12 - pitch * 0.25, 0, 0))
	var uma_mao := _uma_mao()
	match arma:
		WeaponData.Kind.PISTOL:
			if aiming or _fogo > 0.0:
				# braço direito esticado, uma mão
				pos = Vector3(-0.08, 0.12, 0.5)
				rot = Basis.from_euler(Vector3(-pitch * 0.4, 0.12, 0))
			else:
				pos = Vector3(-0.2, -0.36, 0.16)
				rot = Basis.from_euler(Vector3(0.6, 0.05, 0))
		WeaponData.Kind.MELEE:
			if _golpe > 0.0:
				return mira * Transform3D(Basis(golpe[1] as Quaternion), golpe[0])
			var bal := sin(_fase * TAU) * 0.04 * clampf(speed / 7.0, 0.0, 1.0)
			return mira * Transform3D(Basis.from_euler(GUARDA_ROT + Vector3.RIGHT * bal), GUARDA_POS + Vector3.UP * absf(bal) * 0.5)
		_:
			if uma_mao:
				# SMG carregada numa mão, cano para a frente e para baixo
				pos = Vector3(-0.22, -0.32, 0.18)
				rot = Basis.from_euler(Vector3(0.45, 0.05, 0.1))
			elif aiming:
				# o quadro já vem nivelado com o olhar e na altura do ombro (mira_arma)
				pos = Vector3(-0.09, 0.0, 0.25)
				rot = Basis()
			elif _tiro_mov:
				# correndo e atirando: coronha um pouco abaixo do ombro, balançando com a passada
				var bl := sin(_mx_fase * TAU * 2.0)
				pos = Vector3(-0.12, -0.07 + bl * 0.012, 0.25)
				rot = Basis.from_euler(Vector3(bl * 0.012, cos(_mx_fase * TAU) * 0.02, 0))
	if recarga >= 0.0 and not deitado:
		# arma à frente do ombro direito, cano um pouco para cima e tombada para mostrar o
		# carregador; um tranco curto quando o carregador novo encaixa
		var r := smoothstep(0.0, 0.12, recarga) * (1.0 - smoothstep(0.88, 1.0, recarga))
		var tranco := sin(clampf((recarga - 0.7) / 0.12, 0.0, 1.0) * PI)
		pos = Vector3(-0.13, -0.13, 0.33)
		if arma == WeaponData.Kind.PISTOL:
			pos = Vector3(-0.09, -0.1, 0.36)
		return mira * Transform3D(Basis.from_euler(Vector3(-0.32 * r - 0.06 * tranco, 0.16 * r, 0.38 * r)), pos + Vector3(0, 0.02 * tranco, 0))
	if deitado:
		pos = Vector3(-0.08, 0.32, 0.0)
		rot = Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_euler(Vector3(-pitch * 0.4, 0, 0))
		return mira * Transform3D(rot, pos)
	if alto > 0.0:
		# Compensa a inclinação do tronco para manter o cano para cima.
		var bal := sin(_fase * TAU) * 0.025
		rot = rot.slerp(Basis.from_euler(Vector3(-1.52 + bal, -0.08, 0.06)), alto)
		pos = pos.lerp(Vector3(-0.26, 0.135 + bal, 0.195), alto)
	elif corrida > 0.0 and not uma_mao:
		var b2 := Basis.from_euler(Vector3(-0.5, 0.75, 0.35))
		rot = rot.slerp(b2, corrida)
		pos = pos.lerp(Vector3(-0.04, -0.12, 0.18), corrida)
	# pulo e pouso: arma segurada de lado, inclinada, na altura do quadril
	if _lado > 0.01:
		var lb := Basis.from_euler(Vector3(0.1, 0.3, 1.0)) if not uma_mao else Basis.from_euler(Vector3(0.2, 0.15, 0.9))
		rot = rot.slerp(lb, _lado)
		pos = pos.lerp(Vector3(-0.18, -0.16, 0.2) if not uma_mao else Vector3(-0.26, -0.24, 0.14), _lado)
	# recuo: arma volta e sobe
	pos += Vector3(0, 0.02, -0.06) * _recuo
	rot = rot * Basis(Vector3.RIGHT, -0.1 * _recuo)
	if recarga >= 0.0:
		var r := sin(clampf(recarga, 0.0, 1.0) * PI)
		rot = rot * Basis(Vector3.BACK, 0.35 * r) * Basis(Vector3.RIGHT, 0.2 * r)
		pos += Vector3(0.03, -0.05, 0) * r
	return mira * Transform3D(rot, pos)

## Onde a PALMA da mão esquerda apoia em cada modelo (weapon_models.gd: empunhadura na
## origem, cano em +Z): por baixo do guarda-mão do fuzil e do rifle de precisão, na telha da
## escopeta, na frente do corpo da SMG; na pistola, a mão de apoio envolve a outra.
func _apoio_mao_e() -> Vector3:
	match arma:
		WeaponData.Kind.PISTOL:
			return Vector3(0.03, -0.075, 0.0)
		WeaponData.Kind.SMG:
			return Vector3(0.012, -0.03, 0.2)
		WeaponData.Kind.SHOTGUN:
			return Vector3(0.012, -0.04, 0.41)
		WeaponData.Kind.SNIPER:
			return Vector3(0.012, -0.04, 0.38)
		WeaponData.Kind.MELEE:
			return Vector3(0.0, -0.012, 0.33)   # palma no cabo, a meio caminho da cabeça
	return Vector3(0.012, -0.03, 0.34)

## Pulso esquerdo de referência (calibra a arma no porte do clipe; ver _calib_arma).
func _empunhadura_frontal() -> Vector3:
	match arma:
		WeaponData.Kind.PISTOL:
			return Vector3(0.045, -0.085, -0.05)
		WeaponData.Kind.SMG:
			return Vector3(0.035, -0.085, 0.12)
		WeaponData.Kind.SHOTGUN, WeaponData.Kind.SNIPER:
			return Vector3(0.035, -0.07, 0.21)
		WeaponData.Kind.MELEE:
			return Vector3(0.0, -0.02, 0.26)
	return Vector3(0.035, -0.075, 0.17)

## Mão esquerda na recarga: vai ao carregador, puxa para baixo até o cinto, volta e encaixa.
func _mao_recarga(fg: Vector3) -> Vector3:
	var r := clampf(recarga, 0.0, 1.0)
	var carreg := Vector3(0.03, -0.12, 0.13)
	var fora := Vector3(0.2, -0.34, 0.06)
	if arma == WeaponData.Kind.PISTOL:
		carreg = Vector3(0.02, -0.13, -0.02)
		fora = Vector3(0.16, -0.3, -0.06)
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
## Gira um osso da coluna em volta do eixo vertical do personagem (rotação global).
func _girar_coluna(i: int, ang: float) -> void:
	if absf(ang) < 0.0005:
		return
	var p := G[_pai[i]]
	G[i] = Transform3D(Basis(Vector3.UP, ang) * G[i].basis, p * _off[i])
	_pose(i, G[i].basis)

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
func _ik(a: int, b: int, c: int, alvo: Vector3, polo: Vector3, n0: Vector3, palma := 0.0) -> void:
	_fk_pos(a)
	var r := G[a].origin
	var l1 := _off[b].length()
	# Ao mirar a palma, prolonga o antebraço só no cálculo. O pulso continua
	# no fim do osso e os dedos seguem a direção natural do antebraço.
	var l2 := _off[c].length() + palma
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
