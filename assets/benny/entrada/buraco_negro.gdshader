// Buraco negro da entrada do Benny. A curvatura da luz vem pronta em luz_a/b/c
// (tools/benny/buraco_negro.py): aqui só se lê a tabela, por isso cabe no celular.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler2D la : filter_linear, repeat_disable;
uniform sampler2D lb : filter_linear, repeat_disable;
uniform sampler2D lc : filter_linear, repeat_disable;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform sampler2D fundo : source_color, filter_linear, repeat_enable;
uniform float tempo;
uniform float massa = 1.0;       // 0..1: tamanho do buraco
uniform float disco = 1.0;       // brilho do disco
uniform float escuro = 0.0;      // quanto o cenário escurece
uniform float peso = 1.0;
uniform float unidade;
uniform float y0;
uniform vec2 tela;               // m por unidade de UV da tela, nesta distância
uniform float razao;             // proporção da tela / da imagem
uniform float detalhe = 1.0;     // 0: metade das leituras da matéria (aparelho fraco)
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float camada(float r, float a, float t, float s, float nivel) {
	// cada anel gira na sua velocidade (Kepler): por dentro, mais depressa
	float w = 2.6 / pow(r, 1.5);
	float p = (a - w * t) / 6.2831853;
	vec3 n1 = textureLod(ruido, vec2(p + s, r * 0.115 + s), nivel).rgb;
	vec3 n2 = textureLod(ruido, vec2(p * 2.0 - s, r * 0.31), nivel + 1.0).rgb;
	return n1.r * 0.55 + n2.g * 0.33 + n1.b * 0.25;
}
vec4 materia(vec2 uv, float nivel) {
	float r = length(uv);
	if (r < 2.4 || r > 9.0) { return vec4(0.0); }
	float a = atan(uv.y, uv.x);
	// duas fases que se revezam: o giro nunca enrola demais
	float c = 7.0; float t1 = mod(tempo, c); float t2 = mod(tempo + c * 0.5, c);
	float k = abs(t1 / c * 2.0 - 1.0);
	float n = detalhe > 0.5 ? mix(camada(r, a, t1 + 5.0, 0.13, nivel), camada(r, a, t2 + 5.0, 0.57, nivel), k) : camada(r, a, tempo + 5.0, 0.13, nivel);
	n = smoothstep(0.36, 0.84, n);
	float borda = smoothstep(2.45, 3.0, r) * (1.0 - smoothstep(4.6, 8.8, r));
	float dens = borda * (0.03 + pow(n, 1.35) * 1.5);
	// efeito Doppler: o lado que vem para a câmera brilha mais
	float beta = sqrt(0.5 / max(r - 1.0, 0.6)) * 0.85;
	float g = sqrt(1.0 - 1.0 / r) / (1.0 - beta * (uv.x / r) * 0.95) * 1.22;
	float quente = pow(3.0 / r, 1.5) * pow(g, 2.4) * (0.12 + n * 1.0);
	vec3 cor = mix(vec3(0.045, 0.0, 0.16), vec3(0.30, 0.02, 0.85), smoothstep(0.02, 0.45, quente));
	cor = mix(cor, vec3(0.80, 0.27, 1.0), smoothstep(0.42, 1.05, quente));
	cor = mix(cor, vec3(1.0, 0.86, 1.0), smoothstep(1.05, 2.5, quente));
	return vec4(cor * (0.10 + quente * 0.95) * disco, (1.0 - exp(-dens * 3.4)) * clamp(disco * 1.4, 0.0, 1.0));
}
void fragment() {
	vec2 q = (wp.xy - vec2(MODEL_MATRIX[3].x, y0)) / (unidade * max(massa, 0.001));
	vec2 l = vec2(q.x, -q.y) / 20.0 + 0.5;
	vec2 perto = smoothstep(vec2(0.0), vec2(0.12), l) * smoothstep(vec2(0.0), vec2(0.12), 1.0 - l);
	float dentro = perto.x * perto.y;
	vec2 luv = clamp(l, 0.001, 0.999);
	vec4 A = texture(la, luv); vec4 B = texture(lb, luv); vec4 C = texture(lc, luv);
	vec2 desvio = B.zw * dentro * unidade * massa;
	vec2 su = SCREEN_UV - 0.5 + vec2(desvio.x, -desvio.y) / tela;
	su = su * vec2(min(razao, 1.0), min(1.0 / razao, 1.0)) + 0.5;
	// fora da imagem: espelha
	su = abs(mod(su + 1.0, 2.0) - 1.0);
	vec3 c = texture(fundo, su).rgb;
	// o mesmo sombreado das laterais que o lobby põe sobre a imagem
	float som = max(max(smoothstep(0.3, 0.0, SCREEN_UV.x) * 0.7, smoothstep(0.72, 1.0, SCREEN_UV.x) * 0.55), smoothstep(0.12, 0.0, SCREEN_UV.y) * 0.5);
	c = pow(mix(pow(c, vec3(1.0 / 2.2)), vec3(0.03, 0.02, 0.1), som), vec3(2.2));
	c *= mix(1.0, 0.10, escuro);
	// raios muito dobrados trazem o céu inteiro espremido: escurecem junto do buraco
	c *= mix(1.0, exp(-length(B.zw) * 0.22), dentro);
	c *= mix(1.0, smoothstep(2.75, 3.5, length(q)), dentro);
	// quanto do disco cabe num pixel (medido em r e no comprimento do arco)
	float n1 = log2(max(fwidth(length(A.xy)) * 0.115 * 512.0, 0.5)) - 0.3;
	float n2 = log2(max(fwidth(length(A.zw)) * 0.115 * 512.0, 0.5)) - 0.3;
	if (disco > 0.001 && B.y * dentro > 0.004) {
		vec4 m2 = materia(A.zw, clamp(n2, 0.0, 5.0));
		c = mix(c, m2.rgb, m2.a * B.y * dentro);
	}
	if (disco > 0.001 && B.x * dentro > 0.004) {
		vec4 m1 = materia(A.xy, clamp(n1, 0.0, 5.0));
		c = mix(c, m1.rgb, m1.a * B.x * dentro);
	}
	c += vec3(0.42, 0.10, 0.95) * C.g * dentro * disco * mix(0.34, 0.05, C.r);
	ALBEDO = c;
	ALPHA = peso;
}
