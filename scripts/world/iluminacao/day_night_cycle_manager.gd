class_name DayNightCycleManager
extends Node
## Ciclo de dia e noite. Só existe quando ligado: desligado, a partida usa a iluminação
## original sem nenhum nó a mais (crown_rush/ciclo_dia_noite no projeto, ou "-- --ciclo=1").
##
## Por que é leve:
## - UMA luz com sombra, a que já existia: de dia é o sol, à noite a lua; a troca acontece com
##   a luz quase apagada.
## - O céu que se vê é uma cúpula própria. O Sky da Godot continua o mesmo (só para ambiente e
##   reflexo) e nunca muda, então a radiância é calculada uma única vez.
## - A hora sai do relógio da partida, não da soma de deltas: todos com o mesmo relógio veem o
##   mesmo céu, a 30 ou a 120 FPS. Pela rede bastam hora inicial, duração e relógio.
## - Curvas e gradientes viram tabelas no começo; durante a partida são só leituras.

signal time_of_day_changed(hour: float)
signal day_started
signal night_started
signal phase_changed(previous_phase: int, new_phase: int)
signal sunrise_started
signal sunset_started

enum Fase { NOITE, AMANHECER, NASCER, MANHA, MEIO_DIA, TARDE, POR_DO_SOL, CREPUSCULO }
const NOMES_FASE := ["Noite", "Amanhecer", "Nascer do sol", "Manhã", "Meio-dia", "Tarde", "Pôr do sol", "Crepúsculo"]

@export_group("Tempo")
## Minutos reais para um dia inteiro.
@export_range(1.0, 120.0, 0.5) var cycle_duration_minutes: float = 18.0
## Hora do jogo quando o relógio da partida está em zero.
@export_range(0.0, 24.0, 0.1) var initial_hour: float = 6.0
@export var time_multiplier: float = 1.0
@export var cycle_enabled: bool = true
## Hora em que cada fase começa: amanhecer, nascer, manhã, meio-dia, tarde, pôr do sol, crepúsculo, noite.
@export var fases := PackedFloat32Array([4.5, 6.0, 8.0, 12.0, 16.0, 18.0, 19.5, 20.0])
@export_group("Aparência")
@export var profile: DayNightProfile
@export_group("Otimização")
## Vezes por segundo em que o sol anda e as cores mudam (0,33° por segundo: 10 já parece contínuo).
@export_range(1.0, 60.0, 1.0) var updates_per_second: float = 10.0
## Vezes por segundo da neblina, nuvens e luzes da cidade.
@export_range(0.5, 10.0, 0.5) var slow_updates_per_second: float = 3.0

var current_hour := 6.0
var normalized_time := 0.25
var phase := Fase.NOITE
var _luz: DirectionalLight3D
var _env: Environment
var _ceu: ShaderMaterial
var _cupula: MeshInstance3D
var _cidade: NightEmissiveController
var _relogio: Callable              # devolve os segundos da partida
var _ajuste := 0.0                  # correção (ressincronizar, ferramenta de teste), em segundos
var _ajuste_alvo := 0.0
var _congelado := -1.0
var _t_luz := 0.0
var _t_lento := 0.0
var _pronto := false
var _alto := true                   # qualidade: halo do sol e estrelas

const N := 288                      # tabela: um valor a cada 5 minutos do jogo
var _tab_cor := {}
var _tab_val := {}
var _leste := Vector3.RIGHT
var _alto_dir := Vector3.UP

static func ligado() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ciclo="):
			return int(a.get_slice("=", 1)) != 0
	return bool(ProjectSettings.get_setting("crown_rush/ciclo_dia_noite", false))

func setup(env: Environment, luz: DirectionalLight3D, mapa: Node, relogio: Callable, qualidade: int) -> void:
	_env = env
	_luz = luz
	_relogio = relogio
	_alto = qualidade >= 1
	if profile == null:
		profile = load("res://resources/iluminacao/dia_padrao.tres")
	_montar_tabelas()
	# trajetória: círculo inclinado que passa pelo leste, pela altura máxima ao meio-dia e pelo oeste
	var frente := Basis(Vector3.UP, deg_to_rad(profile.azimute)) * Vector3.BACK   # lado de onde vem o sol ao meio-dia
	_leste = Vector3.UP.cross(frente).normalized()
	var alt := deg_to_rad(profile.altura_maxima)
	_alto_dir = (frente * cos(alt) + Vector3.UP * sin(alt)).normalized()
	_env.background_mode = Environment.BG_COLOR     # quem desenha o céu é a cúpula
	_env.background_color = Color.BLACK
	# o Sky não pode enxergar o sol: cada passo do sol refaria a radiância (custava 1 a 3 ms de GPU)
	_luz.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_luz.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # gira fora do passo de física
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.fog_aerial_perspective = 0.0               # a cor da neblina já segue o horizonte
	_criar_cupula()
	_cidade = NightEmissiveController.new()
	add_child(_cidade)
	_cidade.setup(mapa)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hora="):
			initial_hour = float(a.get_slice("=", 1))
	_pronto = true
	_ler_relogio(0.0)
	phase = _fase_de(current_hour)
	_aplicar_luz()
	_aplicar_lento()

