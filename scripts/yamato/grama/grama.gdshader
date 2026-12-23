// Grama estilizada do Yamatō. Uma chamada por MultiMesh (chunk × tipo × LOD).
// A cor do tufo vem pronta da CPU (a mesma conta de cor do terreno, uma vez por tufo):
// INSTANCE_CUSTOM.rgb = cor do chão no tufo (linear), INSTANCE_CUSTOM.a = fase do vento.
// No vértice: base mais escura, ponta mais clara, vento e o desvio do personagem.
// Opaca (sem transparência), dupla face, normal "para cima" (luz igual à do chão).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform float vento = 1.0;
uniform float alcance = 55.0;
uniform vec3 jogador = vec3(0.0, -1000.0, 0.0);
uniform float empurrar = 0.0;

varying vec3 cor;

void vertex() {
	vec3 origem = MODEL_MATRIX[3].xyz;
	float t = COLOR.a;
	// some aos poucos no fim do alcance (afunda no chão): sem "estalo" de aparecer
	float d = distance(origem.xz, CAMERA_POSITION_WORLD.xz);
	VERTEX.y *= 1.0 - smoothstep(alcance * 0.72, alcance, d);
	vec3 desl = vec3(0.0);
	if (vento > 0.0) {
		float fase = INSTANCE_CUSTOM.a * 6.2831;
		float w = sin(TIME * 1.6 + origem.x * 0.13 + origem.z * 0.09 + fase)
			+ sin(TIME * 2.9 + origem.x * 0.31 - origem.z * 0.27 + fase * 1.7) * 0.35;
		desl.xz = vec2(0.8, 0.5) * w * 0.085 * vento * t * t;
	}
	if (empurrar > 0.0) {
		vec2 rel = origem.xz - jogador.xz;
		float dist = length(rel);
		float k = (1.0 - smoothstep(0.3, 1.4, dist)) * step(abs(origem.y - jogador.y), 1.8) * empurrar;
		desl.xz += (rel / max(dist, 0.001)) * k * 0.35 * t;
		desl.y -= k * 0.25 * t;
	}
	// mundo -> espaço do tufo (rotação + escala uniforme)
	VERTEX += (transpose(mat3(MODEL_MATRIX)) * desl) / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.0001);
	vec3 c = INSTANCE_CUSTOM.rgb;
	cor = UV.x > 1.5 ? COLOR.rgb : mix(c * 0.58, c * 1.22 + vec3(0.012, 0.014, 0.0), t);
}

void fragment() {
	ALBEDO = cor;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = cor * 0.25;
}
