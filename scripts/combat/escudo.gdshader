// Escudo energético: película de vidro azul com colmeia fina, células que respiram, varredura
// de energia, ondas de impacto que acendem os hexágonos e rachaduras quando a integridade cai.
// Aditivo, sem profundidade (não esconde nada) e sem texturas.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 cor : source_color = vec3(0.22, 0.66, 1.0);
uniform float integridade = 1.0;     // 0..1
uniform float aparecer = 1.0;        // 0..1 (liga/desliga)
uniform vec4 impactos[4];            // xyz = ponto local, w = tempo do impacto (TIME)
uniform float escala_hex = 9.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// x = distância do centro da célula (0,5 = borda); yz = célula
vec3 hexagono(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	return vec3(max(dot(q, vec2(0.5, 0.8660254)), q.x), round((p - g) * 4.0));
}

varying vec3 local;

void vertex() { local = VERTEX; }

void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.6);
	vec2 p = UV * escala_hex;
	vec3 h = hexagono(p);
	float aa = clamp(length(fwidth(p)) * 0.7, 0.004, 0.2);
	float linha = smoothstep(0.478 - aa, 0.492, h.x) * clamp(1.0 - aa * 3.0, 0.25, 1.0);
	float miolo = smoothstep(0.2, 0.5, h.x);
	float r = hash(h.yz);
	// a onda corre de célula em célula a partir do ponto atingido
	float onda = 0.0;
	float marca = 0.0;
	for (int i = 0; i < 4; i++) {
		float t = TIME - impactos[i].w;
		if (t >= 0.0 && t < 0.9) {
			float d = distance(local, impactos[i].xyz) + (r - 0.5) * 0.12;
			float some = 1.0 - t / 0.9;
			onda += smoothstep(0.2, 0.0, abs(d - t * 2.4)) * some * some;
			marca += smoothstep(0.42, 0.0, d) * some * some;
		}
	}
	float varre = pow(0.5 + 0.5 * sin(local.y * 3.2 - TIME * 2.4), 14.0);
	float respira = smoothstep(0.55, 1.0, sin(TIME * 1.1 + r * 6.2832)) * 0.09;
	float quebrado = step(integridade, r * 0.9) * (0.4 + 0.6 * step(0.5, fract(TIME * 7.0 + r * 3.0)));
	// ligando: as células acendem de baixo para cima, com uma frente clara
	float frente = aparecer * 1.25 - clamp(local.y / 2.3, 0.0, 1.0) - r * 0.15;
	float ligado = smoothstep(0.0, 0.1, frente);
	float brilho_frente = ligado * smoothstep(0.22, 0.0, frente) * (1.0 - step(0.999, aparecer));
	float luz = linha * (0.16 + 0.5 * fres + 0.4 * varre + 0.9 * onda + 0.6 * marca);
	float fundo = 0.035 + fres * 0.5 + miolo * 0.05 + respira + varre * 0.05 + onda * 0.35 + marca * 0.45 * (0.5 + miolo);
	// moldura dos escudos abertos (Guard e Bastion): faixa macia e filete claro
	float beira = COLOR.r;
	fundo += beira * beira * 0.28;
	luz += smoothstep(0.8, 0.95, beira) * 0.55;
	vec3 perigo = vec3(1.0, 0.28, 0.16);
	vec3 c = mix(cor, perigo, smoothstep(0.55, 0.2, integridade));
	vec3 claro = mix(c, vec3(1.0), 0.55);
	ALBEDO = (c * fundo + claro * (luz + brilho_frente * 0.7) + vec3(marca * marca * 0.35)) * ligado * (1.0 - quebrado * 0.85);
}
