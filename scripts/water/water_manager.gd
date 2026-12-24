class_name WaterManager
extends Node3D
## Porta de entrada da água: regiões, consulta de altura, relógio das ondas e aparência.
## Um por partida (WaterManager.atual). O mapa diz onde a água fica (GameMap.corpos_agua);
## aqui nada do mapa muda de lugar.

static var atual: WaterManager
const CONFIG := preload("res://resources/water/water_config.tres")

var corpos: Array[WaterBody] = []
var nivel_max := 0.0
var mapa: GameMap
var tempo := 0.0                      # relógio das ondas (o mesmo no shader e no jogo)
var materiais: Array[ShaderMaterial] = []
var interacao: WaterInteraction
var _amp := 1.0
var _oceano: MeshInstance3D
var _cor_t := 0.0
var _arena: Node

func _enter_tree() -> void:
	atual = self

func _exit_tree() -> void:
	if atual == self:
		atual = null

func setup(p_mapa: GameMap, p_arena: Node, qualidade: int) -> void:
	mapa = p_mapa
	_arena = p_arena
	corpos = p_mapa.corpos_agua()
	nivel_max = -INF
	for c in corpos:
		nivel_max = maxf(nivel_max, c.nivel_max)
	materiais = p_mapa.materiais_agua()
	_oceano = p_mapa.malha_oceano()
	_amp = 0.0 if qualidade == 0 else 1.0
	for m in materiais:
		m.set_shader_parameter("amplitude", float(m.get_shader_parameter("amplitude")) * _amp)
	if p_arena:
		interacao = WaterInteraction.new()
		interacao.name = "Interacao"
		add_child(interacao)
		interacao.setup(self, p_arena, qualidade)

## Região de água nesse ponto (a mais alta que cobre o chão), ou null.
func corpo_em(x: float, z: float) -> WaterBody:
	var melhor: WaterBody = null
	var y := mapa.height_at(x, z)
	for c in corpos:
		var h := c.altura(x, z)
		if h > y:
			y = h
			melhor = c
	return melhor

## Altura e região numa consulta só: devolve a altura (-INF = terra) e deixa a região em
## amostra_corpo e o terreno em amostra_chao.
var amostra_corpo: WaterBody
var amostra_chao := 0.0
func amostrar(x: float, z: float) -> float:
	amostra_corpo = null
	amostra_chao = mapa.height_at(x, z)
	var y := amostra_chao
	for c in corpos:
		if c.nivel_max > y:
			var h := c.altura(x, z)
			if h > y:
				y = h
				amostra_corpo = c
	return y if amostra_corpo else -INF

## Altura da água nesse ponto, ou -INF se ali é terra.
func superficie(x: float, z: float) -> float:
	var chao := mapa.height_at(x, z)
	var y := chao
	for c in corpos:
		if c.nivel_max > y:
			y = maxf(y, c.altura(x, z))
	return y if y > chao else -INF

## Atalhos seguros quando não há partida (menu, testes): false.
static func dentro(p: Vector3) -> bool:
	return atual != null and atual.superficie(p.x, p.z) > p.y

static func sobre_agua(p: Vector3) -> bool:
	return atual != null and atual.superficie(p.x, p.z) > -INF and atual.superficie(p.x, p.z) > p.y - 1.0

## Balanço visual da onda nesse ponto (0 no Baixo). Perto da margem ela some, como no shader.
func onda(x: float, z: float) -> float:
	if _amp == 0.0:
		return 0.0
	var y := amostrar(x, z)
	return onda_de(amostra_corpo, y - amostra_chao, x, z) if amostra_corpo else 0.0

## O mesmo, para quem já sabe a região e a profundidade do terreno ali.
func onda_de(c: WaterBody, fundo: float, x: float, z: float) -> float:
	if _amp == 0.0 or c.perfil.altura_onda <= 0.0:
		return 0.0
	return WaterSurfaceSampler.onda(x, z, tempo * c.perfil.velocidade_onda, c.perfil.altura_onda) * smoothstep(0.3, 4.0, fundo)

func _process(delta: float) -> void:
	tempo = fmod(tempo + delta, 3600.0)
	for m in materiais:
		m.set_shader_parameter("tempo", tempo)
	var cam := get_viewport().get_camera_3d()
	if cam and _oceano:
		# a malha do mar anda com a câmera, em passos (as ondas são calculadas no mundo)
		var p := cam.global_position.snapped(Vector3.ONE * 8.0)
		_oceano.global_position = Vector3(p.x, 0.0, p.z)
	_cor_t -= delta
	if _cor_t <= 0.0:
		_cor_t = 0.3
		_cor_do_ceu()

## Reflexo do céu: usa as cores do ciclo de dia e noite que já existe (sem outro relógio).
func _cor_do_ceu() -> void:
	var horizonte := Color(0.72, 0.86, 0.98)
	var topo := Color(0.3, 0.62, 1.0)
	var forca := 1.0
	var ciclo: DayNightCycleManager = _arena.get("ciclo") if _arena else null
	if ciclo:
		horizonte = ciclo.cor_ceu("ceu_horizonte")
		topo = ciclo.cor_ceu("ceu_topo")
	for m in materiais:
		m.set_shader_parameter("ceu", horizonte.lerp(topo, 0.45) * forca)
