// Gotas, bolhas e espuma: um MultiMesh só, sem processamento por quadro na CPU. Cada
// partícula guarda velocidade e hora de nascer; a posição é a parábola calculada aqui.
// Origem = translação da instância; COLOR.a = tipo (<0,34 gota, <0,67 bolha, resto partícula).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
uniform float tempo = 0.0;
uniform vec3 luz : source_color = vec3(1.0);
varying float vida;
varying float tipo;
void vertex() {
	float t = tempo - INSTANCE_CUSTOM.w;
	if (t < -1.0) { t += 3600.0; }
	float dura = length(MODEL_MATRIX[1].xyz);
	float tam = length(MODEL_MATRIX[0].xyz);
	tipo = COLOR.a;
	vida = t / max(dura, 0.01);
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 v = INSTANCE_CUSTOM.xyz;
	vec3 p;
	vec2 q = VERTEX.xy * tam;
	if (tipo < 0.34) {
		p = o + v * t - vec3(0.0, 4.9 * t * t, 0.0);
		// a gota estica no sentido em que voa
		vec3 vv = (VIEW_MATRIX * vec4(v - vec3(0.0, 9.8 * t, 0.0), 0.0)).xyz;
		vec2 d = normalize(vv.xy + vec2(0.0001));
		q = d * (VERTEX.y * tam * (1.0 + min(length(vv.xy) * 0.16, 1.4))) + vec2(d.y, -d.x) * VERTEX.x * tam;
	} else if (tipo < 0.67) {
		p = o + v * t + vec3(sin(t * 5.0 + o.x * 9.0), 0.0, cos(t * 4.3 + o.z * 9.0)) * 0.06;
		q *= 0.7 + 0.5 * vida;
	} else {
		p = o + v * t + vec3(sin(t * 0.7 + o.x), sin(t * 0.5 + o.z) * 0.6, cos(t * 0.6)) * 0.25;
	}
	if (vida < 0.0 || vida > 1.0) { q = vec2(0.0); }
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(q, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float r = length(u);
	float a;
	vec3 c = COLOR.rgb;
	if (tipo < 0.34) {
		a = smoothstep(1.0, 0.45, r) * (1.0 - smoothstep(0.6, 1.0, vida));
		c += 0.35 * smoothstep(0.6, 0.0, length(u - vec2(-0.25, -0.3)));
	} else if (tipo < 0.67) {
		// bolha: aro claro, miolo quase vazio e um brilho
		a = smoothstep(1.0, 0.86, r) * (0.18 + 0.75 * smoothstep(0.55, 0.9, r));
		a = max(a, smoothstep(0.24, 0.08, length(u - vec2(-0.35, -0.4))));
		a *= 1.0 - smoothstep(0.85, 1.0, vida);
	} else {
		a = smoothstep(1.0, 0.2, r) * 0.35 * sin(clamp(vida, 0.0, 1.0) * 3.14159);
	}
	ALBEDO = c * luz;
	ALPHA = a * 0.9;
}
