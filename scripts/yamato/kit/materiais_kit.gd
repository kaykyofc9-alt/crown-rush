extends RefCounted
# VALE SAKURA (mapa 3): MATERIAIS COMPARTILHADOS do estilo cartoon (cores vivas mas suaves, sombra
# suave, pouco brilho). Toda malha do mapa usa o NOME da superficie para achar o material aqui, e a cor
# vem da COR DO VERTICE (uma textura so por material, nada de textura por objeto). Assim cada material
# e criado uma unica vez e as malhas iguais se juntam no mesmo lote (menos draw calls no celular).
#
# Nomes conhecidos (qualquer outro nome vira "fosco"):
#   fosco      - cor do vertice, fosco (padrao: paredes, madeira pintada, pedra, metal pintado)
#   madeira    - fosco com leve veio (ruido) - madeira natural
#   telha      - telhado escuro levemente brilhante (telhas japonesas, telhado de chapa)
#   metal      - metal com um pouco de brilho (guindastes, tanques, tubos)
#   dourado    - detalhe dourado com brilho (castelo, templo)
#   vidro      - vidro azulado transparente (janelas); sem colisao propria
#   neon       - letreiro luminoso (sem luz: emissao da cor do vertice, nao recebe sombra)
#   luz        - lampada/lanterna acesa (emissao suave)
#   papel      - papel de lanterna/shoji (translucido claro, emissao fraca)
#   folhagem   - folhas (cor do vertice, sem lado de tras: cull desligado)
#   chao       - terreno (cor do vertice; feito em vale_sakura_terreno.gd)
#   agua       - agua (shader proprio: vale_sakura_agua.gdshader)
# Uso: superficie com nome N -> MatSakura.mat(N). Builders: Obra.st(N) do sobrado.gd e depois
# MatSakura.aplicar(malha) troca os materiais pelos daqui (pelo nome da superficie).
static var _mats: Dictionary={}
const BRILHO_GERAL:=1.0
const BRILHO_FOLHAGEM:=1.0
const BRILHO_CHAO:=.86

static func mat(nome: String) -> Material:
	var chave:=nome
	if not chave in ["fosco","madeira","telha","metal","dourado","vidro","neon","luz","papel","folhagem","chao","brilho","semaforo"]:chave="fosco"
	if _mats.has(chave):return _mats[chave]
	if chave=="semaforo":
		# lâmpadas dos semáforos: ciclo central no shader (ver semaforo.gdshader)
		var sm:=ShaderMaterial.new()
		sm.shader=load("res://scripts/yamato/kit/semaforo.gdshader")
		_mats[chave]=sm
		return sm
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.roughness=.92
	m.metallic_specular=.25
	match chave:
		"madeira":
			m.roughness=.85
		"telha":
			m.roughness=.55;m.metallic_specular=.45
		"metal":
			m.roughness=.45;m.metallic=.35;m.metallic_specular=.5
		"dourado":
			m.roughness=.35;m.metallic=.7;m.metallic_specular=.6
		"vidro":
			m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color=Color(.62,.8,.95,.45)
			m.roughness=.08;m.metallic_specular=.8
			m.cull_mode=BaseMaterial3D.CULL_DISABLED
		"neon":
			m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			m.emission_enabled=true;m.emission=Color.WHITE;m.emission_energy_multiplier=1.6
			m.disable_receive_shadows=true
		"luz":
			m.emission_enabled=true;m.emission=Color("ffd9a0");m.emission_energy_multiplier=.9
		"papel":
			m.emission_enabled=true;m.emission=Color("ffcf8a");m.emission_energy_multiplier=.35
			m.cull_mode=BaseMaterial3D.CULL_DISABLED
		"folhagem":
			m.cull_mode=BaseMaterial3D.CULL_DISABLED
			m.roughness=1.0;m.metallic_specular=.1
		"brilho":
			# cor do vertice sem luz (parece acesa): pontas das flores da arvore gigante
			m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode=BaseMaterial3D.CULL_DISABLED
			m.disable_receive_shadows=true
		"chao":
			# sem reflexo: encosta com brilho do ceu parecia agua
			m.roughness=1.0;m.metallic_specular=0.0
	# Sakura v2: brilho base (a luz da partida e forte; com a cor pura do vertice a grama e as copas
	# "estouravam"). Neon/luz/papel ficam de fora (sao emissivos).
	if not chave in ["neon","luz","papel","vidro","brilho"]:
		var f:float=BRILHO_CHAO if chave=="chao" else (BRILHO_FOLHAGEM if chave=="folhagem" else BRILHO_GERAL)
		m.albedo_color=Color(f,f,f,m.albedo_color.a)
	_mats[chave]=m
	return m

# troca o material de cada superficie pelo material compartilhado com o mesmo nome
static func aplicar(malha: ArrayMesh) -> ArrayMesh:
	if malha==null:return malha
	for i in malha.get_surface_count():
		malha.surface_set_material(i,mat(malha.surface_get_name(i)))
	return malha

# PALETA (referencia: imagem do mapa). Use estas cores para manter o visual consistente.
# Sakura v2: paleta SUAVIZADA (saturacao -20%, brancos ate 90%: nao estouram na tela); original em backup
const C:={
	"branco_castelo":Color("e6e2d9"),"vermelho_jp":Color("c24d49"),"vermelho_escuro":Color("8e3534"),
	"telha_escura":Color("3d414a"),"telha_azulada":Color("353f4f"),"dourado":Color("e2bc5d"),
	"madeira_clara":Color("b9936d"),"madeira":Color("8a6446"),"madeira_escura":Color("5a402f"),
	"pedra":Color("9a9a97"),"pedra_escura":Color("6f706f"),"palha":Color("c9ac75"),
	"sakura":Color("eda4b2"),"sakura_claro":Color("f3c6cd"),"sakura_escuro":Color("de7f93"),
	"pinheiro":Color("3b6b44"),"folha":Color("5e9a4d"),"folha_clara":Color("8ac262"),
	"outono_laranja":Color("e68c53"),"outono_amarelo":Color("e6c25a"),"bambu":Color("99bf61"),
	"grama":Color("7fbf59"),"grama_escura":Color("5e9a48"),"terra":Color("b0926b"),"areia":Color("e6d7ad"),
	"rocha":Color("8e9094"),"neve":Color("dee0e6"),"asfalto":Color("4c4f55"),"faixa":Color("e6e6df"),
	"agua":Color("47aec9"),"agua_funda":Color("35789e"),
	"neon_rosa":Color("eb59b0"),"neon_ciano":Color("4cdeeb"),"neon_roxo":Color("ac64eb"),"neon_amarelo":Color("ebd255"),
	"vermelho_ind":Color("d2594f"),"branco_ind":Color("e6e4df"),"conteiner_azul":Color("4a7eb8"),
	"conteiner_verde":Color("509a67"),"conteiner_laranja":Color("e69853"),
}
