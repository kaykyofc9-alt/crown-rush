// Vento da vegetação V2: balanço da árvore inteira (cresce com a altura) + tremor das folhas.
// COLOR.a = peso (0 base do tronco, 1 folhas). Fase por instância (INSTANCE_CUSTOM.a e posição).
uniform float vento = 1.0;      // 0 desliga (qualidade Baixo); 0.5 só balanço
uniform float vento_forca = 1.0;

vec3 vento_v2(vec3 v, float peso, vec4 custom, mat4 modelo, float tempo) {
	if (vento <= 0.0 || peso <= 0.001) {
		return v;
	}
	vec3 origem = modelo[3].xyz;
	float fase = custom.a * 6.283 + origem.x * 0.043 + origem.z * 0.061;
	float h = max(v.y, 0.0);
	float balanco = sin(tempo * 0.85 + fase) * 0.65 + sin(tempo * 1.9 + fase * 1.7) * 0.2;
	vec2 dir = vec2(0.8, 0.6);
	v.xz += dir * balanco * (0.0018 * h * h) * peso * vento_forca;
	if (vento > 0.6 && peso > 0.55) {
		float tremor = sin(tempo * 5.3 + v.x * 1.9 + v.z * 1.7 + v.y * 2.3 + fase) * 0.035;
		v += vec3(tremor, tremor * 0.6, -tremor * 0.8) * (peso - 0.5) * vento_forca;
	}
	return v;
}
