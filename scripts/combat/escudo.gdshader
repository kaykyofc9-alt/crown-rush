// Escudo energético: borda fresnel, colmeia hexagonal, ondas de impacto locais e
// rachaduras conforme a integridade cai. Aditivo, sem profundidade (não esconde nada).
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 cor : source_color = vec3(0.3, 0.75, 1.0);
uniform float integridade = 1.0;     // 0..1
uniform float aparecer = 1.0;        // 0..1 (liga/desliga)
uniform vec4 impactos[4];            // xyz = ponto local, w = tempo do impacto (TIME)
uniform float escala_hex = 7.0;

float hex_borda(vec2 p) {
	p *= escala_hex;
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	float d = max(dot(q, normalize(vec2(1.0, 1.7320508))), q.x);
	return smoothstep(0.42, 0.5, d);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float hex = hex_borda(UV * vec2(2.0, 1.0));
	// ondas de impacto: anel que corre a partir do ponto atingido
	float onda = 0.0;
	for (int i = 0; i < 4; i++) {
		float t = TIME - impactos[i].w;
		if (t >= 0.0 && t < 0.8) {
			float d = distance(local, impactos[i].xyz);
			onda += smoothstep(0.18, 0.0, abs(d - t * 2.6)) * (1.0 - t / 0.8) + smoothstep(0.35, 0.0, d) * (1.0 - t / 0.25) * step(t, 0.25);
		}
	}
	// rachaduras: células da colmeia apagam e piscam com a integridade baixa
	vec2 cel = floor(UV * vec2(2.0, 1.0) * escala_hex * 1.15);
	float r = hash(cel);
	float quebrado = step(integridade, r * 0.9) * (0.4 + 0.6 * step(0.5, fract(TIME * 7.0 + r * 3.0)));
	float pulso = 0.85 + 0.15 * sin(TIME * 3.0 + UV.y * 12.0);
	float a = (0.07 + fres * 0.65 + hex * 0.22 * pulso + onda * 1.4) * aparecer;
	a *= 1.0 - quebrado * 0.85;
	vec3 c = mix(cor, vec3(1.0, 0.35, 0.25), clamp(1.0 - integridade * 1.6, 0.0, 1.0));
	ALBEDO = c * a + vec3(onda * 0.6);
}
