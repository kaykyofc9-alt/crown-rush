class_name NightEmissiveController
extends Node
## Cidade à noite. Não procura postes nem janelas: mexe só nos poucos materiais que o mapa
## inteiro divide, e apenas quando a intensidade muda de verdade (entardecer e amanhecer).

var _mats: Array = []        # [material, energia de dia, energia de noite]
var _nuvens: StandardMaterial3D
var _valor := -1.0
var _janela: ShaderMaterial
var _grupos_vidro: Array = []

func setup(mapa: Node) -> void:
	var kit: GDScript = load("res://scripts/yamato/kit/materiais_kit.gd")
	for m in [["luz", 0.9, 2.6], ["papel", 0.35, 1.5]]:
		_mats.append([kit.mat(m[0]), m[1], m[2]])
	var nv := mapa.get_node_or_null("Nuvens") as MeshInstance3D
	if nv:
		_nuvens = nv.material_override
	_janela = ShaderMaterial.new()
	_janela.shader = load("res://scripts/world/iluminacao/janela_noite.gdshader")
	Vidracas.trocar_material(_janela)

func aplicar(cidade: float, noite: float, cor_nuvem: Color) -> void:
	if _nuvens:
		_nuvens.emission = cor_nuvem
		_nuvens.emission_energy_multiplier = lerpf(0.45, 0.06, noite)
		_nuvens.albedo_color = Color.WHITE.lerp(Color(0.42, 0.45, 0.6), noite)
	if absf(cidade - _valor) < 0.02 and not (cidade != _valor and (cidade == 0.0 or cidade == 1.0)):
		return
	_valor = cidade
	RenderingServer.global_shader_parameter_set("cidade_acesa", cidade)
	for m in _mats:
		(m[0] as StandardMaterial3D).emission_energy_multiplier = lerpf(m[1], m[2], cidade)

## Devolve tudo como era (os materiais são compartilhados com a próxima partida).
func restaurar() -> void:
	RenderingServer.global_shader_parameter_set("cidade_acesa", 0.0)
	RenderingServer.global_shader_parameter_set("noite", 0.0)
	for m in _mats:
		(m[0] as StandardMaterial3D).emission_energy_multiplier = m[1]
	if _nuvens:
		_nuvens.emission = Color(0.55, 0.6, 0.7)
		_nuvens.emission_energy_multiplier = 0.45
		_nuvens.albedo_color = Color.WHITE
	Vidracas.trocar_material(null)

func _exit_tree() -> void:
	restaurar()
