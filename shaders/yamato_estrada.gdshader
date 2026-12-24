// Estrada: UV.x de −1 a 1 (largura), UV.y = distância em metros. COLOR.r = 1 asfalto, 0 terra.
// COLOR.g = 1 acostamento (UV.x 0 na pista, 1 enterrado no chão); COLOR.b = 1 rebaixo de calçada.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform vec3 asfalto : source_color = vec3(0.3, 0.31, 0.34);
uniform vec3 faixa : source_color = vec3(0.95, 0.93, 0.85);
uniform vec3 terra : source_color = vec3(0.70, 0.55, 0.37);
varying vec3 mundo;
void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// puxa a estrada um pouco para a câmera (evita o relevo atravessar em ângulos rasantes)
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(vp.xyz);
	vp.xyz *= 1.0 - clamp(d * 0.004, 0.08, 1.2) / max(d, 1.0);
	POSITION = PROJECTION_MATRIX * vp;
}
void fragment() {
	vec4 nz = texture(ruido, mundo.xz * 0.12);
	float u = abs(UV.x);
	vec3 asf = asfalto * (0.9 + nz.r * 0.2);
	float centro = step(u, 0.035) * step(fract(UV.y / 9.0), 0.5);
	float borda = smoothstep(0.84, 0.86, u) * (1.0 - smoothstep(0.9, 0.92, u));
	asf = mix(asf, faixa, max(centro, borda));
	vec3 ter = terra * (0.85 + nz.g * 0.3);
	ter = mix(ter, ter * 0.8, smoothstep(0.25, 0.45, u) * (1.0 - smoothstep(0.55, 0.7, u)));
	vec3 c = mix(ter, asf, COLOR.r);
	// borda suave para não parecer fita colada no chão
	float alfa = COLOR.r > 0.5 ? 1.0 : 1.0 - smoothstep(0.92, 1.0, u + (nz.b - 0.5) * 0.1);
	if (COLOR.b > 0.5) {
		c = vec3(0.51, 0.485, 0.42) * (0.92 + nz.r * 0.16);
		alfa = 1.0;
	} else if (COLOR.g > 0.5) {
		// acostamento: cascalho escuro junto ao asfalto, terra perto do chão
		vec3 casc = mix(terra * 0.62, asfalto * 1.25, COLOR.r * (1.0 - smoothstep(0.0, 0.45, UV.x + (nz.b - 0.5) * 0.5)));
		c = casc * (0.82 + nz.g * 0.36);
		alfa = 1.0;
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	if (alfa < 0.5) { discard; }
}
