// Fogo de turbina: cone aditivo com ruído rolando para trás, núcleo quente no bocal
// esfriando para laranja/vermelho na ponta, bordas suaves (fresnel) e cintilação.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 cor_nucleo : source_color = vec4(0.75, 0.86, 1.0, 1.0);
uniform vec4 cor_meio : source_color = vec4(1.0, 0.5, 0.12, 1.0);
uniform vec4 cor_ponta : source_color = vec4(0.8, 0.15, 0.03, 1.0);
uniform float intensidade = 1.6;
uniform float altura = 0.3;
uniform float velocidade = 7.0;

varying float v_t;     // 0 no bocal, 1 na ponta
varying float v_ang;   // volta em torno do cone (0..1)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_t = clamp(0.5 - VERTEX.y / altura, 0.0, 1.0);
	v_ang = atan(VERTEX.z, VERTEX.x) / 6.2831853 + 0.5;
}

void fragment() {
	float t = v_t;
	// duas oitavas de ruído rolando do bocal para a ponta (o ângulo dá volta sem costura)
	vec2 a = vec2(v_ang * 8.0, t * 5.0 - TIME * velocidade);
	vec2 b = vec2(v_ang * 16.0, t * 11.0 - TIME * velocidade * 1.8);
	float n = ruido(a) * 0.62 + ruido(b) * 0.38;
	// centro do cone mais forte, borda some (fresnel)
	float frente = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float miolo = pow(frente, 1.4);
	// corpo: cheio no bocal, rasgando em línguas de fogo perto da ponta
	float corpo = smoothstep(1.0, 0.15, t);
	float a_final = clamp(corpo * 1.35 - n * 0.95 * t - (1.0 - miolo) * 1.0 - n * 0.15, 0.0, 1.0);
	vec3 c = mix(cor_nucleo.rgb, cor_meio.rgb, smoothstep(0.04, 0.4, t));
	c = mix(c, cor_ponta.rgb, smoothstep(0.45, 0.95, t));
	float pisca = 0.86 + 0.14 * sin(TIME * 37.0 + n * 6.0);
	ALBEDO = c * a_final * intensidade * pisca;
	ALPHA = clamp(a_final * 0.85, 0.0, 1.0);
}
