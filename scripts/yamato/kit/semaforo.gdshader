shader_type spatial;
// Semáforos do Bairro Hanami: um material só para todos os cruzamentos (controle central pelo
// TIME, sem script por semáforo). Cor do vértice: R = defasagem do cruzamento (0..1 do ciclo),
// A = qual lâmpada: 0.1/0.2/0.3 = vermelho/amarelo/verde do eixo A; 0.4/0.5 = boneco
// vermelho/verde de quem atravessa a rua A; 0.6/0.7/0.8 e 0.9/1.0 = o mesmo para o eixo B.
render_mode cull_back;

const float CICLO = 26.0;

varying vec4 cor;

void vertex() {
	cor = COLOR;
}

float aceso(float id, float t) {
	// eixo A: verde 0–11, amarelo 11–13, vermelho 13–26; eixo B defasado meio ciclo
	float tb = mod(t + 13.0, CICLO);
	bool eixo_b = id > 0.55;
	float tt = eixo_b ? tb : t;
	float k = eixo_b ? id - 0.5 : id;
	if (k < 0.15) return step(13.0, tt);
	if (k < 0.25) return step(11.0, tt) * (1.0 - step(13.0, tt));
	if (k < 0.35) return 1.0 - step(11.0, tt);
	// pedestre que atravessa esta rua: verde enquanto ela está no vermelho
	float verde_ped = step(13.5, tt) * (1.0 - step(24.0, tt));
	if (k < 0.45) return 1.0 - verde_ped;
	return verde_ped;
}

void fragment() {
	float id = cor.a;
	float t = mod(TIME + cor.r * CICLO, CICLO);
	float k = id > 0.55 ? id - 0.5 : id;
	vec3 base;
	if (k < 0.15 || (k > 0.35 && k < 0.45)) base = vec3(1.0, 0.18, 0.14);
	else if (k < 0.25) base = vec3(1.0, 0.72, 0.1);
	else base = vec3(0.15, 1.0, 0.45);
	float on = clamp(aceso(id, t), 0.0, 1.0);
	ALBEDO = base * mix(0.12, 0.35, on);
	EMISSION = base * on * 2.2;
	ROUGHNESS = 0.3;
}
