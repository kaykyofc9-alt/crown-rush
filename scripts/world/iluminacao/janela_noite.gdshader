// Vidro das janelas com o ciclo ligado: igual ao original de dia; à noite parte delas acende.
// Uma luz por vidraça sairia caro: aqui é só cor, no mesmo desenho que o vidro já fazia.
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
global uniform float cidade_acesa;
varying flat float acesa;

void vertex() {
	vec3 o = floor(MODEL_MATRIX[3].xyz * 0.7);
	acesa = step(fract(sin(dot(o, vec3(12.99, 78.23, 37.72))) * 4375.85), 0.62);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), COLOR.rgb));
	}
}

void fragment() {
	float a = acesa * cidade_acesa;
	ALBEDO = COLOR.rgb * vec3(0.342, 0.604, 0.888) * (1.0 - a * 0.9);
	ROUGHNESS = 0.08;
	SPECULAR = mix(0.8, 0.15, a);
	EMISSION = vec3(1.0, 0.4, 0.09) * a * 0.9;
	ALPHA = COLOR.a * mix(0.45, 0.88, a);
}
