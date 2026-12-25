shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler2D ruido : filter_linear, repeat_enable;
uniform float tempo; uniform float forca; uniform float s;
void fragment() {
	vec2 p = UV - 0.5;
	float n = texture(ruido, UV * vec2(0.35, 0.5) + vec2(tempo * 0.021 + s, -tempo * 0.012)).b;
	float n2 = texture(ruido, UV * vec2(0.8, 1.1) - vec2(tempo * 0.03, s)).b;
	float f = smoothstep(0.5, 0.08, length(p * vec2(1.0, 1.05)));
	float d = f * smoothstep(0.34, 0.95, n * 0.65 + n2 * 0.5);
	ALBEDO = mix(vec3(0.10, 0.02, 0.24), vec3(0.50, 0.22, 0.85), n * d);
	ALPHA = d * forca;
}
