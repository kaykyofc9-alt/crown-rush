// Folhagem da vegetação V2: cartões com recorte (alpha scissor) + miolos opacos (UV.x < 0).
// Alfa "afiado" pela derivada: a borda continua nítida e a copa não rala nos mipmaps distantes.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled, cull_disabled;
#include "res://scripts/yamato/veg_v2_vento.gdshaderinc"
uniform sampler2D folhas : source_color, filter_linear_mipmap;
uniform float corte = 0.45;

void vertex() {
	VERTEX = vento_v2(VERTEX, COLOR.a, INSTANCE_CUSTOM, MODEL_MATRIX, TIME);
	COLOR.rgb *= INSTANCE_CUSTOM.rgb * 2.0;
}

void fragment() {
	// face de trás: o Godot inverte a normal; a folhagem usa a normal "da copa" dos dois lados
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 t = UV.x < -0.5 ? vec4(1.0) : texture(folhas, UV);
	float a = (t.a - corte) / max(fwidth(t.a), 0.0001) + 0.5;
	ALPHA = clamp(a, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = COLOR.rgb * t.rgb;
	BACKLIGHT = COLOR.rgb * 0.35;
	ROUGHNESS = 1.0;
}
