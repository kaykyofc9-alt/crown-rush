// Uma chamada por MultiMesh. COLOR.a é uma máscara de vento, não opacidade.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform float vento = 1.0;
global uniform float noite;

void vertex() {
	if (COLOR.a > 0.5 && vento > 0.0) {
		float h = max(VERTEX.y - 1.5, 0.0);
		float s = sin(TIME * 1.3 + INSTANCE_CUSTOM.a * 6.283 + VERTEX.x * 0.35) * 0.018 * h * vento;
		VERTEX.xz += vec2(s, s * 0.7);
	}
	COLOR.rgb *= INSTANCE_CUSTOM.rgb * 2.0;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	BACKLIGHT = COLOR.rgb * (0.3 * COLOR.a);
	EMISSION = COLOR.rgb * mix(0.08, 0.18, COLOR.a) * mix(1.0, 0.25, noite);
}
