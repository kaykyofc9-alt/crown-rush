// Feixe do drone que leva a alma: cone macio (some nas bordas e no chão) com véus de luz subindo.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.6, 0.85, 1.0);
uniform float forca = 1.0;
void fragment() {
	float borda = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float y = UV.y;                       // 0 = drone, 1 = chão
	float veu = 0.55 + 0.45 * sin(UV.x * 37.7 + sin(y * 6.0 + TIME * 2.0) * 1.4 + TIME * 1.3);
	float sobe = pow(0.5 + 0.5 * sin((y * 3.0 + TIME * 1.6) * 6.2832), 6.0);
	float a = borda * (0.16 + 0.2 * veu + 0.12 * sobe) * mix(1.1, 0.25, y) * smoothstep(1.0, 0.8, y);
	ALBEDO = mix(cor, vec3(1.0), 0.15 * sobe + 0.3 * (1.0 - y)) * a * forca;
}
