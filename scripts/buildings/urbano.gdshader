shader_type spatial;
render_mode specular_disabled;

// Luz de preenchimento pintada, sem luzes locais ou passes extras.
// A cor do kit chega em sRGB, com a sombra de contato já nos vértices.
uniform float preenchimento = 0.32;
global uniform float noite;   // 0 de dia (e sempre que o ciclo está desligado)

void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), COLOR.rgb));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * (1.0 - preenchimento);
	EMISSION = COLOR.rgb * vec3(1.05, 0.96, 0.84) * preenchimento * mix(1.0, 0.5, noite);
}
