// Terreno cartoon do Yamatō. Pesos na cor do vértice: R areia, G rocha, B neve, A terra.
// Grama = o que sobra. Variação de cor por ruído em espaço de mundo (sem UV).
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform vec3 grama_a : source_color = vec3(0.32, 0.62, 0.20);
uniform vec3 grama_b : source_color = vec3(0.56, 0.76, 0.27);
uniform vec3 grama_c : source_color = vec3(0.22, 0.48, 0.18);
uniform vec3 areia : source_color = vec3(0.93, 0.84, 0.60);
uniform vec3 rocha : source_color = vec3(0.55, 0.53, 0.52);
uniform vec3 rocha_escura : source_color = vec3(0.38, 0.37, 0.40);
uniform vec3 neve : source_color = vec3(0.95, 0.97, 1.0);
uniform vec3 neve_sombra : source_color = vec3(0.72, 0.8, 0.96);
uniform vec2 centro_pico = vec2(270.0, -1314.0);
uniform vec3 terra : source_color = vec3(0.66, 0.50, 0.33);
uniform float detalhe = 1.0;
// Biomas: cor do chão e tinta da rocha (rgb) com força (a), mapa inteiro em 512 px.
uniform sampler2D bioma_chao : source_color, hint_default_transparent, filter_linear, repeat_disable;
uniform sampler2D bioma_rocha : source_color, hint_default_transparent, filter_linear, repeat_disable;
uniform float tamanho_mapa = 4000.0;

varying vec3 mundo;
varying vec3 normal_mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = mundo.xz;
	vec4 grande = texture(ruido, p * 0.0018);
	vec4 medio = texture(ruido, p * 0.017);
	vec4 fino = texture(ruido, p * 0.21);
	// Grama em manchas (estilo pintado): duas cores grandes + tufos mais escuros.
	float m = smoothstep(0.35, 0.65, grande.r * 0.7 + medio.g * 0.3);
	vec3 g = mix(grama_a, grama_b, m);
	g = mix(g, grama_c, smoothstep(0.62, 0.8, medio.b) * 0.45);
	g *= 0.93 + fino.r * 0.14 * detalhe;
	// Rocha: faixas horizontais (estratos) usando a altura.
	float estrato = texture(ruido, vec2(mundo.y * 0.08, p.x * 0.004 + p.y * 0.004)).r;
	vec3 r = mix(rocha_escura, rocha, smoothstep(0.3, 0.7, estrato));
	r *= 0.9 + fino.g * 0.2;
	vec3 a = areia * (0.95 + fino.b * 0.1);
	vec2 uvb = p / tamanho_mapa + 0.5;
	vec4 bc = texture(bioma_chao, uvb);
	vec4 br = texture(bioma_rocha, uvb);
	// chão do bioma com as mesmas manchas da grama (variação de brilho, não cor chapada)
	float var_b = 0.8 + m * 0.26 + (medio.b - 0.5) * 0.22 + (grande.g - 0.5) * 0.12;
	vec3 chao_b = bc.rgb * var_b * (0.94 + fino.r * 0.12 * detalhe);
	g = mix(g, chao_b, bc.a);
	a = mix(a, chao_b * 1.04, bc.a * 0.75);
	r = mix(r, br.rgb * (0.78 + smoothstep(0.3, 0.7, estrato) * 0.35) * (0.9 + fino.g * 0.2), br.a);
	vec3 t = terra * (0.9 + medio.r * 0.2);
	// Neve: sulcos descendo do pico, tom azulado nas encostas íngremes e rocha aparecendo.
	float incl = 1.0 - normal_mundo.y;
	vec2 rel = p - centro_pico;
	float sulco = texture(ruido, vec2(atan(rel.y, rel.x) * 1.9, length(rel) * 0.0012)).r;
	vec3 n = mix(neve, neve_sombra, clamp(smoothstep(0.42, 0.62, sulco) * 0.55 + smoothstep(0.12, 0.45, incl) * 0.5, 0.0, 1.0));
	n *= 0.97 + fino.r * 0.05;
	vec4 w = COLOR;
	// bordas recortadas entre materiais (aparência de pintura, não degradê)
	float ws = smoothstep(0.35, 0.6, w.r + (medio.g - 0.5) * 0.4);
	float wr = smoothstep(0.3, 0.6, w.g + (medio.r - 0.5) * 0.35);
	float wn = smoothstep(0.35, 0.6, w.b + (medio.b - 0.5) * 0.4);
	wn *= 1.0 - smoothstep(0.38, 0.55, incl + (medio.r - 0.5) * 0.35 + (sulco - 0.5) * 0.25) * 0.9;
	float wt = smoothstep(0.3, 0.6, w.a + (fino.g - 0.5) * 0.3);
	vec3 c = g;
	c = mix(c, a, ws);
	c = mix(c, t, wt);
	c = mix(c, r, wr);
	c = mix(c, n, wn);
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
