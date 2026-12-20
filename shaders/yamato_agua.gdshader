// Água cartoon opaca (barata no celular): cor pela profundidade lida de uma textura de
// alturas do terreno, espuma na margem e ondulação por ruído.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;
uniform sampler2D alturas : filter_linear, repeat_disable;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float tamanho_mapa = 4000.0;
uniform vec3 raso : source_color = vec3(0.36, 0.86, 0.88);
uniform vec3 medio : source_color = vec3(0.13, 0.62, 0.82);
uniform vec3 fundo : source_color = vec3(0.07, 0.33, 0.62);
uniform vec3 espuma : source_color = vec3(0.95, 0.99, 1.0);
uniform float ondas = 0.25;
varying vec3 mundo;
void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float o = sin(mundo.x * 0.05 + TIME * 1.2) * cos(mundo.z * 0.045 + TIME * 0.9);
	VERTEX.y += o * ondas;
	mundo.y += o * ondas;
}
void fragment() {
	vec2 uv = mundo.xz / tamanho_mapa + 0.5;
	float chao = -30.0;
	if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
		chao = texture(alturas, uv).r;
	}
	float prof = max(mundo.y - chao, 0.0);
	vec2 t = vec2(TIME * 0.012, TIME * 0.008);
	vec4 n1 = texture(ruido, mundo.xz * 0.02 + t);
	vec4 n2 = texture(ruido, mundo.xz * 0.05 - t * 1.7);
	vec3 c = mix(raso, medio, smoothstep(0.4, 4.0, prof));
	c = mix(c, fundo, smoothstep(5.0, 26.0, prof));
	// manchas claras de reflexo (cartoon)
	float brilho = smoothstep(0.66, 0.7, n1.r * 0.6 + n2.g * 0.4);
	c = mix(c, c + vec3(0.12, 0.14, 0.14), brilho * 0.6);
	// espuma na margem: faixa que pulsa com o tempo
	float faixa = 0.55 + 0.25 * sin(TIME * 1.6 + n1.b * 6.0);
	float esp = 1.0 - smoothstep(faixa * 0.6, faixa, prof + (n2.r - 0.5) * 0.5);
	c = mix(c, espuma, clamp(esp, 0.0, 1.0) * 0.9);
	ALBEDO = c;
	ROUGHNESS = 0.12;
	METALLIC = 0.0;
	SPECULAR = 0.35;
	NORMAL_MAP = vec3(0.5 + (n1.g - 0.5) * 0.35, 0.5 + (n2.b - 0.5) * 0.35, 1.0);
}
