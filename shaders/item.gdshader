// Itens do chão e drones: uma malha, um material. Cor no vértice (sRGB), brilho próprio no alfa,
// UV2 = (rugosidade, metal). O reflexo do céu é falso (gradiente pela direção refletida):
// dá leitura de metal/vidro no celular sem sonda de reflexo.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float brilho = 1.0;
varying vec3 cv;
void vertex() { cv = pow(COLOR.rgb, vec3(2.2)); }
void fragment() {
	vec3 c = texture(atlas, UV).rgb * cv;
	float rug = UV2.x;
	// quina menor que um pixel: perde o brilho (senão vira pontinho branco serrilhado)
	float quina = clamp(length(fwidth(NORMAL)) * 1.6, 0.0, 1.0);
	rug = mix(rug, 1.0, quina);
	float met = UV2.y;
	float luz = COLOR.a;
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	vec3 ceu = mix(vec3(0.16, 0.15, 0.14), vec3(0.55, 0.68, 0.85), smoothstep(-0.25, 0.35, r.y));
	ceu += vec3(0.75, 0.7, 0.6) * smoothstep(0.55, 0.95, r.y) * (1.0 - rug);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float k = (1.0 - rug) * (1.0 - rug);
	ALBEDO = c * (1.0 - met * 0.45);
	ROUGHNESS = rug;
	SPECULAR = mix(0.4, 0.8, met) * (1.0 - quina);
	EMISSION = ceu * (c * met * (0.35 + k * 0.6) + vec3(fr * k * 0.5)) + cv * luz * 1.7 * brilho * mix(0.35, 1.0, pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5));
}
