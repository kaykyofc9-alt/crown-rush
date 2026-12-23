class_name Retratos
extends RefCounted
## Retratos dos personagens na interface (perfil, HUD, cartões). O Ghost muda com a skin
## equipada; os outros têm um só, porque a roupa deles não troca de cor.

const PASTA := "res://assets/ui/retratos/%s.webp"

## Guarda as texturas usadas: quem desenha direto no canvas (HUD) não segura a referência, e a
## textura liberada no meio do quadro saía como um círculo branco.
static var _tex := {}

static func textura(nome: String) -> Texture2D:
	if not _tex.has(nome):
		var c := PASTA % nome
		_tex[nome] = load(c) if ResourceLoader.exists(c) else null
	return _tex[nome]

## Retrato do personagem com a skin dada ("skin_xxx"; vazio = a equipada).
static func de(quem: String, skin := "") -> Texture2D:
	quem = quem.trim_suffix("_bot")
	if quem != "ghost":
		return textura("aya" if quem == "feminina" else quem)
	var t := textura(skin if skin != "" else Perfil.equipado_em("skins"))
	return t if t != null else textura("skin_ghost")

## Retrato do jogador (personagem e skin escolhidos).
static func jogador() -> Texture2D:
	return de(Perfil.personagem)

## TextureRect que preenche o espaço dado, cortando o que sobra.
static func rect(t: Texture2D, tam: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.custom_minimum_size = tam
	r.size = tam
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
