// Vegetação do Yamatō (MultiMesh). INSTANCE_CUSTOM: rgb = tom (0,5 = neutro), a = fase do vento.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform float vento = 1.0;
uniform bool balanca = true;
uniform float translucidez = 0.3;
uniform float brilho_proprio = 0.18;
void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	if (balanca) {
		float h = max(VERTEX.y - 1.5, 0.0);
		float s = sin(TIME * 1.3 + cd.a * 6.283 + VERTEX.x * 0.35) * 0.018 * h * vento;
		VERTEX.x += s;
		VERTEX.z += s * 0.7;
	}
	COLOR.rgb *= cd.rgb * 2.0;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	BACKLIGHT = COLOR.rgb * translucidez;
	EMISSION = COLOR.rgb * brilho_proprio;
}
