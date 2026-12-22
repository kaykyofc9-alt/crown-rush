extends SceneTree
## Regrava só as malhas das espécies (veg/<especie>_perto.res e _longe.res), sem mexer
## nas posições (vegetacao.dat). Depois rode gerar_colisao_visual.gd -- --veg.
const Veg := preload("res://scripts/yamato/vegetacao_yamato.gd")
func _initialize() -> void:
	for e in Veg.ESPECIES:
		ResourceSaver.save(Veg.malha(e, false), "res://maps/yamato/veg/%s_perto.res" % e, ResourceSaver.FLAG_COMPRESS)
		ResourceSaver.save(Veg.malha(e, true), "res://maps/yamato/veg/%s_longe.res" % e, ResourceSaver.FLAG_COMPRESS)
		print("malha ", e)
	quit()
