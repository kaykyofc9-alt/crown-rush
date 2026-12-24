// Água do Crown Rush (oceano, lago, rio e pântano usam o mesmo código, com perfis diferentes).
// Barata no celular: profundidade vem da textura de alturas do terreno (não lê a tela nem o
// depth buffer), ondas são três senos no vértice e a normal sai de um ruído pronto.
// BAIXO (definido por quem inclui) tira uma leitura de ruído e a espuma detalhada.
uniform sampler2D alturas : filter_linear, repeat_disable;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float tamanho_mapa = 3000.0;
uniform float tempo = 0.0;
uniform float amplitude = 0.1;
uniform float vel_onda = 1.0;
uniform vec3 raso : source_color = vec3(0.36, 0.86, 0.84);
uniform vec3 medio : source_color = vec3(0.12, 0.60, 0.78);
uniform vec3 fundo : source_color = vec3(0.04, 0.24, 0.48);
uniform vec3 cor_espuma : source_color = vec3(0.95, 0.99, 1.0);
uniform vec3 submersa : source_color = vec3(0.05, 0.36, 0.46);
uniform vec3 ceu : source_color = vec3(0.6, 0.8, 1.0);
uniform float opaco_raso = 0.35;
uniform float opaco_fundo = 0.96;
uniform float prof_opaca = 6.0;
uniform float espuma = 0.9;
uniform float fluxo = 0.0;
uniform float reflexo = 1.0;
// só no mar: elipse (centro xz, raios) onde ele não existe, porque ali há um lago mais alto
uniform vec4 buraco = vec4(0.0);
varying vec3 mundo;
varying float prof_v;

float chao_em(vec2 xz) {
	vec2 uv = xz / tamanho_mapa + 0.5;
	if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
		return textureLod(alturas, uv, 0.0).r;
	}
	return -30.0;
}

// a mesma conta de WaterSurfaceSampler.onda
float onda(vec2 p, float t) {
	return sin(p.x * 0.11 + p.y * 0.05 + t * 0.9) * 0.5 + sin(p.y * 0.17 - p.x * 0.06 + t * 1.25) * 0.3
		+ sin((p.x + p.y) * 0.33 + t * 2.1) * 0.2;
}

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (amplitude > 0.0) {
		float longe = 1.0 - smoothstep(60.0, 170.0, distance(CAMERA_POSITION_WORLD.xz, mundo.xz));
		if (longe > 0.0) {
			float raso_k = smoothstep(0.3, 4.0, mundo.y - chao_em(mundo.xz));
			float o = onda(mundo.xz, tempo * vel_onda) * amplitude * raso_k * longe;
			VERTEX.y += o;
			mundo.y += o;
		}
	}
}

void fragment() {
	if (buraco.z > 0.0) {
		vec2 e = (mundo.xz - buraco.xy) / buraco.zw;
		if (dot(e, e) < 1.0) {
			discard;
		}
	}
	float prof = max(mundo.y - chao_em(mundo.xz), 0.0);
	float dist = length(VERTEX);
	vec2 p = mundo.xz;
	float t = tempo * vel_onda;
	// rio: o desenho corre no sentido em que a superfície desce (UV2 da malha)
	vec2 corre = fluxo * UV2 * tempo;
	vec4 n1 = texture(ruido, (p - corre) * 0.021 + vec2(0.011, 0.007) * t);
#ifdef BAIXO
	vec4 n2 = n1.gbar;
#else
	vec4 n2 = texture(ruido, (p - corre * 1.35) * 0.083 - vec2(0.021, 0.013) * t);
#endif
	float perto = 1.0 - smoothstep(30.0, 220.0, dist);
	vec2 inc = ((n1.rg - 0.5) * 0.5 + (n2.gb - 0.5) * 0.55 * perto);
	vec3 n = normalize(vec3(inc.x, 1.35, inc.y));
	vec3 vista = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 c = mix(raso, medio, smoothstep(0.2, 0.55, prof / prof_opaca));
	c = mix(c, fundo, smoothstep(0.7, 3.2, prof / prof_opaca));
	float a = mix(opaco_raso, opaco_fundo, smoothstep(0.0, prof_opaca, prof));
	if (FRONT_FACING) {
		float f = pow(1.0 - clamp(dot(n, vista), 0.0, 1.0), 4.0);
		f = clamp(0.03 + 0.72 * f, 0.0, 0.75) * reflexo;
		c += (n1.r * 0.6 + n2.g * 0.4 - 0.5) * 0.10 * c * perto * 3.0;
		float esp = 0.0;
		if (espuma > 0.0) {
			// margem: faixa que avança e recua, rasgada pelo ruído
			float linha = 0.30 + 0.16 * sin(t * 1.3 + n1.b * 9.0);
			esp = (1.0 - smoothstep(linha * 0.45, linha, prof + (n2.r - 0.5) * 0.45)) * 0.9;
#ifndef BAIXO
			// segunda linha de onda chegando na praia e crista das ondas em alto mar
			float vem = fract(prof * 0.55 + t * 0.16 + n1.g * 0.35);
			esp += smoothstep(0.90, 0.97, vem) * (1.0 - smoothstep(0.6, 2.3, prof)) * smoothstep(0.42, 0.62, n2.r) * 0.75;
			esp += smoothstep(0.62, 0.74, n1.r * 0.55 + n2.b * 0.45) * 0.15 * perto * step(0.25, amplitude);
			// corredeira: riscos no sentido da correnteza
			esp += smoothstep(0.60, 0.70, n2.r) * 0.35 * min(fluxo, 1.0) * perto;
#endif
			esp = clamp(esp * espuma, 0.0, 1.0);
		}
		ALBEDO = mix(c * (1.0 - f), cor_espuma, esp);
		EMISSION = ceu * f * (1.0 - esp) * 0.85;
		ALPHA = clamp(max(a, max(f, esp)), 0.0, 1.0);
		ROUGHNESS = mix(0.10, 0.8, esp);
		SPECULAR = 0.55;
	} else {
		// vista de baixo: clara no meio (a janela do céu) e cor d'água em volta
		float janela = smoothstep(0.55, 0.85, abs(dot(n, vista)));
		ALBEDO = vec3(0.0);
		EMISSION = mix(submersa * 0.9, ceu * 0.8 + 0.12, janela * 0.75) * (0.85 + 0.45 * n2.g) * max(max(ceu.r, ceu.g), ceu.b);
		ALPHA = mix(0.96, 0.62, janela);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? n : -n, 0.0)).xyz);
}
