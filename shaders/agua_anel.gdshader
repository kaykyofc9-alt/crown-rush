// Anéis na superfície (ondulação) e manchas de espuma: também um MultiMesh só.
// Origem = translação; escala X = raio final; escala Y = duração; custom = (tipo, força, giro, nascimento)
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float tempo = 0.0;
uniform vec3 luz : source_color = vec3(1.0);
varying float vida;
varying vec4 dado;
void vertex() {
	float t = tempo - INSTANCE_CUSTOM.w;
	if (t < -1.0) { t += 3600.0; }
	dado = INSTANCE_CUSTOM;
	vida = t / max(length(MODEL_MATRIX[1].xyz), 0.01);
	float raio = length(MODEL_MATRIX[0].xyz);
	float r = raio * (dado.x < 0.5 ? mix(0.12, 1.0, 1.0 - (1.0 - vida) * (1.0 - vida)) : mix(0.55, 1.0, vida));
	if (vida < 0.0 || vida > 1.0) { r = 0.0; }
	float c = cos(dado.z);
	float s = sin(dado.z);
	vec2 q = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xz * r;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + vec3(q.x, 0.0, q.y), 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float r = length(u);
	float some = (1.0 - vida) * dado.y;
	float a;
	if (dado.x < 0.5) {
		// crista fina, falhada pelo ruído: parece ondulação e não um aro desenhado
		float larg = mix(0.12, 0.05, vida);
		float falha = 0.35 + 0.9 * texture(ruido, u * 0.22 + dado.zz).g;
		a = (smoothstep(larg, 0.0, abs(r - 0.9)) + 0.4 * smoothstep(larg, 0.0, abs(r - 0.66))) * falha * 0.6;
	} else {
		float n = texture(ruido, UV * 0.35 + dado.zz).r * 0.6 + texture(ruido, UV * 0.9 - dado.zz).g * 0.4;
		a = smoothstep(1.0, 0.35, r) * smoothstep(0.38 + vida * 0.25, 0.62 + vida * 0.2, n);
	}
	ALBEDO = COLOR.rgb * luz;
	ALPHA = clamp(a * some, 0.0, 0.95);
}
