// Céu visível do ciclo de dia e noite: cúpula que acompanha a câmera, sem luz nem textura.
// Não é um shader "sky" de propósito: mudar um shader sky refaz a radiância (cubemap) toda vez.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 topo : source_color = vec3(0.24, 0.53, 0.92);
uniform vec3 horizonte : source_color = vec3(0.72, 0.87, 1.0);
uniform vec3 baixo : source_color = vec3(0.37, 0.59, 0.75);
uniform vec3 sol_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sol_cor : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 lua_dir = vec3(0.0, -1.0, 0.0);
uniform float estrelas = 0.0;
uniform float lua = 0.0;
// O gerente liga SIMPLES no gráfico Baixo: sem clarão, sem halo e sem estrelas.
//SIMPLES
uniform float brilho_poente = 0.0;   // 0 a 1: clarão quente em volta do sol baixo

varying vec3 dir;

void vertex() {
	dir = VERTEX;
	vec4 p = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 100.0, 1.0);
	POSITION = vec4(p.xy, p.w * 0.0000001, p.w);   // no fundo de tudo
}

float acaso(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void fragment() {
	vec3 d = normalize(dir);
	float h = d.y;
	vec3 c = h > 0.0 ? mix(horizonte, topo, 1.0 - pow(1.0 - h, 5.0)) : mix(horizonte, baixo, 1.0 - pow(1.0 + h, 14.0));
	float s = dot(d, sol_dir);
	if (s > 0.0) {
#ifndef SIMPLES
		c += sol_cor * brilho_poente * (pow(s, 6.0) * 0.28 + pow(s, 40.0) * 0.35) * (1.0 - smoothstep(0.0, 0.55, h));
		c += sol_cor * pow(s, 900.0) * 0.5 * smoothstep(-0.03, 0.01, h);
#endif
		c += sol_cor * smoothstep(0.99925, 0.9996, s) * 2.0 * smoothstep(-0.03, 0.01, h);
	}
	if (lua > 0.01) {
		float m = dot(d, lua_dir);
		if (m > 0.98) {
			// disco com meia-sombra: a mesma lua vista um pouco de lado
			float disco = smoothstep(0.99885, 0.99905, m);
			float sombra = smoothstep(0.9984, 0.9994, dot(d, normalize(lua_dir + vec3(0.022, 0.012, 0.0))));
			c = mix(c, vec3(0.93, 0.95, 1.0) * mix(1.15, 0.42, sombra), disco * lua);
#ifndef SIMPLES
			c += vec3(0.45, 0.55, 0.9) * pow(m, 900.0) * 0.35 * lua;
#endif
		}
	}
#ifndef SIMPLES
	if (estrelas > 0.01 && h > 0.02) {
		vec3 g = d * 70.0;
		vec3 q = floor(g);
		float r = acaso(q);
		if (r > 0.965) {
			float ponto = 1.0 - smoothstep(0.05, 0.22, length(fract(g) - 0.5));
			c += vec3(0.85, 0.9, 1.0) * ponto * (0.4 + 0.6 * fract(r * 91.0)) * estrelas * smoothstep(0.02, 0.25, h);
		}
	}
#endif
	ALBEDO = c;
}