func _criar_cupula() -> void:
	var esf := SphereMesh.new()
	esf.radius = 1.0
	esf.height = 2.0
	esf.radial_segments = 24
	esf.rings = 14
	_ceu = ShaderMaterial.new()
	var sh: Shader = load("res://scripts/world/iluminacao/day_night_sky.gdshader")
	if not _alto:
		var simples := Shader.new()
		simples.code = sh.code.replace("//SIMPLES", "#define SIMPLES")
		sh = simples
	_ceu.shader = sh
	_ceu.render_priority = -100
	_cupula = MeshInstance3D.new()
	_cupula.name = "Ceu"
	_cupula.mesh = esf
	_cupula.material_override = _ceu
	_cupula.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cupula.custom_aabb = AABB(Vector3.ONE * -50000.0, Vector3.ONE * 100000.0)
	_cupula.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cupula)

func _montar_tabelas() -> void:
	for k in ["luz_cor", "ceu_topo", "ceu_horizonte", "ceu_baixo", "ambiente_cor", "neblina_cor"]:
		var g: Gradient = profile.get(k)
		var t := PackedColorArray()
		for i in N + 1:
			t.append(g.sample(float(i) / N))
		_tab_cor[k] = t
	for k in ["luz_energia", "estrelas", "lua", "ambiente_energia", "ceu_energia", "neblina_densidade", "cidade"]:
		var c: Curve = profile.get(k)
		var t := PackedFloat32Array()
		for i in N + 1:
			t.append(c.sample(float(i) / N))
		_tab_val[k] = t

func _cor(k: String) -> Color:
	var x := normalized_time * N
	var i := int(x)
	var t: PackedColorArray = _tab_cor[k]
	return t[i].lerp(t[i + 1], x - i)

## Cor do céu desta hora ("ceu_topo", "ceu_horizonte"...): a água usa no reflexo.
func cor_ceu(k: String) -> Color:
	return _cor(k)

## Mostra ou esconde a cúpula do céu (câmera debaixo d'água).
func mostrar_ceu(sim: bool) -> void:
	_cupula.visible = sim

func _val(k: String) -> float:
	var x := normalized_time * N
	var i := int(x)
	var t: PackedFloat32Array = _tab_val[k]
	return lerpf(t[i], t[i + 1], x - i)

# ------------------------------------------------------------------ relógio
func _ler_relogio(delta: float) -> void:
	if _ajuste != _ajuste_alvo:
		# pequena divergência de relógio: corrige aos poucos, sem salto no céu
		_ajuste = move_toward(_ajuste, _ajuste_alvo, maxf(absf(_ajuste_alvo - _ajuste) * 2.0, 0.5) * delta)
	var seg: float = _congelado if _congelado >= 0.0 else (float(_relogio.call()) * time_multiplier + _ajuste)
	normalized_time = clampf(fposmod(initial_hour / 24.0 + seg / (cycle_duration_minutes * 60.0), 1.0), 0.0, 0.999999)
	current_hour = normalized_time * 24.0

## Servidor/evento: acerta a hora. "suave" corrige devagar; false muda na hora.
func definir_hora(hora: float, suave := false) -> void:
	var dur := cycle_duration_minutes * 60.0
	var dif := fposmod(hora / 24.0 - normalized_time + 0.5, 1.0) - 0.5
	if _congelado >= 0.0:
		_congelado = fposmod(_congelado + dif * dur, dur)
	else:
		_ajuste_alvo = _ajuste + dif * dur     # a partir da hora aplicada: correções seguidas não se somam
	if not suave:
		_ajuste = _ajuste_alvo
		atualizar_agora()

func pausar(sim: bool) -> void:
	var dur := cycle_duration_minutes * 60.0
	if sim and _congelado < 0.0:
		_congelado = fposmod((normalized_time - initial_hour / 24.0) * dur, dur)
	elif not sim and _congelado >= 0.0:
		var h := current_hour
		_congelado = -1.0
		_ler_relogio(0.0)
		definir_hora(h)

func pausado() -> bool:
	return _congelado >= 0.0

