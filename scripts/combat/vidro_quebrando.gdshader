shader_type spatial;
// Cacos de uma vidraça (ver vidro_quebrando.gd). O voo inteiro é calculado aqui a partir do
// tempo "t": nada é atualizado por caco na CPU.
// INSTANCE_CUSTOM: xyz = velocidade inicial (m/s), w = atraso (s); w < 0 = preso no caixilho.
render_mode world_vertex_coords, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float t = 0.0;
uniform float vida = 5.0;
uniform float chao = -1000.0;     // altura (mundo) onde os cacos param
uniform vec3 normal_painel = vec3(0.0, 0.0, 1.0);
varying float sorte;

vec3 girar(vec3 v, vec3 e, float a) {
	float c = cos(a);
	return v * c + cross(e, v) * sin(a) + e * dot(e, v) * (1.0 - c);
}

void vertex() {
	vec3 centro = MODEL_MATRIX[3].xyz;
	vec3 r = VERTEX - centro;
	vec3 n = normal_painel;
	float k = float(INSTANCE_ID);
	sorte = fract(sin(k * 12.9898) * 43758.5453);
	float s2 = fract(sin(k * 78.233) * 12543.123);
	float some = clamp((vida - t - sorte * 0.8) * 2.0, 0.0, 1.0);
	if (INSTANCE_CUSTOM.w >= 0.0) {
		float tv = max(t - INSTANCE_CUSTOM.w, 0.0);
		vec3 v0 = INSTANCE_CUSTOM.xyz;
		float piso = chao + 0.012 + sorte * 0.012;
		// instante em que o caco toca o chão
		float h = max(centro.y - piso, 0.0);
		float tq = (v0.y + sqrt(v0.y * v0.y + 19.6 * h)) / 9.8;
		float tc = min(tv, tq);
		vec3 p = v0 * tc;
		p.y -= 4.9 * tc * tc;
		// no chão: quica baixinho e escorrega um pouco
		float d = max(tv - tq, 0.0);
		float q = min(d / 0.22, 1.0);
		p.xz += v0.xz * 0.16 * (1.0 - exp(-d * 7.0));
		p.y += sin(q * PI) * 0.07 * s2;
		vec3 eixo = normalize(vec3(sorte - 0.5, s2 - 0.5, fract(sorte * 7.3) - 0.5) + vec3(0.01));
		float ang = tc * (3.0 + 11.0 * s2);
		r = girar(r, eixo, ang);
		n = girar(n, eixo, ang);
		// deita ao tocar o chão
		float deita = smoothstep(0.0, 0.2, d);
		vec3 alvo = vec3(0.0, n.y < 0.0 ? -1.0 : 1.0, 0.0);
		vec3 e2 = cross(n, alvo);
		float se = length(e2);
		if (se > 0.001) {
			float a2 = atan(se, dot(n, alvo)) * deita;
			r = girar(r, e2 / se, a2);
			n = girar(n, e2 / se, a2);
		}
		centro += p;
	}
	VERTEX = centro + r * some;
	NORMAL = n;
}

void fragment() {
	// borda do caco mais clara e opaca (a espessura do vidro)
	float b = min(min(UV.x, UV.y), 1.0 - UV.x - UV.y);
	float w = fwidth(b) * 1.4 + 0.012;
	float borda = 1.0 - smoothstep(w * 0.4, w, b);
	vec3 nn = normalize(NORMAL);
	float f = pow(1.0 - abs(dot(nn, VIEW)), 3.0);
	// cintila quando a face passa pelo ângulo certo da luz (barato: sem luz de verdade)
	float br = pow(abs(dot(nn, normalize(vec3(0.35, 0.75, 0.55)))), 24.0);
	ALBEDO = mix(vec3(0.66, 0.80, 0.84), vec3(0.93, 0.98, 1.0), max(borda * 0.85, br));
	ALPHA = clamp(0.20 + sorte * 0.10 + borda * 0.45 + f * 0.25 + br * 0.5, 0.0, 0.92);
}
