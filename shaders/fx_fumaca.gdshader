shader_type spatial;
// Nuvem macia que encara a câmera (fumaça do cano, poeira, névoa de sangue, gotas).
// Forma por UV com "bolotas" de ruído barato, sem textura. Fade e cor por instância.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float fade = 1.0;
instance uniform vec4 cor : source_color = vec4(0.75, 0.72, 0.68, 1.0);
instance uniform float semente = 0.0;
uniform float dureza = 0.0;   // 0 = nuvem macia, 1 = gota de borda dura

void vertex() {
	vec3 esc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * esc.x, INV_VIEW_MATRIX[1] * esc.y, INV_VIEW_MATRIX[2] * esc.z, MODEL_MATRIX[3]);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7)) + semente) * 43758.5);
	float b = fract(sin(dot(i + vec2(1, 0), vec2(127.1, 311.7)) + semente) * 43758.5);
	float c = fract(sin(dot(i + vec2(0, 1), vec2(127.1, 311.7)) + semente) * 43758.5);
	float d = fract(sin(dot(i + vec2(1, 1), vec2(127.1, 311.7)) + semente) * 43758.5);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float n = ruido(UV * 4.0) * 0.6 + ruido(UV * 9.0) * 0.4;
	float borda = mix(0.95 - n * 0.45, 0.8, dureza);
	float a = 1.0 - smoothstep(borda * mix(0.25, 0.85, dureza), borda, r);
	// sombreado falso: mais claro em cima, mais escuro embaixo
	float luz = 0.82 + 0.25 * (-d.y) + n * 0.12;
	ALBEDO = cor.rgb * luz;
	ALPHA = clamp(a * fade * cor.a, 0.0, 1.0);
}
