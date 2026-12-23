// Casca da vegetação V2 (troncos, galhos, raízes): opaca, textura repetida + normal map leve.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
#include "res://scripts/yamato/veg_v2_vento.gdshaderinc"
uniform sampler2D casca : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D casca_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float relevo = 0.7;

void vertex() {
	VERTEX = vento_v2(VERTEX, COLOR.a, INSTANCE_CUSTOM, MODEL_MATRIX, TIME);
	COLOR.rgb *= INSTANCE_CUSTOM.rgb * 2.0;
}

void fragment() {
	ALBEDO = COLOR.rgb * texture(casca, UV).rgb;
	NORMAL_MAP = texture(casca_n, UV).rgb;
	NORMAL_MAP_DEPTH = relevo;
	ROUGHNESS = 1.0;
}