## Muda a velocidade sem mudar a hora de agora (ferramenta de teste).
func definir_velocidade(v: float) -> void:
	var h := current_hour
	time_multiplier = v
	_ler_relogio(0.0)
	definir_hora(h)

func atualizar_agora() -> void:
	_ler_relogio(0.0)
	_aplicar_luz()
	_aplicar_lento()
	_conferir_fase()

func eh_noite() -> bool:
	return phase == Fase.NOITE

func _process(delta: float) -> void:
	if not _pronto or not cycle_enabled:
		return
	_t_luz += delta
	if _t_luz < 1.0 / updates_per_second:
		return
	var passo := _t_luz - fmod(_t_luz, 1.0 / updates_per_second)
	_ler_relogio(passo)
	_t_lento += passo
	_t_luz = fmod(_t_luz, 1.0 / updates_per_second)
	_aplicar_luz()
	if _t_lento >= 1.0 / slow_updates_per_second:
		_t_lento = fmod(_t_lento, 1.0 / slow_updates_per_second)
		_aplicar_lento()
		_conferir_fase()
		time_of_day_changed.emit(current_hour)

# ------------------------------------------------------------------ luz e céu
func direcao_sol(t: float) -> Vector3:
	var a := TAU * (t - 0.25)
	return _leste * cos(a) + _alto_dir * sin(a)

func _aplicar_luz() -> void:
	var sol := direcao_sol(normalized_time)
	var lua := -sol
	lua = (lua + Vector3.UP * 0.12).normalized()
	var de_dia := current_hour >= profile.troca_manha and current_hour < profile.troca_noite
	var d := sol if de_dia else lua
	# a luz não desce até o horizonte: as sombras não ficam infinitas
	var alt := asin(clampf(d.y, -1.0, 1.0))
	var minima := deg_to_rad(profile.luz_altura_minima)
	if alt < minima + 0.2:
		alt = minima + 0.2 * exp((alt - minima - 0.2) / 0.2)
		var plano := Vector3(d.x, 0, d.z).normalized()
		d = plano * cos(alt) + Vector3.UP * sin(alt)
	_luz.basis = Basis.looking_at(-d, Vector3.UP)
	_luz.light_color = _cor("luz_cor")
	_luz.light_energy = _val("luz_energia")
	_ceu.set_shader_parameter("topo", _cor("ceu_topo"))
	_ceu.set_shader_parameter("horizonte", _cor("ceu_horizonte"))
	_ceu.set_shader_parameter("baixo", _cor("ceu_baixo"))
	_ceu.set_shader_parameter("sol_dir", sol)
	_ceu.set_shader_parameter("sol_cor", _cor("luz_cor"))
	_ceu.set_shader_parameter("brilho_poente", clampf(1.0 - absf(sol.y) / 0.5, 0.0, 1.0) if _alto else 0.0)
	_ceu.set_shader_parameter("lua_dir", lua)
	_ceu.set_shader_parameter("lua", _val("lua"))
	_ceu.set_shader_parameter("estrelas", _val("estrelas"))

func _aplicar_lento() -> void:
	var noite := _val("estrelas")
	# a energia fica em 1, como no original; a força do preenchimento vai na cor (ao meio-dia, preto)
	var amb := _cor("ambiente_cor") * _val("ambiente_energia")
	amb.a = 1.0
	_env.ambient_light_color = amb
	_env.ambient_light_energy = 1.0
	_env.background_energy_multiplier = _val("ceu_energia")
	_env.fog_light_color = _cor("neblina_cor")
	_env.fog_density = _val("neblina_densidade")
	RenderingServer.global_shader_parameter_set("noite", noite)
	_cidade.aplicar(_val("cidade"), noite, Color(0.55, 0.6, 0.7).lerp(_cor("ceu_horizonte"), clampf(1.0 - _val("ceu_energia"), 0.0, 0.8)))

# ------------------------------------------------------------------ fases
func _fase_de(h: float) -> int:
	var f := Fase.NOITE
	for i in fases.size():
		if h >= fases[i]:
			f = [Fase.AMANHECER, Fase.NASCER, Fase.MANHA, Fase.MEIO_DIA, Fase.TARDE, Fase.POR_DO_SOL, Fase.CREPUSCULO, Fase.NOITE][i]
	return f

func nome_fase() -> String:
	return NOMES_FASE[phase]

func _conferir_fase() -> void:
	var nova := _fase_de(current_hour)
	if nova == phase:
		return
	var antes := phase
	phase = nova as Fase
	phase_changed.emit(antes, nova)
	match nova:
		Fase.NASCER:
			sunrise_started.emit()
			day_started.emit()
		Fase.POR_DO_SOL:
			sunset_started.emit()
		Fase.NOITE:
			night_started.emit()
