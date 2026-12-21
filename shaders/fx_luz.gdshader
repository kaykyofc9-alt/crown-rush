shader_type spatial;
// Efeitos de luz aditivos (fogo do cano, traçante). (fogo do cano, traçante). Sem textura: forma desenhada por UV.
// modo 0 = pétala do fogo (sai do cano), 1 = estrela de frente, 2 = traçante (fita que encara a câmera)
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform int modo = 0;
uniform float largura = 0.05;
instance uniform float fade = 1.0;
instance uniform vec4 cor : source_color = vec4(1.0, 0.62, 0.22, 1.0);
instance uniform float semente = 0.0;

void vertex() {
	if (modo == 2) {
		// fita alinhada ao eixo Z do objeto, virada para a câmera
		vec3 c = MODEL_MATRIX[3].xyz;
		vec3 ax = MODEL_MATRIX[2].xyz;
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec3 lado = normalize(cross(ax, cam - c));
		float w = largura * (1.0 + length(cam - c) * 0.012);   // não some de longe
		vec3 p = c + ax * (UV.y - 0.5) + lado * (UV.x - 0.5) * w;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	} else {
		// quem escreve POSITION num ramo precisa escrever em todos (senão o vértice some)
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

float h(float x) { return fract(sin(x * 91.7 + semente * 13.1) * 43758.5); }

void fragment() {
	vec2 uv = UV;
	float a = 0.0;
	vec3 quente = vec3(1.0, 0.97, 0.85);
	vec3 c = cor.rgb;
	if (modo == 0) {
		// pétala: larga e quente na base, afina e esfria até a ponta, borda serrilhada
		float ao_longo = uv.y;
		float meio = abs(uv.x * 2.0 - 1.0);
		float perfil = (1.0 - ao_longo) * (0.55 + 0.45 * sin(ao_longo * 3.14159));
		float serra = 0.85 + 0.15 * sin(ao_longo * 23.0 + semente * 6.0);
		a = (1.0 - smoothstep(perfil * serra * 0.35, perfil * serra, meio)) * (1.0 - smoothstep(0.75, 1.0, ao_longo));
		c = mix(quente, c, smoothstep(0.05, 0.6, ao_longo + meio * 0.4));
	} else if (modo == 1) {
		// estrela de frente: núcleo branco + 6 pontas irregulares
		vec2 d = uv * 2.0 - 1.0;
		float r = length(d);
		float ang = atan(d.y, d.x);
		float pontas = 0.42 + 0.38 * pow(abs(cos(ang * 3.0 + semente * 2.0)), 6.0) * (0.7 + 0.3 * h(floor((ang + 3.2) * 0.95)));
		a = 1.0 - smoothstep(pontas * 0.25, pontas, r);
		c = mix(quente, c, smoothstep(0.08, 0.55, r));
	} else {
		// traçante: cabeça branca quente, cauda laranja que some; bordas macias
		float atravessa = 1.0 - abs(uv.x * 2.0 - 1.0);
		float nucleo = pow(atravessa, 3.0);
		float cauda = pow(uv.y, 1.6);
		a = (nucleo * 0.9 + pow(atravessa, 1.2) * 0.35) * cauda;
		c = mix(c, quente, nucleo * smoothstep(0.5, 1.0, uv.y));
	}
	ALBEDO = c * 1.6;
	ALPHA = clamp(a * fade, 0.0, 1.0);

}
